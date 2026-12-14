-- Owner's answer of 14 Dec 2026 (NOTES.md, "Owner's answers" 10): a quotation
-- keeps the customer's GSTIN, so the invoice converted from it keeps it too
-- (before, a converted B2B sale showed as B2C until edited).
-- * quotations.customer_gstin, '' by default (older app versions don't send it).
-- * Existing GST quotations take the GSTIN of their customer when exactly one
--   saved customer has that name, as the invoice form does when editing.
-- * convert_quotation_to_invoice copies it to the invoice (GST quotations only).
begin;

alter table public.quotations add column if not exists customer_gstin text not null default '';

update public.quotations q
set customer_gstin = upper(btrim(c.gstin))
from public.customers c
where q.is_gst_quotation
  and q.customer_gstin = ''
  and c.user_id = q.user_id
  and c.name = q.customer_name
  and btrim(coalesce(c.gstin, '')) <> ''
  and (select count(*) from public.customers c2
       where c2.user_id = q.user_id and c2.name = q.customer_name) = 1;

create or replace function public.convert_quotation_to_invoice(
  p_quotation_id uuid,
  p_invoice_date date default current_date,
  p_number_prefix text default 'INV',
  p_invoice_number text default null,
  p_invoice_id uuid default null
)
returns public.invoices
language plpgsql
security invoker
set search_path = public
as $$
declare
  owner uuid := auth.uid();
  quotation_row public.quotations;
  invoice_row public.invoices;
  given_number text := nullif(upper(btrim(coalesce(p_invoice_number, ''))), '');
  -- Part O2: a number from a phone's own series (…/P1-07).
  device_number boolean := coalesce(given_number ~ '/P[0-9]+-[0-9]+$', false);
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;

  select * into quotation_row from public.quotations
    where id = p_quotation_id and user_id = owner
    for update;
  if not found then raise exception 'Quotation not found'; end if;

  if quotation_row.converted_invoice_id is not null then
    select * into invoice_row from public.invoices
      where id = quotation_row.converted_invoice_id and user_id = owner;
    if found then return invoice_row; end if;
    raise exception 'The converted invoice no longer exists';
  end if;

  if not exists (select 1 from public.quotation_items where quotation_id = p_quotation_id) then
    raise exception 'Quotation has no items to convert';
  end if;

  -- A conversion is a new invoice (S4).
  perform public.require_active_account(owner);
  -- Part O4: an invoice from a phone's series was already numbered (and
  -- maybe shared) on the phone, so the limit applies to the next one.
  if not device_number then
    perform public.check_invoice_limit(owner);
  end if;

  insert into public.invoices (
    id, user_id, invoice_number, customer_name, invoice_date, status,
    subtotal, tax_amount, total_amount, balance_amount, terms, place_of_supply,
    tax_type, cgst_amount, sgst_amount, igst_amount, description, customer_gstin
  )
  select
    coalesce(p_invoice_id, gen_random_uuid()),
    owner,
    coalesce(given_number, public.next_invoice_number(p_number_prefix, p_invoice_date)),
    quotation_row.customer_name,
    p_invoice_date,
    'draft',
    coalesce(sum(item.taxable_amount), 0),
    coalesce(sum(item.tax_amount), 0),
    quotation_row.total_amount,
    quotation_row.total_amount,
    quotation_row.terms,
    quotation_row.place_of_supply,
    case when quotation_row.igst_amount > 0 then 'igst' else 'cgst_sgst' end,
    quotation_row.cgst_amount,
    quotation_row.sgst_amount,
    quotation_row.igst_amount,
    quotation_row.description,
    case when quotation_row.is_gst_quotation then coalesce(quotation_row.customer_gstin, '') else '' end
  from public.quotation_items item
  where item.quotation_id = p_quotation_id
  returning * into invoice_row;

  insert into public.invoice_items (
    invoice_id, product_id, product_name, item_name, quantity, uqc_code,
    unit_price, taxable_amount, gst_rate, tax_amount,
    cgst_amount, sgst_amount, igst_amount, total_amount
  )
  select
    invoice_row.id, product_id, item_name, item_name, quantity, uqc_code,
    unit_price, taxable_amount, gst_rate, tax_amount,
    cgst_amount, sgst_amount, igst_amount, total_amount
  from public.quotation_items
  where quotation_id = p_quotation_id;

  update public.quotations
  set status = 'accepted', converted_invoice_id = invoice_row.id
  where id = p_quotation_id;

  return invoice_row;
end;
$$;
revoke all on function public.convert_quotation_to_invoice(uuid, date, text, text, uuid) from public, anon;
grant execute on function public.convert_quotation_to_invoice(uuid, date, text, text, uuid) to authenticated;

commit;
