-- For a database set up before items could carry a discount.
-- (New setups already get this from 03_functions.sql.)

-- Save a reviewed receipt and all its items in one transaction.
-- An item may carry "discount" (RM off the whole line). The price actually paid per unit is
-- stored, so spending and waste figures reflect what the user paid.
create or replace function public.confirm_receipt(
  p_store text, p_purchase_date date, p_items jsonb)
returns uuid language plpgsql set search_path = public as $$
declare
  v_id uuid;
  v_date date := coalesce(p_purchase_date, today_my());
begin
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Receipt has no items';
  end if;

  insert into receipts (store_name, purchase_date, total_amount)
  values (p_store, v_date,
    (select coalesce(sum(greatest((i->>'quantity')::numeric * (i->>'unit_price')::numeric
                - coalesce((i->>'discount')::numeric, 0), 0)), 0)
       from jsonb_array_elements(p_items) i))
  returning id into v_id;

  insert into inventory_items (receipt_id, name, category, quantity, purchased_qty,
    unit, unit_price, purchase_date, expiry_date, expiry_source)
  select v_id, i->>'name', coalesce(c.category, 'other'),
    (i->>'quantity')::numeric, (i->>'quantity')::numeric,
    coalesce(i->>'unit', 'pcs'),
    round(greatest((i->>'quantity')::numeric * (i->>'unit_price')::numeric
                - coalesce((i->>'discount')::numeric, 0), 0) / (i->>'quantity')::numeric, 2),
    v_date,
    coalesce((i->>'expiry_date')::date, v_date + coalesce(c.default_days, 14)),
    case when i->>'expiry_date' is null then 'estimated'
         else coalesce(i->>'expiry_source', 'manual') end
  from jsonb_array_elements(p_items) i
  left join category_shelf_life c on c.category = i->>'category';

  return v_id;
end; $$;
