-- Part O4 (change request 29 Nov 2026): a quotation converted on a phone
-- becomes an invoice in the phone's own series, online or offline.
-- convert_quotation_to_invoice takes the number the phone gave it and the
-- invoice's id (so an upload that is sent twice makes one invoice). An
-- invoice from a phone series is never refused for the plan limit, as in
-- save_invoice. Without the new arguments it works as before (web, older
-- apps).
-- Edited on two devices: whichever the owner keeps ("Keep theirs" or "Use
-- mine"), both copies are written to the audit log (log_edit_conflict).
begin;

alter table public.audit_log drop constraint if exists audit_log_action_check;
alter table public.audit_log add constraint audit_log_action_check check (action in (
  'edit', 'delete', 'restore', 'plan_change', 'password_reset', 'suspend', 'reactivate',
  'setting_change', 'integration_change', 'support_view', 'note_added', 'deletion_started',
  'data_export', 'list_export', 'plan_saved', 'access_given', 'access_removed',
  'tally_rename', 'tally_export', 'admin_login', 'admin_login_failed', 'gst_switch',
  'edit_conflict'));

create or replace function public.log_edit_conflict(
  p_invoice_id uuid,
  p_choice text,
  p_mine jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  owner uuid := auth.uid();
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_choice not in ('keep_theirs', 'use_mine') then
    raise exception 'Invalid choice' using errcode = '22000';
  end if;
  insert into public.audit_log (business_id, actor_id, action, entity, entity_id, old_values)
  select i.user_id, owner, 'edit_conflict', 'invoice', i.id,
    jsonb_build_object(
      'choice', p_choice,
      'theirs', jsonb_build_object(
        'invoice', to_jsonb(i),
        'items', coalesce((
          select jsonb_agg(to_jsonb(it) order by it.id)
          from public.invoice_items it where it.invoice_id = i.id), '[]'::jsonb)),
      'mine', coalesce(p_mine, '{}'::jsonb))
  from public.invoices i
  where i.id = p_invoice_id and i.user_id = owner;
  if not found then
    raise exception 'Invoice not found' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.log_edit_conflict(uuid, text, jsonb) from public, anon;
grant execute on function public.log_edit_conflict(uuid, text, jsonb) to authenticated;

drop function if exists public.convert_quotation_to_invoice(uuid, date, text);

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
    tax_type, cgst_amount, sgst_amount, igst_amount, description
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
    quotation_row.description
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

notify pgrst, 'reload schema';
commit;
