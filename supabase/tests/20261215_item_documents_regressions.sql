-- C11 (13 Dec 2026): "View invoices for this item". The invoices with the
-- item, one row each, with the quantity and money from the item; the
-- summary follows the filters; deleted and draft invoices are left out;
-- another business's item can't be read. Made-up logins, rolled back.
-- Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  chair uuid := gen_random_uuid();
  table_id uuid := gen_random_uuid();
  first_id uuid := gen_random_uuid();
  second_id uuid := gen_random_uuid();
  deleted_id uuid := gen_random_uuid();
  draft_id uuid := gen_random_uuid();
  header jsonb := jsonb_build_object(
    'customer_name', 'Kiran Stores', 'invoice_date', '2093-04-10',
    'subtotal', 1000, 'tax_amount', 0, 'total_amount', 1000,
    'tax_type', 'none', 'place_of_supply', 'Kerala', 'money_rule', 'paise-v1');
  result jsonb;
  saved public.invoices;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'item-docs-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'item-docs-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Item Traders', 'Item Owner'), (other_id, 'Other Traders', 'Other Owner');
  insert into public.products (id, user_id, name, product_type, uqc_code, gst_rate, selling_price, is_active)
  values (chair, owner_id, 'ID Chair', 'product', 'NOS', 0, 100, true),
         (table_id, owner_id, 'ID Table', 'product', 'NOS', 0, 500, true);
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  -- 1: two chair lines (3 + 2) and a table. 2: one chair (4), another
  -- customer, later. A deleted invoice and a draft with chairs don't count.
  saved := public.save_invoice(first_id, header, jsonb_build_array(
    jsonb_build_object('product_id', chair, 'item_name', 'ID Chair', 'quantity', 3,
      'uqc_code', 'NOS', 'unit_price', 100, 'taxable_amount', 300, 'gst_rate', 0,
      'tax_amount', 0, 'total_amount', 300),
    jsonb_build_object('product_id', chair, 'item_name', 'ID Chair', 'quantity', 2,
      'uqc_code', 'NOS', 'unit_price', 100, 'taxable_amount', 200, 'gst_rate', 0,
      'tax_amount', 0, 'total_amount', 200),
    jsonb_build_object('product_id', table_id, 'item_name', 'ID Table', 'quantity', 1,
      'uqc_code', 'NOS', 'unit_price', 500, 'taxable_amount', 500, 'gst_rate', 0,
      'tax_amount', 0, 'total_amount', 500)), false, 'ID', null, false);
  saved := public.save_invoice(second_id,
    header || '{"customer_name":"Anu Bakery","invoice_date":"2093-05-02","subtotal":400,"total_amount":400}',
    jsonb_build_array(jsonb_build_object('product_id', chair, 'item_name', 'ID Chair',
      'quantity', 4, 'uqc_code', 'NOS', 'unit_price', 100, 'taxable_amount', 400,
      'gst_rate', 0, 'tax_amount', 0, 'total_amount', 400)), false, 'ID', null, false);
  saved := public.save_invoice(deleted_id, header || '{"subtotal":900,"total_amount":900}', jsonb_build_array(
    jsonb_build_object('product_id', chair, 'item_name', 'ID Chair', 'quantity', 9,
      'uqc_code', 'NOS', 'unit_price', 100, 'taxable_amount', 900, 'gst_rate', 0,
      'tax_amount', 0, 'total_amount', 900)), false, 'ID', null, false);
  update public.invoices set deleted_at = now() where id = deleted_id;
  saved := public.save_invoice(draft_id, header || '{"subtotal":700,"total_amount":700}', jsonb_build_array(
    jsonb_build_object('product_id', chair, 'item_name', 'ID Chair', 'quantity', 7,
      'uqc_code', 'NOS', 'unit_price', 100, 'taxable_amount', 700, 'gst_rate', 0,
      'tax_amount', 0, 'total_amount', 700)), false, 'ID', null, true);

  set local role authenticated;
  result := public.item_documents(chair);
  if (result ->> 'total')::int <> 2 or (result ->> 'quantity')::numeric <> 9
     or (result ->> 'amount')::numeric <> 900 then
    raise exception 'Chair summary wrong: %', result - 'rows';
  end if;
  -- Newest first, one row per invoice with both lines added.
  if result -> 'rows' -> 0 ->> 'customer_name' <> 'Anu Bakery'
     or (result -> 'rows' -> 1 ->> 'quantity')::numeric <> 5
     or (result -> 'rows' -> 1 ->> 'line_amount')::numeric <> 500
     or (result -> 'rows' -> 1 ->> 'document_total')::numeric <> 1000 then
    raise exception 'Chair rows wrong: %', result -> 'rows';
  end if;
  if result -> 'units' <> '["NOS"]'::jsonb
     or result -> 'customers' <> '["Anu Bakery", "Kiran Stores"]'::jsonb then
    raise exception 'Units or customers wrong: %', result - 'rows';
  end if;

  -- Filters: dates, customer, search, status, paging.
  result := public.item_documents(chair, 'invoice', '2093-04-01', '2093-04-30');
  if (result ->> 'total')::int <> 1 or (result ->> 'quantity')::numeric <> 5 then
    raise exception 'Date filter wrong: %', result - 'rows';
  end if;
  result := public.item_documents(chair, p_customer => 'Anu Bakery');
  if (result ->> 'amount')::numeric <> 400 then raise exception 'Customer filter wrong'; end if;
  result := public.item_documents(chair, p_search => 'anu');
  if (result ->> 'total')::int <> 1 then raise exception 'Search wrong'; end if;
  result := public.item_documents(chair, p_status => 'unpaid');
  if (result ->> 'total')::int <> 2 then raise exception 'Unpaid filter wrong'; end if;
  result := public.item_documents(chair, p_status => 'paid');
  if (result ->> 'total')::int <> 0 then raise exception 'Paid filter wrong'; end if;
  result := public.item_documents(chair, p_limit => 1, p_offset => 1);
  if jsonb_array_length(result -> 'rows') <> 1 or (result ->> 'total')::int <> 2
     or result -> 'rows' -> 0 ->> 'customer_name' <> 'Kiran Stores' then
    raise exception 'Paging wrong: %', result;
  end if;
  result := public.item_documents(table_id);
  if (result ->> 'total')::int <> 1 or (result ->> 'amount')::numeric <> 500 then
    raise exception 'Table wrong: %', result - 'rows';
  end if;
  result := public.item_documents(chair, 'quotation');
  if (result ->> 'total')::int <> 0 then raise exception 'Quotations wrong'; end if;

  -- Another business can't read this item.
  reset role;
  perform set_config('request.jwt.claim.sub', other_id::text, true);
  set local role authenticated;
  begin
    result := public.item_documents(chair);
    raise exception 'Another business read the item';
  exception when no_data_found then
    null;
  end;
  reset role;
end $$;
select 'item documents reached the end' as result;
rollback;
