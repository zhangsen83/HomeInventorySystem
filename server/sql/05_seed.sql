-- Conservative default shelf lives in days. Users can edit any item's date.
insert into public.category_shelf_life (category, default_days) values
  ('dairy', 7), ('eggs', 21), ('meat', 3), ('poultry', 2), ('seafood', 2),
  ('bakery', 4), ('fruits', 5), ('vegetables', 5), ('frozen', 90),
  ('dry_canned', 365), ('noodles', 180), ('cooking', 365), ('baking', 365),
  ('dry_goods', 365), ('beverages', 180), ('snacks', 90),
  ('condiments', 180), ('other', 14);
