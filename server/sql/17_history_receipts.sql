-- Run once in the Supabase SQL Editor, after 16_hardening.sql. Then run 15_demo_account.sql again,
-- so the demo account's waste rows get their units too.
--
-- 1. Waste rows keep their unit, so Insights and the waste bill can say "3 pcs".
-- 2. pantry_events: every use and throw-away, so History can list them and put them back.
-- 3. receipts.lines: a frozen copy of the lines as confirmed, so later edits never change a receipt.

-- 1 ----------------------------------------------------------------------------------------------
alter table public.waste_logs add column if not exists unit text;
update public.waste_logs w set unit = i.unit
  from public.inventory_items i
 where w.item_id = i.id and w.unit is null;

-- 2 ----------------------------------------------------------------------------------------------
create table if not exists public.pantry_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  item_id uuid references public.inventory_items(id) on delete set null,
  item_name text not null,
  category text not null,
  unit text not null,
  quantity numeric(10,2) not null check (quantity > 0),
  unit_price numeric(10,2) not null,
  action text not null check (action in ('used', 'thrown', 'expired')),
  waste_log_id uuid references public.waste_logs(id) on delete set null,
  happened_at timestamptz not null default now(),
  restored_at timestamptz
);
create index if not exists pantry_events_user_time_idx on public.pantry_events (user_id, happened_at desc);
create index if not exists pantry_events_item_id_idx on public.pantry_events (item_id);
create index if not exists pantry_events_waste_log_id_idx on public.pantry_events (waste_log_id);

-- Read and add your own; changes only happen through put_back below.
alter table public.pantry_events enable row level security;
create policy "read own events" on public.pantry_events for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "add own events" on public.pantry_events for insert to authenticated
  with check ((select auth.uid()) = user_id);

-- resolve_item now also records the event, and the unit on waste rows.
create or replace function public.resolve_item(
  p_item_id uuid, p_action text, p_qty numeric)
returns void language plpgsql set search_path = public as $$
declare
  v inventory_items;
  w uuid;
begin
  select * into v from inventory_items
   where id = p_item_id and status = 'active' for update;
  if not found then raise exception 'Item not found'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > v.quantity then
    raise exception 'Invalid quantity';
  end if;
  if p_action not in ('consumed', 'expired', 'discarded') then
    raise exception 'Invalid action';
  end if;

  if p_action <> 'consumed' then
    insert into waste_logs (user_id, item_id, item_name, category,
      quantity_wasted, unit_price, reason, unit)
    values (v.user_id, v.id, v.name, v.category, p_qty, v.unit_price, p_action, v.unit)
    returning id into w;
  end if;

  insert into pantry_events (user_id, item_id, item_name, category, unit, quantity, unit_price,
    action, waste_log_id)
  values (v.user_id, v.id, v.name, v.category, v.unit, p_qty, v.unit_price,
    case p_action when 'consumed' then 'used' when 'discarded' then 'thrown' else 'expired' end, w);

  if p_qty = v.quantity then
    update inventory_items set status = p_action, quantity = 0, updated_at = now()
     where id = p_item_id;
  else
    update inventory_items set quantity = quantity - p_qty, updated_at = now()
     where id = p_item_id;
  end if;
end; $$;

-- Put an event back: the amount returns to the item, and a throw-away leaves the waste totals.
-- Only within 7 days, only once, and never for food that is already past its date.
create or replace function public.put_back(p_event_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  e public.pantry_events;
  i public.inventory_items;
begin
  select * into e from public.pantry_events
   where id = p_event_id and user_id = (select auth.uid()) for update;
  if not found then raise exception 'Not found'; end if;
  if e.restored_at is not null then raise exception 'Already put back'; end if;
  if e.happened_at < now() - interval '7 days' then raise exception 'Only the last 7 days can be put back'; end if;

  select * into i from public.inventory_items
   where id = e.item_id and user_id = e.user_id for update;
  if not found then raise exception 'That item is no longer in Simpan'; end if;
  if i.expiry_date < public.today_my() then raise exception 'Expired food can''t be put back'; end if;

  update public.inventory_items
     set quantity = quantity + e.quantity, status = 'active', updated_at = now()
   where id = i.id;
  if e.waste_log_id is not null then
    delete from public.waste_logs where id = e.waste_log_id;
  end if;
  update public.pantry_events set restored_at = now() where id = e.id;
end; $$;

revoke all on function public.put_back(uuid) from public, anon;
grant execute on function public.put_back(uuid) to authenticated;

-- 3 ----------------------------------------------------------------------------------------------
alter table public.receipts add column if not exists lines jsonb;

-- confirm_receipt (as in 13_confirm_receipt_storage.sql) now also keeps the lines as confirmed.
create or replace function public.confirm_receipt(
  p_store text, p_purchase_date date, p_items jsonb)
returns uuid language plpgsql set search_path = public as $$
declare
  v_id uuid;
  v_date date := coalesce(p_purchase_date, today_my());
begin
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Receipt has no items';
  end if;

  insert into receipts (store_name, purchase_date, total_amount, lines)
  values (p_store, v_date,
    (select coalesce(sum(greatest((i->>'quantity')::numeric * (i->>'unit_price')::numeric
                - coalesce((i->>'discount')::numeric, 0), 0)), 0)
       from jsonb_array_elements(p_items) i),
    p_items)
  returning id into v_id;

  insert into inventory_items (receipt_id, name, category, storage, quantity, purchased_qty,
    unit, unit_price, purchase_date, expiry_date, expiry_source)
  select v_id, i->>'name', coalesce(c.category, 'other'),
    case when i->>'storage' in ('fridge', 'freezer', 'shelves') then i->>'storage' end,
    (i->>'quantity')::numeric, (i->>'quantity')::numeric,
    coalesce(i->>'unit', 'pcs'),
    round(greatest((i->>'quantity')::numeric * (i->>'unit_price')::numeric
                - coalesce((i->>'discount')::numeric, 0), 0) / (i->>'quantity')::numeric, 2),
    v_date,
    coalesce((i->>'expiry_date')::date, v_date + coalesce(c.default_days, 14)),
    case when i->>'expiry_date' is null then 'estimated'
         else coalesce(i->>'expiry_source', 'manual') end
  from jsonb_array_elements(p_items) i
  left join category_shelf_life c on c.category = i->>'category';

  return v_id;
end; $$;

-- Verify:
--   select action, count(*) from pantry_events group by 1;
--   select store_name, jsonb_array_length(lines) from receipts order by created_at desc limit 5;
