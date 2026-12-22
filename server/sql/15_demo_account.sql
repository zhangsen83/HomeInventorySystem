-- Run once in the Supabase SQL Editor, after 14_cooked_recipes.sql (again after 17_history_receipts.sql). The demo account
-- (admin+simpantest@cheahzhangsen.me) must already be signed up; if not, sign it up and run
-- `select public.demo_reset();` afterwards.
--
-- A demo account whose pantry never ages: demo_reset() puts back a fixed pantry, receipts, waste and
-- budget with dates relative to today, and pg_cron runs it every night at 00:00 Malaysia time. So the
-- chicken always has 1 day left, the dashboard always has numbers, and anything added while
-- presenting is gone by the next day. Only the account below is touched; real users never are.

create or replace function public.demo_reset()
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_user uuid := (select id from auth.users where email = 'admin+simpantest@cheahzhangsen.me');
  v_today date := public.today_my();
  v_month date := date_trunc('month', v_today)::date;
  -- Purchases and waste stay inside this month, so "this month" on the dashboard is never empty.
  v_fresh_day date := greatest(v_today - 2, v_month);
  v_staples_day date := greatest(v_today - 9, v_month);
  v_month_start timestamptz := v_month::timestamp at time zone 'Asia/Kuala_Lumpur';
  v_fresh uuid;
  v_staples uuid;
begin
  if v_user is null then
    raise exception 'Demo account not found: sign it up first';
  end if;

  delete from public.pantry_events where user_id = v_user;
  delete from public.waste_logs where user_id = v_user;
  delete from public.inventory_items where user_id = v_user;
  delete from public.receipts where user_id = v_user;
  delete from public.cooked_recipes where user_id = v_user;

  insert into public.profiles (id, display_name, allergens, monthly_budget)
  values (v_user, 'Demo', '{}', 600)
  on conflict (id) do update set display_name = 'Demo', allergens = '{}', monthly_budget = 600;

  insert into public.receipts (user_id, store_name, purchase_date, total_amount)
  values (v_user, 'Lotus''s', v_fresh_day, 45.75) returning id into v_fresh;
  insert into public.receipts (user_id, store_name, purchase_date, total_amount)
  values (v_user, 'AEON', v_staples_day, 49.50) returning id into v_staples;

  -- name, category, storage, quantity, unit, unit price (RM), days to expiry, receipt
  insert into public.inventory_items (user_id, receipt_id, name, category, storage, quantity, purchased_qty,
    unit, unit_price, purchase_date, expiry_date, expiry_source)
  select v_user, case r when 'fresh' then v_fresh else v_staples end, n, c, s, q, q, u, p,
    case r when 'fresh' then v_fresh_day else v_staples_day end, v_today + d, 'estimated'
  from (values
    -- expiring soon: what the recipe generator should cook first
    ('Chicken thigh',       'poultry',    'fridge',   1::numeric, 'pack',   12.90::numeric,  1, 'fresh'),
    ('Bayam (spinach)',     'vegetables', 'fridge',   1, 'pcs',     2.50,  1, 'fresh'),
    ('Bananas',             'fruits',     'shelves',  6, 'pcs',     0.50,  1, 'fresh'),
    ('Fresh milk',          'dairy',      'fridge',   1, 'bottle',  6.95,  2, 'fresh'),
    ('Tauhu (tofu)',        'other',      'fridge',   2, 'pcs',     1.80,  2, 'fresh'),
    ('Gardenia bread',      'bakery',     'shelves',  1, 'loaf',    4.20,  2, 'fresh'),
    ('Tomatoes',            'vegetables', 'fridge',   4, 'pcs',     0.80,  3, 'fresh'),
    ('Eggs',                'eggs',       'fridge',  10, 'pcs',     0.55,  5, 'fresh'),
    -- one already past its date, to show the expired state
    ('Plain yogurt',        'dairy',      'fridge',   1, 'pcs',     3.90, -1, 'fresh'),
    -- staples that last
    ('Frozen prawns',       'frozen',     'freezer',  1, 'pcs',    15.90, 60, 'staples'),
    ('Instant noodles',     'noodles',    'shelves',  5, 'pack',    1.00, 150, 'staples'),
    ('Soy sauce',           'condiments', 'shelves',  1, 'pcs',     4.50, 170, 'staples'),
    ('Coconut milk',        'cooking',    'shelves',  2, 'pcs',     2.60, 200, 'staples'),
    ('Rice 5kg',            'dry_goods',  'shelves',  1, 'bag',    18.90, 300, 'staples')
  ) as t(n, c, s, q, u, p, d, r);

  -- loss_amount is generated from quantity_wasted x unit_price.
  insert into public.waste_logs (user_id, item_name, category, quantity_wasted, unit_price, reason, unit, logged_at)
  values
    (v_user, 'Lettuce', 'vegetables', 1, 3.50, 'expired', 'pcs',
      greatest(now() - interval '3 days', v_month_start)),
    (v_user, 'Roti canai (frozen)', 'frozen', 1, 2.10, 'discarded', 'pack',
      greatest(now() - interval '6 days', v_month_start));
end; $$;

-- security definer: nobody signed in may call it, only the database itself (pg_cron, SQL Editor).
revoke all on function public.demo_reset() from public, anon, authenticated;

create extension if not exists pg_cron;
select cron.schedule('simpan-demo-reset', '0 16 * * *', 'select public.demo_reset()');  -- 16:00 UTC = 00:00 MYT

-- Seed now if the account exists, without failing the setup if it doesn't.
do $$ begin
  if exists (select 1 from auth.users where email = 'admin+simpantest@cheahzhangsen.me') then
    perform public.demo_reset();
  end if;
end $$;

-- Verify: select name, expiry_date - today_my() as days_left from inventory_items i
--   join auth.users u on u.id = i.user_id where u.email = 'admin+simpantest@cheahzhangsen.me' order by 2;
