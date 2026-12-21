-- Round 2, R14 (20 Dec 2026): everything the Reports list works from, in one
-- read-only call for the viewing business: invoices (with their items,
-- including drafts, cancelled and deleted ones, so "Deleted invoices" and
-- "Documents issued" can count them; every other report leaves them out
-- with the counted_invoices rule), payments, quotations, customers and
-- products. The app works each report out from this (lib/reports/), the
-- same way from the phone's offline copy.
begin;

create or replace function public.report_data()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with business as (
    select public.viewing_business() as id where auth.uid() is not null
  ),
  own_invoices as (
    select i.* from public.invoices i join business b on i.user_id = b.id
  )
  select jsonb_build_object(
    'invoices', coalesce((
      select jsonb_agg(
        to_jsonb(i) - 'user_id' - 'deleted_by'
        || jsonb_build_object('items', coalesce((
          select jsonb_agg(to_jsonb(it) - 'invoice_id' order by it.created_at, it.id)
          from public.invoice_items it where it.invoice_id = i.id
        ), '[]'::jsonb))
        order by i.invoice_date, i.created_at)
      from own_invoices i
    ), '[]'::jsonb),
    'payments', coalesce((
      select jsonb_agg(to_jsonb(p) - 'client_request_id' order by p.payment_date, p.created_at)
      from public.payments p join own_invoices i on i.id = p.invoice_id
    ), '[]'::jsonb),
    'quotations', coalesce((
      select jsonb_agg(to_jsonb(q) - 'user_id' order by q.quotation_date, q.created_at)
      from public.quotations q join business b on q.user_id = b.id
    ), '[]'::jsonb),
    'customers', coalesce((
      select jsonb_agg(to_jsonb(c) - 'user_id' order by lower(c.name))
      from public.customers c join business b on c.user_id = b.id
    ), '[]'::jsonb),
    'products', coalesce((
      select jsonb_agg(to_jsonb(pr) - 'user_id' order by lower(pr.name))
      from public.products pr join business b on pr.user_id = b.id
    ), '[]'::jsonb)
  );
$$;

revoke all on function public.report_data() from public, anon;
grant execute on function public.report_data() to authenticated;

notify pgrst, 'reload schema';
commit;
