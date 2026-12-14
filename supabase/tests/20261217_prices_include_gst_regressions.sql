-- Owner's request of 14 Dec 2026: a rate can include GST. ₹3,000 at 18%
-- including GST is taxable ₹2,542.37 + GST ₹457.63 = ₹3,000.00; lines
-- without the flag keep the old rule; a wrong amount is refused; the flag is
-- stored and copied when a quotation is converted. Made-up login, rolled
-- back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  invoice_a uuid := gen_random_uuid();
  invoice_b uuid := gen_random_uuid();
  quote_id uuid := gen_random_uuid();
  saved public.invoices;
  refused boolean;
  header jsonb := jsonb_build_object(
    'customer_name', 'Inclusive fixture', 'invoice_date', '2098-04-02',
    'subtotal', 3494.74, 'tax_amount', 505.25, 'total_amount', 4000,
    'tax_type', 'cgst_sgst', 'cgst_amount', 252.63, 'sgst_amount', 252.62,
    'igst_amount', 0, 'place_of_supply', 'Karnataka', 'money_rule', 'paise-v1');
  items jsonb := jsonb_build_array(
    -- ₹3,000 including 18%.
    jsonb_build_object('item_name', 'Catering', 'quantity', 1, 'unit_price', 3000,
      'gst_rate', 18, 'price_includes_gst', true, 'taxable_amount', 2542.37,
      'tax_amount', 457.63, 'cgst_amount', 228.82, 'sgst_amount', 228.81,
      'igst_amount', 0, 'total_amount', 3000),
    -- 3 x ₹333.33 including 5%: 999.99 = 952.37 + 47.62.
    jsonb_build_object('item_name', 'Coffee', 'quantity', 3, 'unit_price', 333.33,
      'gst_rate', 5, 'price_includes_gst', true, 'taxable_amount', 952.37,
      'tax_amount', 47.62, 'cgst_amount', 23.81, 'sgst_amount', 23.81,
      'igst_amount', 0, 'total_amount', 999.99));
  plain_header jsonb := jsonb_build_object(
    'customer_name', 'Exclusive fixture', 'invoice_date', '2098-04-02',
    'subtotal', 3000, 'tax_amount', 540, 'total_amount', 3540,
    'tax_type', 'cgst_sgst', 'cgst_amount', 270, 'sgst_amount', 270,
    'igst_amount', 0, 'place_of_supply', 'Karnataka', 'money_rule', 'paise-v1');
  plain_items jsonb := jsonb_build_array(
    jsonb_build_object('item_name', 'Catering', 'quantity', 1, 'unit_price', 3000,
      'gst_rate', 18, 'taxable_amount', 3000, 'tax_amount', 540,
      'cgst_amount', 270, 'sgst_amount', 270, 'igst_amount', 0, 'total_amount', 3540));
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'incl-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name, gst_registered)
  values (owner_id, 'Inclusive Traders', 'Owner', true);
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  -- 1. Inclusive lines: accepted, stored with the flag and the typed rate.
  saved := public.save_invoice(invoice_a, header, items, false, 'INC');
  if saved.subtotal <> 3494.74 or saved.tax_amount <> 505.25 or saved.total_amount <> 4000 then
    raise exception 'Inclusive totals wrong: % % %', saved.subtotal, saved.tax_amount, saved.total_amount;
  end if;
  if (select count(*) from public.invoice_items where invoice_id = invoice_a
      and price_includes_gst and unit_price in (3000, 333.33)) <> 2 then
    raise exception 'The inclusive flag or the typed rate was not stored';
  end if;

  -- 2. Without the flag, the old rule (GST on top).
  saved := public.save_invoice(invoice_b, plain_header, plain_items, false, 'INC');
  if saved.total_amount <> 3540
     or exists (select 1 from public.invoice_items where invoice_id = invoice_b and price_includes_gst) then
    raise exception 'An exclusive line changed: %', saved.total_amount;
  end if;

  -- 3. Inclusive amounts worked out the old way are refused.
  refused := false;
  begin
    perform public.save_invoice(gen_random_uuid(), plain_header,
      jsonb_set(plain_items, '{0,price_includes_gst}', 'true'), false, 'INC');
  exception when others then
    refused := sqlerrm like '%do not match%';
  end;
  if not refused then raise exception 'A wrong inclusive line was accepted'; end if;

  -- 4. Converting a quotation keeps the flag.
  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date,
    total_amount, tax_amount, is_gst_quotation)
  values (quote_id, owner_id, 'QTN/2098-99/01', 'Asha', '2098-04-02', 3000, 457.63, true);
  insert into public.quotation_items (quotation_id, item_name, quantity, unit_price, taxable_amount,
    gst_rate, tax_amount, cgst_amount, sgst_amount, total_amount, price_includes_gst)
  values (quote_id, 'Catering', 1, 3000, 2542.37, 18, 457.63, 228.82, 228.81, 3000, true);
  saved := public.convert_quotation_to_invoice(quote_id, '2098-04-03', 'INC');
  if not exists (select 1 from public.invoice_items where invoice_id = saved.id and price_includes_gst) then
    raise exception 'The converted invoice lost the inclusive flag';
  end if;

  -- 5. The Tally export sends the flag, so Tally gets the rate before GST.
  if not exists (
    select 1
    from jsonb_array_elements(public.tally_export_data(owner_id, '2098-04-01', '2098-04-30') -> 'invoices') inv,
         jsonb_array_elements(inv -> 'items') it
    where (it ->> 'price_includes_gst')::boolean
  ) then
    raise exception 'The Tally export lost the inclusive flag';
  end if;

  raise notice 'prices_include_gst: all checks passed';
end;
$$;
rollback;
