-- Round 2, R10 (20 Dec 2026): everything the new Home screen shows, in one
-- call, with the same rules as Reports (counted_invoices: no drafts, no
-- cancelled and no deleted invoices).
--   p_from..p_to            the period chips (Today, Week, Month, Year, Custom)
--   p_prev_from..p_prev_to  the period Sales is compared with
--   p_today, p_days         the bar chart: the last p_days days up to p_today
-- "To collect", the overdue split and "Needs attention" are as of p_today,
-- whatever the period. The phone works the same out offline
-- (lib/offline/local_queries.dart, localHomeSummary).
begin;

create or replace function public.home_summary(
  p_from date,
  p_to date,
  p_prev_from date,
  p_prev_to date,
  p_today date,
  p_days int default 7
)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with business as (select public.viewing_business() as id),
  every_invoice as (select * from public.counted_invoices(null, null)),
  period as (
    select * from every_invoice where invoice_date between p_from and p_to
  ),
  open_invoices as (select * from every_invoice where balance_amount > 0),
  received as (
    select p.amount,
           coalesce(nullif(btrim(p.payment_method), ''),
                    nullif(btrim(p.payment_mode), ''), 'other') as method
    from public.payments p
    join every_invoice i on i.id = p.invoice_id
    where p.payment_date between p_from and p_to
  ),
  quotes as (
    select q.* from public.quotations q, business b where q.user_id = b.id
  ),
  phone_of as (
    -- A customer's mobile, by name (invoices keep the name as typed).
    select distinct on (lower(btrim(c.name))) lower(btrim(c.name)) as name, c.phone
    from public.customers c, business b
    where c.user_id = b.id and btrim(coalesce(c.phone, '')) <> ''
    order by lower(btrim(c.name)), c.is_active desc, c.created_at
  ),
  days as (
    select (p_today - g)::date as day
    from generate_series(0, greatest(least(p_days, 31), 1) - 1) as g
  )
  select jsonb_build_object(
    'sales', (select coalesce(sum(total_amount), 0) from period),
    'invoice_count', (select count(*) from period),
    'prev_sales', (select coalesce(sum(total_amount), 0) from every_invoice
                   where invoice_date between p_prev_from and p_prev_to),
    'collected', (select coalesce(sum(amount), 0) from received),
    'payment_count', (select count(*) from received),
    'quotation_count', (select count(*) from quotes
                        where quotation_date between p_from and p_to),
    'to_collect', (select coalesce(sum(balance_amount), 0) from open_invoices),
    'unpaid_count', (select count(*) from open_invoices),
    'overdue', (select coalesce(sum(balance_amount), 0) from open_invoices
                where due_date < p_today),
    'overdue_count', (select count(*) from open_invoices where due_date < p_today),
    'days', (
      select jsonb_agg(jsonb_build_object('day', d.day, 'sales', d.sales,
                                          'count', d.n) order by d.day)
      from (
        select days.day, coalesce(sum(i.total_amount), 0) as sales, count(i.id) as n
        from days
        left join every_invoice i on i.invoice_date = days.day
        group by days.day
      ) d),
    'overdue_invoices', coalesce((
      select jsonb_agg(o order by o.due_date, o.invoice_number)
      from (
        select i.id, i.invoice_number, i.customer_name, i.due_date,
               i.total_amount, i.paid_amount, i.balance_amount,
               (p_today - i.due_date) as days_overdue,
               (select ph.phone from phone_of ph
                where ph.name = lower(btrim(i.customer_name))) as phone
        from open_invoices i
        where i.due_date < p_today
        order by i.due_date, i.invoice_number
        limit 5
      ) o), '[]'::jsonb),
    'expiring_quotations', coalesce((
      select jsonb_agg(q order by q.valid_until, q.quotation_number)
      from (
        select x.id, x.quotation_number, x.customer_name, x.quotation_date,
               x.valid_until, x.total_amount,
               (x.valid_until - p_today) as days_left,
               (select ph.phone from phone_of ph
                where ph.name = lower(btrim(x.customer_name))) as phone
        from quotes x
        where x.status in ('draft', 'sent')
          and x.converted_invoice_id is null
          and x.valid_until between p_today and p_today + 2
        order by x.valid_until, x.quotation_number
        limit 5
      ) q), '[]'::jsonb),
    'methods', coalesce((
      select jsonb_agg(m order by m.amount desc, m.method)
      from (
        select method, sum(amount) as amount, count(*) as count
        from received group by method
      ) m), '[]'::jsonb),
    'top_customers', coalesce((
      select jsonb_agg(c order by c.sales desc, c.customer)
      from (
        select coalesce(nullif(btrim(customer_name), ''), 'Unnamed customer') as customer,
               sum(total_amount) as sales
        from period group by 1 order by 2 desc, 1 limit 3
      ) c), '[]'::jsonb),
    'best_sellers', coalesce((
      select jsonb_agg(s order by s.quantity desc, s.item)
      from (
        select coalesce(nullif(btrim(it.item_name), ''), 'Unnamed item') as item,
               sum(it.quantity) as quantity
        from period i
        join public.invoice_items it on it.invoice_id = i.id
        group by 1 order by 2 desc, 1 limit 3
      ) s), '[]'::jsonb)
  );
$$;

revoke all on function public.home_summary(date, date, date, date, date, int) from public, anon;
grant execute on function public.home_summary(date, date, date, date, date, int) to authenticated;

notify pgrst, 'reload schema';
commit;
