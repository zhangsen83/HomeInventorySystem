-- Each user sees only their own rows. Waste logs can be added and read but never edited.
alter table public.profiles enable row level security;
alter table public.category_shelf_life enable row level security;
alter table public.receipts enable row level security;
alter table public.inventory_items enable row level security;
alter table public.waste_logs enable row level security;

create policy "own profile" on public.profiles for all to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

create policy "read shelf life" on public.category_shelf_life
  for select to authenticated using (true);

create policy "own receipts" on public.receipts for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "own items" on public.inventory_items for all to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create policy "read own waste" on public.waste_logs for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "add own waste" on public.waste_logs for insert to authenticated
  with check ((select auth.uid()) = user_id);

-- Create a profile row automatically when someone signs up
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id) values (new.id);
  return new;
end; $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
