-- Save a reviewed receipt and all its items in one transaction.
-- An item may carry "discount" (RM off the whole line). The price actually paid per unit is
-- stored, so spending and waste figures reflect what the user paid.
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

  insert into receipts (store_name, purchase_date, total_amount)
  values (p_store, v_date,
    (select coalesce(sum(greatest((i->>'quantity')::numeric * (i->>'unit_price')::numeric
                - coalesce((i->>'discount')::numeric, 0), 0)), 0)
       from jsonb_array_elements(p_items) i))
  returning id into v_id;

  insert into inventory_items (receipt_id, name, category, quantity, purchased_qty,
    unit, unit_price, purchase_date, expiry_date, expiry_source)
  select v_id, i->>'name', coalesce(c.category, 'other'),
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

-- Mark all or part of an item as consumed, expired or discarded
create or replace function public.resolve_item(
  p_item_id uuid, p_action text, p_qty numeric)
returns void language plpgsql set search_path = public as $$
declare v inventory_items;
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
      quantity_wasted, unit_price, reason)
    values (v.user_id, v.id, v.name, v.category, p_qty, v.unit_price, p_action);
  end if;

  if p_qty = v.quantity then
    update inventory_items set status = p_action, quantity = 0, updated_at = now()
     where id = p_item_id;
  else
    update inventory_items set quantity = quantity - p_qty, updated_at = now()
     where id = p_item_id;
  end if;
end; $$;

revoke execute on function public.confirm_receipt(text, date, jsonb) from public, anon;
grant execute on function public.confirm_receipt(text, date, jsonb) to authenticated;
revoke execute on function public.resolve_item(uuid, text, numeric) from public, anon;
grant execute on function public.resolve_item(uuid, text, numeric) to authenticated;
