-- security_invoker makes views respect RLS; without it a view would show every user's data.

-- Active items with the expiry risk score (clamped to 1.0 once expired,
-- because 1 / (days + 1) divides by zero at -1 days)
create view public.inventory_with_risk with (security_invoker = true) as
select i.*,
  (i.expiry_date - today_my()) as days_left,
  case when i.expiry_date - today_my() < 0 then 1.0
       else round(1.0 / ((i.expiry_date - today_my()) + 1), 3) end as risk_score
from public.inventory_items i
where i.status = 'active';

create view public.spending_by_month with (security_invoker = true) as
select user_id, date_trunc('month', purchase_date)::date as month, category,
  sum(purchased_qty * unit_price)::numeric(10,2) as spent
from public.inventory_items group by user_id, 2, category;

create view public.waste_by_month with (security_invoker = true) as
select user_id,
  date_trunc('month', logged_at at time zone 'Asia/Kuala_Lumpur')::date as month,
  category, sum(loss_amount)::numeric(10,2) as wasted
from public.waste_logs group by user_id, 2, category;

-- Weekly variants (the nice-to-have weekly chart)
create view public.spending_by_week with (security_invoker = true) as
select user_id, date_trunc('week', purchase_date)::date as week, category,
  sum(purchased_qty * unit_price)::numeric(10,2) as spent
from public.inventory_items group by user_id, 2, category;

create view public.waste_by_week with (security_invoker = true) as
select user_id,
  date_trunc('week', logged_at at time zone 'Asia/Kuala_Lumpur')::date as week,
  category, sum(loss_amount)::numeric(10,2) as wasted
from public.waste_logs group by user_id, 2, category;
