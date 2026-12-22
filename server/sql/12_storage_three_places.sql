-- Run once in the Supabase SQL Editor, after 11_foodkeeper_shelf_life.sql.
-- The UI has three storage places (Fridge, Freezer, Shelf), so 'boxes' folds into 'shelves'.

update public.inventory_items set storage = 'shelves' where storage = 'boxes';
update public.category_shelf_life set default_storage = 'shelves' where default_storage = 'boxes';

alter table public.inventory_items drop constraint if exists inventory_items_storage_check;
alter table public.inventory_items add constraint inventory_items_storage_check
  check (storage in ('fridge', 'freezer', 'shelves'));

-- Verify: select storage, count(*) from inventory_items group by storage;   -- no 'boxes'
