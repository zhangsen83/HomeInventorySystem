-- Dates use Malaysia time: Supabase runs on UTC, so current_date would be a day behind before 8 am.
create function public.today_my() returns date
language sql stable as $$ select (now() at time zone 'Asia/Kuala_Lumpur')::date $$;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  allergens text[] not null default '{}',
  monthly_budget numeric(10,2) check (monthly_budget >= 0),
  created_at timestamptz not null default now()
);

create table public.category_shelf_life (
  category text primary key,
  default_days int not null check (default_days > 0)
);

create table public.receipts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  store_name text,
  purchase_date date not null default public.today_my(),
  total_amount numeric(10,2) not null default 0,
  created_at timestamptz not null default now()
);

create table public.inventory_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  receipt_id uuid references public.receipts(id) on delete set null,
  name text not null check (char_length(name) between 1 and 120),
  category text not null default 'other' references public.category_shelf_life(category),
  quantity numeric(10,2) not null check (quantity >= 0),
  purchased_qty numeric(10,2) not null check (purchased_qty > 0),
  unit text not null default 'pcs',
  unit_price numeric(10,2) not null default 0 check (unit_price >= 0),
  purchase_date date not null default public.today_my(),
  expiry_date date not null,
  expiry_source text not null default 'estimated'
    check (expiry_source in ('printed', 'estimated', 'manual')),
  status text not null default 'active'
    check (status in ('active', 'consumed', 'expired', 'discarded')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.waste_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  item_id uuid references public.inventory_items(id) on delete set null,
  item_name text not null,
  category text not null,
  quantity_wasted numeric(10,2) not null check (quantity_wasted > 0),
  unit_price numeric(10,2) not null,
  loss_amount numeric(10,2) generated always as (quantity_wasted * unit_price) stored,
  reason text not null check (reason in ('expired', 'discarded')),
  logged_at timestamptz not null default now()
);

create index on public.inventory_items (user_id, status, expiry_date);
create index on public.receipts (user_id, purchase_date);
create index on public.waste_logs (user_id, logged_at);
