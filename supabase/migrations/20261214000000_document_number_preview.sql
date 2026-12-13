-- C13 (13 Dec 2026): a new invoice or quotation shows the number Simplek
-- will use. preview_document_number() works it out exactly as
-- allocate_business_document_number() does (the higher of the counter + 1
-- and the highest number in that financial year + 1) but only reads: it
-- never uses a number up. If someone else saves first, the save still takes
-- the next free number and the app says so.
begin;

create or replace function public.preview_document_number(
  p_kind text,
  p_prefix text,
  p_date date default current_date
)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  owner uuid := auth.uid();
  fy integer := public.document_financial_year(p_date);
  clean_prefix text := upper(btrim(p_prefix));
  highest numeric;
  counter bigint;
  next_number bigint;
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if fy is null or clean_prefix is null or clean_prefix !~ '^[A-Z0-9-]{1,20}$' then
    raise exception 'Invalid document date or prefix';
  end if;
  if p_kind = 'invoice' then
    select coalesce(max(substring(invoice_number from '([0-9]+)$')::numeric), 0)
      into highest from public.invoices
      where user_id = owner and public.document_financial_year(invoice_date) = fy;
  elsif p_kind = 'quotation' then
    select coalesce(max(substring(quotation_number from '([0-9]+)$')::numeric), 0)
      into highest from public.quotations
      where user_id = owner and public.document_financial_year(quotation_date) = fy;
  else
    raise exception 'Invalid document type';
  end if;
  if highest >= 9223372036854775806 then
    raise exception 'Document number range exceeded';
  end if;
  select last_number into counter
    from public.business_document_counters
    where user_id = owner and document_type = p_kind and financial_year = fy;
  next_number := greatest(coalesce(counter, 0) + 1, highest::bigint + 1);
  return clean_prefix || '/' || fy::text || '-' || right((fy + 1)::text, 2) || '/' ||
    case when next_number < 10 then '0' || next_number::text else next_number::text end;
end;
$$;

revoke all on function public.preview_document_number(text, text, date) from public, anon;
grant execute on function public.preview_document_number(text, text, date) to authenticated;

notify pgrst, 'reload schema';
commit;
