-- Part G (29 Nov 2026): a business switches to GST. Its old invoices stay
-- plain (flag, GSTR-1, Tally), new ones are tax invoices, the switch needs a
-- valid GSTIN and a registration date, and only the super admin turns GST
-- off. Made-up login, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  ids uuid[] := array[gen_random_uuid(), gen_random_uuid(), gen_random_uuid(), gen_random_uuid()];
  quote_before uuid := gen_random_uuid();
  quote_after uuid := gen_random_uuid();
  plain_header jsonb := jsonb_build_object(
    'customer_name', 'Switch fixture', 'invoice_date', '2094-04-02',
    'subtotal', 100, 'tax_amount', 0, 'total_amount', 100, 'tax_type', 'none',
    'money_rule', 'paise-v1');
  plain_items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Plain thing', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 0, 'tax_amount', 0, 'cgst_amount', 0, 'sgst_amount', 0,
    'igst_amount', 0, 'total_amount', 100));
  tax_header jsonb := jsonb_build_object(
    'customer_name', 'Switch fixture', 'invoice_date', '2094-04-03',
    'subtotal', 100, 'tax_amount', 18, 'total_amount', 118, 'tax_type', 'cgst_sgst',
    'cgst_amount', 9, 'sgst_amount', 9, 'place_of_supply', 'Karnataka',
    'money_rule', 'paise-v1');
  tax_items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Taxed thing', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 18, 'tax_amount', 18, 'cgst_amount', 9, 'sgst_amount', 9,
    'igst_amount', 0, 'total_amount', 118));
  code_chars constant text := '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  gstin_body text;
  good_gstin text;
  wrong_gstin text;
  saved public.invoices;
  summary jsonb;
  export jsonb;
  failed boolean;
  i integer;
begin
  -- A made-up GSTIN with a fresh PAN, and its right check character.
  gstin_body := '29'
    || chr(65 + floor(random() * 26)::int) || chr(65 + floor(random() * 26)::int)
    || chr(65 + floor(random() * 26)::int) || 'Q' || chr(65 + floor(random() * 26)::int)
    || lpad(floor(random() * 10000)::int::text, 4, '0') || 'Z' || '1Z';
  for i in 1..36 loop
    if public.gstin_is_valid(gstin_body || substr(code_chars, i, 1)) then
      good_gstin := gstin_body || substr(code_chars, i, 1);
    else
      wrong_gstin := gstin_body || substr(code_chars, i, 1);
    end if;
  end loop;
  if good_gstin is null then raise exception 'No check character found for %', gstin_body; end if;
  if public.gstin_is_valid('29ABCDE1234F1Z') or public.gstin_is_valid(wrong_gstin) then
    raise exception 'gstin_is_valid accepted a wrong GSTIN';
  end if;

  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'gst-switch-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name, gst_registered, business_state)
  values (owner_id, 'Switch Traders', 'Switch Owner', false, 'Karnataka');
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  -- Three plain invoices and a plain quotation before the switch.
  for i in 1..3 loop
    saved := public.save_invoice(ids[i], plain_header, plain_items, false, 'GS', null, false);
    if saved.is_tax_invoice then raise exception 'Invoice % made as a tax invoice', i; end if;
  end loop;
  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date)
  values (quote_before, owner_id, 'GSQ/1', 'Switch fixture', '2094-04-02');
  if (select is_gst_quotation from public.quotations where id = quote_before) then
    raise exception 'Quotation made as a GST one';
  end if;

  -- The switch is refused without a valid GSTIN or a past date.
  failed := false;
  begin
    perform public.switch_to_gst(wrong_gstin, 'Regular', '2094-04-01'::date - 30000, 'Karnataka');
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Switched with a wrong GSTIN'; end if;
  failed := false;
  begin
    perform public.switch_to_gst(good_gstin, 'Regular', current_date + 2, 'Karnataka');
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Switched with a future registration date'; end if;
  failed := false;
  begin
    perform public.switch_to_gst(good_gstin, 'Monthly', current_date, 'Karnataka');
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Switched with an unknown registration type'; end if;
  if (select gst_registered from public.business_profiles where user_id = owner_id) then
    raise exception 'A refused switch changed the profile';
  end if;

  -- The switch.
  perform public.switch_to_gst(lower(good_gstin), 'Regular', current_date - 3, '');
  if not exists (select 1 from public.business_profiles
                 where user_id = owner_id and gst_registered and gstin = good_gstin
                   and gst_registered_on = current_date - 3 and gst_switched_at is not null
                   and business_state = 'Karnataka' and pan = substr(good_gstin, 3, 10)) then
    raise exception 'Switch not saved';
  end if;
  if not exists (select 1 from public.audit_log
                 where business_id = owner_id and action = 'gst_switch'
                   and new_values ->> 'gstin' = good_gstin) then
    raise exception 'Switch not logged';
  end if;
  failed := false;
  begin
    perform public.switch_to_gst(good_gstin, 'Regular', current_date, 'Karnataka');
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Switched twice'; end if;

  -- Invoice 4 is a tax invoice; 1-3 stay plain, also when edited.
  saved := public.save_invoice(ids[4], tax_header, tax_items, false, 'GS', null, false);
  if not saved.is_tax_invoice then raise exception 'Invoice 4 is not a tax invoice'; end if;
  saved := public.save_invoice(ids[1], plain_header || '{"customer_name":"Edited"}', plain_items,
                               true, 'GS', null, false);
  if saved.is_tax_invoice or saved.customer_name <> 'Edited' then
    raise exception 'Editing an old invoice changed its flag';
  end if;
  update public.invoices set is_tax_invoice = true where id = ids[2];
  if (select is_tax_invoice from public.invoices where id = ids[2]) then
    raise exception 'An old invoice''s flag was changed';
  end if;
  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date, tax_amount)
  values (quote_after, owner_id, 'GSQ/2', 'Switch fixture', '2094-04-03', 18);
  if not (select is_gst_quotation from public.quotations where id = quote_after)
     or (select is_gst_quotation from public.quotations where id = quote_before) then
    raise exception 'Quotation flags wrong after the switch';
  end if;

  -- GSTR-1 lists only invoice 4; the sales still count all four.
  summary := public.report_summary('2094-04-01', '2094-04-30');
  if (summary ->> 'invoice_count')::int <> 4
     or (summary ->> 'b2b_count')::int + (summary ->> 'b2c_count')::int <> 1
     or (summary ->> 'plain_count')::int <> 3
     or (summary ->> 'taxable')::numeric <> 100
     or (summary ->> 'tax')::numeric <> 18 then
    raise exception 'GSTR-1 summary wrong: %', summary;
  end if;
  update public.invoices set customer_gstin = 'BAD' where user_id = owner_id;
  if (select count(*) from public.report_gstr1_issues('2094-04-01', '2094-04-30')) <> 1
     or exists (select 1 from public.report_gstr1_issues('2094-04-01', '2094-04-30') r
                where r.id <> ids[4]) then
    raise exception 'GSTR-1 checks include plain invoices';
  end if;

  -- Tally: old invoices say they are not tax invoices, the new one says it is.
  export := public.tally_export_data(owner_id, '2094-04-01', '2094-04-30');
  if (select count(*) from jsonb_array_elements(export -> 'invoices') e
      where (e ->> 'is_tax_invoice')::boolean) <> 1
     or (select count(*) from jsonb_array_elements(export -> 'invoices') e
         where not (e ->> 'is_tax_invoice')::boolean) <> 3 then
    raise exception 'Tally flags wrong: %', export -> 'invoices';
  end if;

  -- The owner can't turn GST off; only the super admin can.
  failed := false;
  begin
    update public.business_profiles set gst_registered = false where user_id = owner_id;
  exception when others then failed := sqlerrm like '%support.simplek@gmail.com%';
  end;
  if not failed then raise exception 'The owner turned GST off'; end if;
  failed := false;
  begin
    perform public.admin_set_gst_registered(owner_id, false, 'test');
  exception when others then failed := true;
  end;
  if not failed then raise exception 'A non-admin switched GST off'; end if;

  -- Switched back (as the admin function does): flags stay as they were.
  perform set_config('simplek.gst_switch_back', 'on', true);
  update public.business_profiles set gst_registered = false, gstin = '' where user_id = owner_id;
  perform set_config('simplek.gst_switch_back', '', true);
  if (select count(*) from public.invoices where user_id = owner_id and is_tax_invoice) <> 1 then
    raise exception 'Switching back changed invoice flags';
  end if;
end;
$$;
select 'gst switch regressions reached the end' as result;
rollback;
