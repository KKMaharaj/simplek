-- Part O2 (change request 29 Nov 2026): each phone has its own invoice
-- series. The owner decided on 29 Nov 2026 that each device gets its own
-- series, so the phone can number invoices with no internet and two devices
-- never use the same number.
-- * devices: the first time an account signs in on a phone (online), that
--   install gets the next code for the business: P1, P2, … A reinstall or a
--   new phone gets a new code; the old series simply ends.
-- * Phone numbers look like INV/2026-27/P1-01 (QTN/… for quotations). The
--   main series (web) ignores them, so INV/2026-27/24 carries on as before.
-- * A number from a phone series must belong to one of the business's
--   devices; a duplicate is refused by the unique index (never renumbered).
-- * save_invoice: a phone-series invoice is never refused for the plan
--   limit (it was already numbered and maybe shared), and an edit made on a
--   phone is refused with EDIT_CONFLICT when the server's copy changed after
--   the phone last saw it (Part O4).
-- * report_documents_issued: GSTR-1 "documents issued", one line per series.
begin;

create table if not exists public.devices (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references auth.users(id) on delete cascade,
  code text not null check (code ~ '^P[0-9]+$'),
  install_id text not null,
  device_name text not null default '',
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  unique (business_id, code),
  unique (business_id, install_id)
);
alter table public.devices enable row level security;
revoke all on table public.devices from public, anon, authenticated;

-- The code of this install for the caller's business, made the first time.
create or replace function public.register_device(p_install_id text, p_device_name text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  owner uuid := auth.uid();
  found_code text;
  next_code integer;
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if coalesce(btrim(p_install_id), '') = '' or length(p_install_id) > 100 then
    raise exception 'Invalid install id' using errcode = '22000';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('devices-' || owner::text, 0));
  update public.devices
    set last_seen_at = now(),
        device_name = coalesce(nullif(left(btrim(coalesce(p_device_name, '')), 80), ''), device_name)
    where business_id = owner and install_id = p_install_id
    returning code into found_code;
  if found_code is not null then
    return jsonb_build_object('code', found_code, 'new', false);
  end if;
  select coalesce(max(substr(code, 2)::integer), 0) + 1 into next_code
    from public.devices where business_id = owner;
  insert into public.devices (business_id, code, install_id, device_name)
  values (owner, 'P' || next_code, p_install_id, left(btrim(coalesce(p_device_name, '')), 80));
  return jsonb_build_object('code', 'P' || next_code, 'new', true);
end;
$$;
revoke all on function public.register_device(text, text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;

-- A phone-series number must be one of the business's own devices'.
create or replace function public.document_series_rules()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  number text := to_jsonb(new) ->> case when tg_table_name = 'invoices' then 'invoice_number' else 'quotation_number' end;
  series_code text := substring(upper(btrim(coalesce(number, ''))) from '/(P[0-9]+)-[0-9]+$');
begin
  if series_code is not null and not exists (
       select 1 from public.devices d where d.business_id = new.user_id and d.code = series_code) then
    raise exception 'The number % belongs to a phone series this business doesn''t have.', number
      using errcode = '22000', hint = 'UNKNOWN_SERIES';
  end if;
  return new;
end;
$$;
drop trigger if exists invoice_series_rules on public.invoices;
create trigger invoice_series_rules before insert or update of invoice_number on public.invoices
  for each row execute function public.document_series_rules();
drop trigger if exists quotation_series_rules on public.quotations;
create trigger quotation_series_rules before insert or update of quotation_number on public.quotations
  for each row execute function public.document_series_rules();

-- Each series with its device, last numbers and last seen (Settings for the
-- owner, Admin for the super admin).
create or replace function public.device_series(p_business uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  business uuid := coalesce(p_business, auth.uid());
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if business <> auth.uid() and not public.is_super_admin() then
    raise exception 'Not found' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
      'code', d.code, 'device_name', d.device_name, 'created_at', d.created_at,
      'last_seen_at', d.last_seen_at,
      'invoices', (select count(*) from public.invoices i where i.user_id = business
                   and upper(i.invoice_number) ~ ('/' || d.code || '-[0-9]+$')),
      'last_invoice', (select i.invoice_number from public.invoices i where i.user_id = business
                       and upper(i.invoice_number) ~ ('/' || d.code || '-[0-9]+$')
                       order by public.document_financial_year(i.invoice_date) desc,
                         substring(i.invoice_number from '([0-9]+)$')::numeric desc limit 1),
      'last_quotation', (select q.quotation_number from public.quotations q where q.user_id = business
                       and upper(q.quotation_number) ~ ('/' || d.code || '-[0-9]+$')
                       order by public.document_financial_year(q.quotation_date) desc,
                         substring(q.quotation_number from '([0-9]+)$')::numeric desc limit 1)
    ) order by substr(d.code, 2)::integer)
    from public.devices d where d.business_id = business), '[]'::jsonb);
end;
$$;
revoke all on function public.device_series(uuid) from public, anon;
grant execute on function public.device_series(uuid) to authenticated;

-- The main series ignores phone-series numbers.
create or replace function public.allocate_business_document_number(kind text, prefix text, dated date)
returns text language plpgsql security definer set search_path = public as $$
declare
  owner uuid := auth.uid();
  fy integer := public.document_financial_year(dated);
  clean_prefix text := upper(btrim(prefix));
  highest numeric;
  allocated bigint;
begin
  if owner is null then raise exception 'Authentication required' using errcode = '28000'; end if;
  if fy is null or clean_prefix is null or clean_prefix !~ '^[A-Z0-9-]{1,20}$' then
    raise exception 'Invalid document date or prefix';
  end if;
  if kind = 'invoice' then
    select coalesce(max(substring(invoice_number from '([0-9]+)$')::numeric),0)
      into highest from public.invoices
      where user_id = owner and public.document_financial_year(invoice_date) = fy
        and upper(invoice_number) !~ '/P[0-9]+-[0-9]+$';
  elsif kind = 'quotation' then
    select coalesce(max(substring(quotation_number from '([0-9]+)$')::numeric),0)
      into highest from public.quotations
      where user_id = owner and public.document_financial_year(quotation_date) = fy
        and upper(quotation_number) !~ '/P[0-9]+-[0-9]+$';
  else raise exception 'Invalid document type';
  end if;
  if highest >= 9223372036854775806 then raise exception 'Document number range exceeded'; end if;
  insert into public.business_document_counters(user_id,document_type,financial_year,last_number)
    values(owner,kind,fy,highest::bigint+1)
    on conflict(user_id,document_type,financial_year) do update
      set last_number = greatest(business_document_counters.last_number+1, excluded.last_number)
    returning last_number into allocated;
  return clean_prefix || '/' || fy::text || '-' || right((fy+1)::text,2) || '/' ||
    case when allocated < 10 then '0' || allocated::text else allocated::text end;
end;
$$;
revoke all on function public.allocate_business_document_number(text,text,date) from public, anon, authenticated;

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
      where user_id = owner and public.document_financial_year(invoice_date) = fy
        and upper(invoice_number) !~ '/P[0-9]+-[0-9]+$';
  elsif p_kind = 'quotation' then
    select coalesce(max(substring(quotation_number from '([0-9]+)$')::numeric), 0)
      into highest from public.quotations
      where user_id = owner and public.document_financial_year(quotation_date) = fy
        and upper(quotation_number) !~ '/P[0-9]+-[0-9]+$';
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

-- GSTR-1 "documents issued": each series from its first to its last number,
-- with how many were issued and how many were cancelled or deleted.
create or replace function public.report_documents_issued(
  p_from date default null,
  p_to date default null
)
returns table (
  series text,
  first_number text,
  last_number text,
  total bigint,
  cancelled bigint
)
language sql
stable
security definer
set search_path = public
as $$
  with docs as (
    select i.invoice_number as number,
      regexp_replace(upper(btrim(i.invoice_number)), '[0-9]+$', '') as series,
      substring(i.invoice_number from '([0-9]+)$')::numeric as counter,
      (i.status = 'cancelled' or i.deleted_at is not null) as cancelled
    from public.invoices i
    where auth.uid() is not null
      and i.user_id = public.viewing_business()
      and i.is_tax_invoice
      and i.status <> 'draft'
      and i.invoice_number is not null
      and (p_from is null or i.invoice_date >= p_from)
      and (p_to is null or i.invoice_date <= p_to)
  )
  select series,
    (array_agg(number order by counter nulls first, number))[1],
    (array_agg(number order by counter desc nulls last, number desc))[1],
    count(*), count(*) filter (where cancelled)
  from docs
  group by series
  order by series;
$$;
revoke all on function public.report_documents_issued(date, date) from public, anon;
grant execute on function public.report_documents_issued(date, date) to authenticated;

-- Part O2/O4: save_invoice with phone numbers and the edit check.


create or replace function public.save_invoice(
  p_invoice_id uuid,
  p_header jsonb,
  p_items jsonb,
  p_is_edit boolean default false,
  p_number_prefix text default 'INV',
  p_description text default null,
  p_as_draft boolean default false
)
returns public.invoices
language plpgsql
security invoker
set search_path = public
as $$
declare
  owner uuid := auth.uid();
  is_edit boolean := p_is_edit;
  as_draft boolean := coalesce(p_as_draft, false);
  was_draft boolean := false;
  invoice_row public.invoices;
  invoice_date_value date := (p_header->>'invoice_date')::date;
  requested_number text := nullif(upper(btrim(p_header->>'invoice_number')), '');
  -- Part O2: a number from a phone's own series (…/P1-07).
  device_number boolean := coalesce(requested_number ~ '/P[0-9]+-[0-9]+$', false);
  base_updated_at timestamptz := nullif(p_header->>'base_updated_at', '')::timestamptz;
  force_edit boolean := coalesce((p_header->>'force')::boolean, false);
  new_description text := nullif(btrim(p_description), '');
  strict_rule boolean := coalesce(p_header->>'money_rule', '') = 'paise-v1';
  tax_type_value text := coalesce(nullif(p_header->>'tax_type', ''), 'none');
  intra boolean;
  lines jsonb;
  mismatched_line int;
  s_subtotal numeric;
  s_tax numeric;
  s_cgst numeric;
  s_sgst numeric;
  s_igst numeric;
  total numeric;
begin
  if owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if p_invoice_id is null then raise exception 'Invoice id is required'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'An invoice needs at least one item';
  end if;
  if tax_type_value not in ('none', 'cgst_sgst', 'igst') then
    raise exception 'Invalid tax type';
  end if;
  intra := tax_type_value <> 'igst';

  -- The server's own amounts for every line, in the order sent.
  with sent as (
    select ord, item,
      round(coalesce((item->>'quantity')::numeric, 0), 3) as quantity,
      round(coalesce((item->>'unit_price')::numeric, 0), 2) as unit_price,
      round(coalesce((item->>'gst_rate')::numeric, 0), 2) as gst_rate
    from jsonb_array_elements(p_items) with ordinality as e(item, ord)
  ), taxable as (
    select *, round(quantity * unit_price, 2) as taxable_amount from sent
  ), taxed as (
    select *, round(taxable_amount * gst_rate / 100, 2) as tax_amount from taxable
  )
  select jsonb_agg(
           item || jsonb_build_object(
             'quantity', quantity,
             'unit_price', unit_price,
             'gst_rate', gst_rate,
             'taxable_amount', taxable_amount,
             'tax_amount', tax_amount,
             'cgst_amount', case when intra then round(tax_amount / 2, 2) else 0 end,
             'sgst_amount', case when intra then tax_amount - round(tax_amount / 2, 2) else 0 end,
             'igst_amount', case when intra then 0 else tax_amount end,
             'total_amount', taxable_amount + tax_amount,
             '_ord', ord
           ) order by ord),
         min(ord) filter (where strict_rule and (
           (item->>'taxable_amount')::numeric is distinct from taxable_amount
           or (item->>'tax_amount')::numeric is distinct from tax_amount
           or coalesce((item->>'cgst_amount')::numeric, 0)
                is distinct from case when intra then round(tax_amount / 2, 2) else 0 end
           or coalesce((item->>'sgst_amount')::numeric, 0)
                is distinct from case when intra then tax_amount - round(tax_amount / 2, 2) else 0 end
           or coalesce((item->>'igst_amount')::numeric, 0)
                is distinct from case when intra then 0 else tax_amount end
           or (item->>'total_amount')::numeric is distinct from taxable_amount + tax_amount
         ))
    into lines, mismatched_line
    from taxed;

  select sum((l->>'taxable_amount')::numeric), sum((l->>'tax_amount')::numeric),
         sum((l->>'cgst_amount')::numeric), sum((l->>'sgst_amount')::numeric),
         sum((l->>'igst_amount')::numeric)
    into s_subtotal, s_tax, s_cgst, s_sgst, s_igst
    from jsonb_array_elements(lines) as l;
  total := round(s_subtotal + s_tax, 0);

  if strict_rule then
    if mismatched_line is not null then
      raise exception 'The amounts on line % do not match the server''s calculation. Update the app and try again.', mismatched_line
        using errcode = '22000';
    end if;
    if (p_header->>'subtotal')::numeric is distinct from s_subtotal
       or (p_header->>'tax_amount')::numeric is distinct from s_tax
       or coalesce((p_header->>'cgst_amount')::numeric, 0) is distinct from s_cgst
       or coalesce((p_header->>'sgst_amount')::numeric, 0) is distinct from s_sgst
       or coalesce((p_header->>'igst_amount')::numeric, 0) is distinct from s_igst
       or (p_header->>'total_amount')::numeric is distinct from total then
      raise exception 'The invoice totals do not match the server''s calculation. Update the app and try again.'
        using errcode = '22000';
    end if;
    if (tax_type_value = 'none') <> (s_tax = 0) then
      raise exception 'The tax type does not match the items. Update the app and try again.'
        using errcode = '22000';
    end if;
  elsif s_tax = 0 then
    tax_type_value := 'none';
  elsif tax_type_value = 'none' then
    -- An older app with tax but no tax type: the lines were already split
    -- as within the state ('none' is not 'igst'), so say so.
    tax_type_value := 'cgst_sgst';
  end if;

  -- Serialises concurrent retries of the same invoice.
  perform pg_advisory_xact_lock(hashtextextended(p_invoice_id::text, 0));

  select * into invoice_row from public.invoices
    where id = p_invoice_id and user_id = owner
    for update;

  if is_edit and not found then raise exception 'Invoice not found'; end if;
  if not is_edit and found then
    if exists (select 1 from public.invoice_items where invoice_id = p_invoice_id) then
      return invoice_row;
    end if;
    -- A header stranded without items by an older app version: complete it.
    is_edit := true;
  end if;
  was_draft := is_edit and invoice_row.status = 'draft';
  -- Part O4: edited on two devices. A phone sends the time of the copy it
  -- edited; when the server's copy changed after that, the phone asks
  -- "Keep theirs / Use mine" instead of overwriting.
  if is_edit and base_updated_at is not null and not force_edit
     and invoice_row.updated_at > base_updated_at + interval '1 second' then
    raise exception 'This invoice was changed on another device.'
      using errcode = '40001', hint = 'EDIT_CONFLICT';
  end if;
  -- C14: a draft can become an invoice, never the other way round.
  if as_draft and is_edit and not was_draft then
    raise exception 'An issued invoice can''t go back to being a draft' using errcode = '22000';
  end if;

  -- Super admin S2/S4: a paused account can't save; a new invoice is
  -- refused at the plan limit while "Enforce plan limits" is on.
  perform public.require_active_account(owner);
  -- C14: a draft doesn't count; it is checked when it becomes an invoice.
  -- Part O4: an invoice from a phone's own series was numbered (and maybe
  -- shared) on the phone already, so the limit applies to the next one.
  if not as_draft and (not is_edit or was_draft) and not device_number then
    perform public.check_invoice_limit(owner);
  end if;

  if is_edit then
    perform public.audit_invoice(p_invoice_id, 'edit');
    update public.invoices set
      -- C14: a draft has no number yet (older drafts keep theirs); it gets
      -- the next number when it is saved as an invoice.
      invoice_number = case
        when as_draft then invoice_row.invoice_number
        when was_draft then coalesce(requested_number, invoice_row.invoice_number,
          public.next_invoice_number(p_number_prefix, invoice_date_value))
        else coalesce(requested_number, invoice_row.invoice_number)
      end,
      customer_name = p_header->>'customer_name',
      customer_gstin = coalesce(p_header->>'customer_gstin', ''),
      invoice_date = invoice_date_value,
      due_date = (p_header->>'due_date')::date,
      subtotal = s_subtotal,
      tax_amount = s_tax,
      total_amount = total,
      -- Uses the locked paid amount, never a value the client read earlier.
      balance_amount = greatest(total - invoice_row.paid_amount, 0),
      status = case
        when as_draft then 'draft'
        when invoice_row.status = 'cancelled' then 'cancelled'
        when invoice_row.paid_amount >= total then 'paid'
        when invoice_row.paid_amount > 0 then 'partial'
        else 'sent'
      end,
      terms = p_header->>'terms',
      place_of_supply = coalesce(p_header->>'place_of_supply', ''),
      tax_type = tax_type_value,
      cgst_amount = s_cgst,
      sgst_amount = s_sgst,
      igst_amount = s_igst,
      description = case
        when p_description is null then invoice_row.description
        else new_description
      end
    where id = p_invoice_id
    returning * into invoice_row;
    if not found then raise exception 'Invoice not found'; end if;
    delete from public.invoice_items where invoice_id = p_invoice_id;
  else
    insert into public.invoices (
      id, user_id, invoice_number, customer_name, customer_gstin, invoice_date,
      due_date, status, subtotal, tax_amount, total_amount, balance_amount,
      terms, place_of_supply, tax_type, cgst_amount, sgst_amount, igst_amount,
      description
    ) values (
      p_invoice_id,
      owner,
      case when as_draft then null
        else coalesce(requested_number, public.next_invoice_number(p_number_prefix, invoice_date_value)) end,
      p_header->>'customer_name',
      coalesce(p_header->>'customer_gstin', ''),
      invoice_date_value,
      (p_header->>'due_date')::date,
      case when as_draft then 'draft' when total <= 0 then 'paid' else 'sent' end,
      s_subtotal,
      s_tax,
      total,
      total,
      p_header->>'terms',
      coalesce(p_header->>'place_of_supply', ''),
      tax_type_value,
      s_cgst,
      s_sgst,
      s_igst,
      new_description
    )
    returning * into invoice_row;
  end if;

  insert into public.invoice_items (
    invoice_id, product_id, product_name, item_name, quantity, uqc_code,
    unit_price, taxable_amount, gst_rate, tax_amount,
    cgst_amount, sgst_amount, igst_amount, total_amount
  )
  select
    p_invoice_id, item.product_id, item.item_name, item.item_name, item.quantity, item.uqc_code,
    item.unit_price, item.taxable_amount, item.gst_rate, item.tax_amount,
    item.cgst_amount, item.sgst_amount, item.igst_amount, item.total_amount
  from jsonb_to_recordset(lines) as item(
    product_id uuid, item_name text, quantity numeric, uqc_code text,
    unit_price numeric, taxable_amount numeric, gst_rate numeric, tax_amount numeric,
    cgst_amount numeric, sgst_amount numeric, igst_amount numeric, total_amount numeric,
    _ord int
  )
  order by item._ord;

  return invoice_row;
end;
$$;

revoke all on function public.save_invoice(uuid, jsonb, jsonb, boolean, text, text, boolean) from public, anon;
grant execute on function public.save_invoice(uuid, jsonb, jsonb, boolean, text, text, boolean) to authenticated;

notify pgrst, 'reload schema';
commit;
