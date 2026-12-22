-- For a database set up before the noodles category existed.
-- (New setups already get this from 05_seed.sql.)

-- Instant or dried noodles and pasta. 180 days is a conservative guess.
insert into public.category_shelf_life (category, default_days) values ('noodles', 180)
on conflict (category) do nothing;
