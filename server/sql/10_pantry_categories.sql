-- For a database set up before these categories existed.
-- (New setups already get the shelf-life rows from 05_seed.sql.)
-- Run after 08_storage.sql, which adds default_storage.
-- 'noodles' is included because 08 skips it when it runs before the noodles row exists.

insert into public.category_shelf_life (category, default_days) values
  ('cooking', 365), ('baking', 365), ('dry_goods', 365)
on conflict (category) do nothing;

update public.category_shelf_life set default_storage = 'shelves'
  where category in ('cooking', 'baking', 'dry_goods', 'noodles');
