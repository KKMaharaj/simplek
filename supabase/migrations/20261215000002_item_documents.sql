-- C11 (change request 13 Dec 2026): "View invoices for this item".
-- One call returns a page of the invoices (or quotations) that contain an
-- item, and the summary for the same filters: how many documents, the
-- quantity and the money from this item. Only the business being viewed;
-- deleted, draft and cancelled invoices are left out. A line counts when it
-- points at the item, or (older lines saved without a link) has its name.
create or replace function public.item_documents(
  p_product_id uuid,
  p_kind text default 'invoice',
  p_from date default null,
  p_to date default null,
  p_customer text default null,
  p_status text default null,
  p_search text default null,
  p_limit integer default 25,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_business uuid := public.viewing_business();
  v_item_name text;
  v_term text := nullif(trim(coalesce(p_search, '')), '');
  result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_kind not in ('invoice', 'quotation') then
    raise exception 'Kind must be invoice or quotation' using errcode = '22023';
  end if;
  select p.name into v_item_name
  from public.products p
  where p.id = p_product_id and p.user_id = v_business;
  if v_item_name is null then
    raise exception 'Item not found' using errcode = 'P0002';
  end if;
  v_term := case when v_term is null then null
               else '%' || replace(replace(replace(v_term, '\', '\\'), '%', '\%'), '_', '\_') || '%' end;

  with lines as (
    select i.id as document_id, i.invoice_number as number, i.customer_name,
           i.invoice_date as document_date, i.status, i.total_amount as document_total,
           i.balance_amount, li.quantity, li.uqc_code, li.total_amount as line_amount,
           i.created_at
    from public.invoice_items li
    join public.invoices i on i.id = li.invoice_id
    where p_kind = 'invoice'
      and i.user_id = v_business
      and i.deleted_at is null
      and i.status not in ('draft', 'cancelled')
      and (li.product_id = p_product_id
           or (li.product_id is null and lower(trim(li.item_name)) = lower(trim(v_item_name))))
    union all
    select q.id, q.quotation_number, q.customer_name, q.quotation_date, q.status,
           q.total_amount, null, qi.quantity, qi.uqc_code, qi.total_amount, q.created_at
    from public.quotation_items qi
    join public.quotations q on q.id = qi.quotation_id
    where p_kind = 'quotation'
      and q.user_id = v_business
      and (qi.product_id = p_product_id
           or (qi.product_id is null and lower(trim(qi.item_name)) = lower(trim(v_item_name))))
  ),
  -- One row per document: an item on two lines of one invoice adds up.
  documents as (
    select document_id, number, customer_name, document_date, status, document_total,
           balance_amount, created_at, sum(quantity) as quantity,
           string_agg(distinct uqc_code, ', ') as uqc_code, sum(line_amount) as line_amount
    from lines
    group by document_id, number, customer_name, document_date, status, document_total,
             balance_amount, created_at
  ),
  chosen as (
    select * from documents d
    where (p_from is null or d.document_date >= p_from)
      and (p_to is null or d.document_date <= p_to)
      and (p_customer is null or d.customer_name = p_customer)
      and (p_status is null
           or (p_status = 'unpaid' and coalesce(d.balance_amount, 0) > 0)
           or d.status = p_status)
      and (v_term is null or d.number ilike v_term or d.customer_name ilike v_term)
  )
  select jsonb_build_object(
    'total', (select count(*) from chosen),
    'quantity', (select coalesce(sum(quantity), 0) from chosen),
    'amount', (select coalesce(sum(line_amount), 0) from chosen),
    'units', (select coalesce(jsonb_agg(distinct u), '[]'::jsonb)
              from chosen, unnest(string_to_array(chosen.uqc_code, ', ')) as u),
    'customers', (select coalesce(jsonb_agg(c order by c), '[]'::jsonb)
                  from (select distinct customer_name as c from documents
                        where customer_name is not null limit 300) names),
    'rows', (select coalesce(jsonb_agg(to_jsonb(page) order by page.document_date desc,
                                       page.created_at desc), '[]'::jsonb)
             from (select * from chosen
                   order by document_date desc, created_at desc
                   limit greatest(least(coalesce(p_limit, 25), 200), 1)
                   offset greatest(coalesce(p_offset, 0), 0)) page)
  ) into result;
  return result;
end;
$$;

revoke all on function public.item_documents(uuid, text, date, date, text, text, text, integer, integer)
  from public, anon;
grant execute on function public.item_documents(uuid, text, date, date, text, text, text, integer, integer)
  to authenticated;

-- Finding an item's lines quickly.
create index if not exists invoice_items_product_idx on public.invoice_items (product_id);
create index if not exists quotation_items_product_idx on public.quotation_items (product_id);
