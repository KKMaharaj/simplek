-- Round 2, R12 and R13 (20 Dec 2026): the Invoices list in one call.
-- Every invoice has one state, the same one the row shows (R12):
--   draft, paid, overdue (money still due after the due date),
--   part_paid, unpaid; and cancelled (old data, only under All).
-- Returns a page of rows for the chosen state, the count of each state (the
-- chips), and the chosen state's count, total and money still due (the
-- summary strip). Filters: dates, one customer and the search box; sort as
-- the sort menu. The phone does the same offline (localInvoiceList).
begin;

create or replace function public.invoice_list(
  p_state text default 'all',
  p_from date default null,
  p_to date default null,
  p_customer text default null,
  p_term text default null,
  p_with_gstin boolean default false,
  p_today date default current_date,
  p_sort text default 'newest',
  p_offset int default 0,
  p_limit int default 30
)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  with base as (
    select i.id, i.invoice_number, i.customer_name, i.customer_gstin, i.invoice_date,
           i.due_date, i.status, i.total_amount, i.paid_amount, i.balance_amount, i.terms,
           i.place_of_supply, i.created_at, i.is_tax_invoice,
           case
             when i.status = 'draft' then 'draft'
             when i.status = 'cancelled' then 'cancelled'
             when i.status = 'paid' or i.balance_amount <= 0 then 'paid'
             when i.due_date < p_today then 'overdue'
             when i.status = 'partial' then 'part_paid'
             else 'unpaid'
           end as state
    from public.invoices i
    where auth.uid() is not null
      and i.user_id = public.viewing_business()
      and i.deleted_at is null
      and (p_from is null or i.invoice_date >= p_from)
      and (p_to is null or i.invoice_date <= p_to)
      and (coalesce(btrim(p_customer), '') = ''
           or lower(btrim(i.customer_name)) = lower(btrim(p_customer)))
      and (coalesce(btrim(p_term), '') = ''
           or i.invoice_number ilike '%' || btrim(p_term) || '%'
           or i.customer_name ilike '%' || btrim(p_term) || '%'
           or (p_with_gstin and i.customer_gstin ilike '%' || btrim(p_term) || '%'))
  ),
  chosen as (
    select b.*, row_number() over (
      order by
        case when p_sort = 'oldest' then b.invoice_date end asc,
        case when p_sort = 'oldest' then b.created_at end asc,
        case when p_sort = 'amount_desc' then b.total_amount end desc,
        case when p_sort = 'amount_asc' then b.total_amount end asc,
        case when p_sort = 'due' then b.due_date end asc nulls last,
        case when p_sort = 'customer' then lower(btrim(b.customer_name)) end asc,
        b.invoice_date desc, b.created_at desc, b.id
    ) as rn
    from base b
    where coalesce(p_state, 'all') = 'all' or b.state = p_state
  )
  select jsonb_build_object(
    'rows', coalesce((
      select jsonb_agg(to_jsonb(c) - 'rn' order by c.rn)
      from chosen c
      where c.rn > greatest(p_offset, 0)
        and c.rn <= greatest(p_offset, 0) + least(greatest(p_limit, 1), 200)
    ), '[]'::jsonb),
    'total', (select count(*) from chosen),
    'amount', (select coalesce(sum(total_amount), 0) from chosen),
    'due', (select coalesce(sum(balance_amount), 0) from chosen
            where state in ('unpaid', 'overdue', 'part_paid')),
    'counts', jsonb_build_object(
      'all', (select count(*) from base),
      'unpaid', (select count(*) from base where state = 'unpaid'),
      'overdue', (select count(*) from base where state = 'overdue'),
      'part_paid', (select count(*) from base where state = 'part_paid'),
      'paid', (select count(*) from base where state = 'paid'),
      'draft', (select count(*) from base where state = 'draft')
    )
  );
$$;

revoke all on function public.invoice_list(text, date, date, text, text, boolean, date, text, int, int) from public, anon;
grant execute on function public.invoice_list(text, date, date, text, text, boolean, date, text, int, int) to authenticated;

notify pgrst, 'reload schema';
commit;
