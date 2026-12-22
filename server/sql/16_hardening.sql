-- Fixes the Supabase advisor warnings (Database > Advisors). Safe to run more than once.

-- Pin the search path so a caller cannot swap in their own now()/date functions.
alter function public.today_my() set search_path = '';

-- Only the sign-up trigger should run this; nobody may call it through /rest/v1/rpc.
-- Triggers do not need EXECUTE, so sign-up keeps creating profiles.
revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Indexes for foreign keys, so deletes on the parent row do not scan the whole table.
create index if not exists inventory_items_category_idx on public.inventory_items (category);
create index if not exists inventory_items_receipt_id_idx on public.inventory_items (receipt_id);
create index if not exists waste_logs_item_id_idx on public.waste_logs (item_id);

-- Not fixed here: delete_my_account is meant to be called by signed-in users (it deletes only
-- the caller), and leaked-password protection is a switch under Authentication in the dashboard.
