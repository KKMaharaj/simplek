-- Owner's request of 14 Dec 2026: a rate can include GST.
-- * Each invoice and quotation line says whether its rate includes GST
--   (price_includes_gst, false by default, so every saved line keeps its
--   meaning). For such a line: line total = quantity x rate (to the paisa),
--   taxable value = line total x 100 / (100 + GST %) rounded half-up to the
--   paisa, GST = line total - taxable value. unit_price keeps the rate as
--   typed; the excl.-GST rate shown on the PDF is taxable value / quantity.
-- * Each item remembers whether its price includes GST, and the business
--   chooses the default for new lines and new items (exclusive of GST).
-- * save_invoice checks inclusive lines with this rule (money_rule
--   paise-v1); convert_quotation_to_invoice copies the flag.
begin;

alter table public.invoice_items add column if not exists price_includes_gst boolean not null default false;
alter table public.quotation_items add column if not exists price_includes_gst boolean not null default false;
alter table public.products add column if not exists price_includes_gst boolean not null default false;
alter table public.business_profiles add column if not exists prices_include_gst boolean not null default false;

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
      round(coalesce((item->>'gst_rate')::numeric, 0), 2) as gst_rate,
      coalesce((item->>'price_includes_gst')::boolean, false) as price_includes_gst
    from jsonb_array_elements(p_items) with ordinality as e(item, ord)
  ), gross as (
    select *, round(quantity * unit_price, 2) as line_amount from sent
  ), taxable as (
    -- A rate that includes GST: the line total is quantity x rate, and the
    -- taxable value is the part of it before GST (owner's request, 14 Dec 2026).
    select *, case when price_includes_gst
                   then round(line_amount * 100 / (100 + gst_rate), 2)
                   else line_amount end as taxable_amount
    from gross
  ), taxed as (
    select *, case when price_includes_gst
                   then line_amount - taxable_amount
                   else round(taxable_amount * gst_rate / 100, 2) end as tax_amount
    from taxable
  )
  select jsonb_agg(
           item || jsonb_build_object(
             'quantity', quantity,
             'unit_price', unit_price,
             'gst_rate', gst_rate,
             'price_includes_gst', price_includes_gst,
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
    cgst_amount, sgst_amount, igst_amount, total_amount, price_includes_gst
  )
  select
    p_invoice_id, item.product_id, item.item_name, item.item_name, item.quantity, item.uqc_code,
    item.unit_price, item.taxable_amount, item.gst_rate, item.tax_amount,
    item.cgst_amount, item.sgst_amount, item.igst_amount, item.total_amount,
    coalesce(item.price_includes_gst, false)
  from jsonb_to_recordset(lines) as item(
    product_id uuid, item_name text, quantity numeric, uqc_code text,
    unit_price numeric, taxable_amount numeric, gst_rate numeric, tax_amount numeric,
    cgst_amount numeric, sgst_amount numeric, igst_amount numeric, total_amount numeric,
    price_includes_gst boolean, _ord int
  )
  order by item._ord;

  return invoice_row;
end;
$$;

revoke all on function public.save_invoice(uuid, jsonb, jsonb, boolean, text, text, boolean) from public, anon;
grant execute on function public.save_invoice(uuid, jsonb, jsonb, boolean, text, text, boolean) to authenticated;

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
    cgst_amount, sgst_amount, igst_amount, total_amount, price_includes_gst
  )
  select
    invoice_row.id, product_id, item_name, item_name, quantity, uqc_code,
    unit_price, taxable_amount, gst_rate, tax_amount,
    cgst_amount, sgst_amount, igst_amount, total_amount, price_includes_gst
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


-- The Tally export sends the flag, so it can give Tally the rate before GST.
create or replace function public.tally_export_data(
  p_business uuid,
  p_from date,
  p_to date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  business uuid := public.tally_business(p_business);
  result jsonb;
begin
  with profile as (select * from public.business_profiles where user_id = business),
  invs as (
    select i.* from public.invoices i
    where i.user_id = business and i.deleted_at is null
      and i.status not in ('draft', 'cancelled')
      and i.invoice_date between p_from and p_to
  ),
  customer_of as (
    -- The customer record: the linked one, else the first with that name.
    select i.id as invoice_id, c.*
    from public.invoices i
    left join lateral (
      select c.id, c.name, c.phone, c.email, c.address, c.gstin, c.state
      from public.customers c
      where c.user_id = business
        and (c.id = i.customer_id or (i.customer_id is null and lower(btrim(c.name)) = lower(btrim(i.customer_name))))
      order by (c.id = i.customer_id) desc, c.is_active desc, c.created_at
      limit 1) c on true
    where i.user_id = business
  ),
  pays as (
    select p.*, i.invoice_number, i.customer_name,
           row_number() over (partition by p.invoice_id order by p.created_at, p.id) as sequence
    from public.payments p
    join public.invoices i on i.id = p.invoice_id
    where i.user_id = business and i.deleted_at is null
  )
  select jsonb_build_object(
    'company', coalesce((select business_name from profile), ''),
    'gst', coalesce((select gst_registered from profile), false),
    'business_state', (select business_state from profile),
    'settings', (select settings from public.tally_settings where business_id = business),
    'invoices', coalesce((select jsonb_agg(jsonb_build_object(
        'id', i.id, 'invoice_number', i.invoice_number, 'invoice_date', i.invoice_date,
        'due_date', i.due_date, 'customer_name', i.customer_name,
        'customer_gstin', i.customer_gstin, 'place_of_supply', i.place_of_supply,
        'tax_type', i.tax_type, 'total_amount', i.total_amount,
        'is_tax_invoice', i.is_tax_invoice,
        'customer', (select case when co.id is null then null else jsonb_build_object(
            'id', co.id, 'name', co.name, 'phone', co.phone, 'email', co.email,
            'address', co.address, 'gstin', co.gstin, 'state', co.state) end
          from customer_of co where co.invoice_id = i.id),
        'items', coalesce((select jsonb_agg(jsonb_build_object(
            'product_id', it.product_id, 'item_name', coalesce(nullif(btrim(it.item_name), ''), it.product_name), 'quantity', it.quantity,
            'uqc_code', it.uqc_code, 'unit_price', it.unit_price,
            'price_includes_gst', it.price_includes_gst,
            'taxable_amount', it.taxable_amount, 'gst_rate', it.gst_rate,
            'tax_amount', it.tax_amount, 'cgst_amount', it.cgst_amount,
            'sgst_amount', it.sgst_amount, 'igst_amount', it.igst_amount,
            'product_type', pr.product_type, 'hsn_sac_code', pr.hsn_sac_code,
            'product_name', pr.name, 'product_uqc', pr.uqc_code,
            'product_gst_rate', pr.gst_rate) order by it.created_at, it.id)
          from public.invoice_items it
          left join public.products pr on pr.id = it.product_id
          where it.invoice_id = i.id), '[]'::jsonb)
      ) order by i.invoice_date, i.invoice_number) from invs i), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', p.id, 'invoice_id', p.invoice_id, 'invoice_number', p.invoice_number,
        'payment_date', p.payment_date, 'amount', p.amount,
        'payment_method', coalesce(p.payment_method, p.payment_mode), 'sequence', p.sequence,
        'customer_name', p.customer_name,
        'customer', (select case when co.id is null then null else jsonb_build_object(
            'id', co.id, 'name', co.name, 'phone', co.phone, 'email', co.email,
            'address', co.address, 'gstin', co.gstin, 'state', co.state) end
          from customer_of co where co.invoice_id = p.invoice_id)
      ) order by p.payment_date, p.invoice_number, p.sequence)
      from pays p where p.payment_date between p_from and p_to), '[]'::jsonb),
    'exported', coalesce((select jsonb_agg(jsonb_build_object('guid', e.guid,
        'first_exported_at', e.first_exported_at))
      from public.tally_exports e where e.business_id = business), '[]'::jsonb),
    'exported_then_deleted', coalesce((select jsonb_agg(jsonb_build_object(
        'number', i.invoice_number, 'invoice_date', i.invoice_date,
        'exported_at', e.first_exported_at) order by i.invoice_date)
      from public.tally_exports e
      join public.invoices i on e.guid = 'simplek-sales-' || i.id
      where e.business_id = business and i.user_id = business and i.deleted_at is not null), '[]'::jsonb),
    'report', (select jsonb_build_object('invoices', count(*), 'taxable', coalesce(sum(subtotal), 0),
        'cgst', coalesce(sum(cgst_amount), 0), 'sgst', coalesce(sum(sgst_amount), 0),
        'igst', coalesce(sum(igst_amount), 0), 'total', coalesce(sum(total_amount), 0)) from invs)
  ) into result;
  return result;
end;
$$;

commit;
