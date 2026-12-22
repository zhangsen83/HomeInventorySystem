-- Run once in the Supabase SQL Editor, AFTER 07_discounts_and_noodles.sql.
-- The 'noodles' default_storage update below is a silent no-op if 07 has not run
-- (that category row does not exist yet), so run 07 first.
-- Adds a storage area (fridge/freezer/shelves/boxes) to each pantry item.

alter table public.category_shelf_life
  add column if not exists default_storage text not null default 'fridge';

update public.category_shelf_life set default_storage = 'freezer' where category = 'frozen';
update public.category_shelf_life set default_storage = 'shelves'
  where category in ('dry_canned', 'noodles', 'beverages', 'snacks', 'condiments', 'bakery');
update public.category_shelf_life set default_storage = 'boxes' where category = 'fruits';

alter table public.inventory_items add column if not exists storage text;

-- confirm_receipt does not set storage, so new rows get it from the category default.
create or replace function public.set_default_storage() returns trigger
language plpgsql set search_path = public as $$
begin
  new.storage := coalesce(new.storage,
    (select default_storage from category_shelf_life where category = new.category), 'fridge');
  return new;
end; $$;

drop trigger if exists inventory_items_default_storage on public.inventory_items;
create trigger inventory_items_default_storage before insert on public.inventory_items
  for each row execute function public.set_default_storage();

update public.inventory_items i set storage = coalesce(
  (select default_storage from public.category_shelf_life c where c.category = i.category), 'fridge')
where storage is null;

alter table public.inventory_items alter column storage set not null;
alter table public.inventory_items drop constraint if exists inventory_items_storage_check;
alter table public.inventory_items add constraint inventory_items_storage_check
  check (storage in ('fridge', 'freezer', 'shelves', 'boxes'));

-- The view uses i.*, which froze its column list; recreate it (same as 04_views.sql) to add storage.
drop view if exists public.inventory_with_risk;
create view public.inventory_with_risk with (security_invoker = true) as
select i.*,
  (i.expiry_date - today_my()) as days_left,
  case when i.expiry_date - today_my() < 0 then 1.0
       else round(1.0 / ((i.expiry_date - today_my()) + 1), 3) end as risk_score
from public.inventory_items i
where i.status = 'active';

-- Verify (then delete the test receipt's item):
-- select confirm_receipt('Test', null, '[{"name":"Ais krim","quantity":1,"unit_price":5,"category":"frozen"}]');
-- select name, storage from inventory_with_risk where name = 'Ais krim';   -- expect 1 row, storage = freezer
