-- Run once in the Supabase SQL Editor, after 13_confirm_receipt_storage.sql.
-- Recipes the user cooked ("I cooked this"), for "Or cook one you made before".
-- Each row belongs to one account and only its owner can see or change it.

create table if not exists public.cooked_recipes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  recipe jsonb not null, -- the recipe as /recipes/generate returned it
  cooked_at timestamptz not null default now()
);

create index if not exists cooked_recipes_user_cooked on public.cooked_recipes (user_id, cooked_at desc);

alter table public.cooked_recipes enable row level security;

drop policy if exists "own cooked recipes" on public.cooked_recipes;
create policy "own cooked recipes" on public.cooked_recipes for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
