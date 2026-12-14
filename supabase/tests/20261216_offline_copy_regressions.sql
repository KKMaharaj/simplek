-- Part O1 (29 Nov 2026): the phone's copy. offline_changes gives the
-- caller's own rows (never another business's), all of them first, then only
-- what changed, with invoice and quotation items, and deleted invoices.
-- Made-up logins, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  customer_id uuid := gen_random_uuid();
  invoice_a uuid := gen_random_uuid();
  invoice_b uuid := gen_random_uuid();
  quote_id uuid := gen_random_uuid();
  header jsonb := jsonb_build_object(
    'customer_name', 'Copy fixture', 'invoice_date', '2095-04-02',
    'subtotal', 100, 'tax_amount', 0, 'total_amount', 100, 'tax_type', 'none',
    'money_rule', 'paise-v1');
  items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Thing', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 0, 'tax_amount', 0, 'cgst_amount', 0, 'sgst_amount', 0,
    'igst_amount', 0, 'total_amount', 100));
  result jsonb;
  since timestamptz;
  failed boolean := false;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'copy-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'copy-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Copy Traders', 'Copy Owner'), (other_id, 'Other Traders', 'Other Owner');
  insert into public.customers (id, user_id, name) values (customer_id, owner_id, 'Copy fixture');
  insert into public.customers (user_id, name) values (other_id, 'Not mine');

  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  perform public.save_invoice(invoice_a, header, items, false, 'CP', null, false);
  perform public.save_invoice(invoice_b, header, items, false, 'CP', null, false);
  perform public.record_invoice_payment(invoice_a, 40, 'cash', '2095-04-03');
  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date)
  values (quote_id, owner_id, 'CPQ/1', 'Copy fixture', '2095-04-02');
  insert into public.quotation_items (quotation_id, item_name, quantity, unit_price, taxable_amount,
    gst_rate, tax_amount, total_amount)
  values (quote_id, 'Thing', 1, 100, 100, 0, 0, 100);

  -- The full copy: own rows only, with items.
  result := public.offline_changes('customers', null);
  if jsonb_array_length(result -> 'rows') <> 1
     or result -> 'rows' -> 0 ->> 'name' <> 'Copy fixture'
     or result ->> 'server_time' is null then
    raise exception 'Customers copy wrong: %', result;
  end if;
  result := public.offline_changes('invoices', null);
  if jsonb_array_length(result -> 'rows') <> 2
     or jsonb_array_length(result -> 'rows' -> 0 -> 'items') <> 1 then
    raise exception 'Invoices copy wrong: %', result;
  end if;
  result := public.offline_changes('quotations', null);
  if jsonb_array_length(result -> 'rows' -> 0 -> 'items') <> 1 then
    raise exception 'Quotation items missing: %', result;
  end if;
  result := public.offline_changes('payments', null);
  if jsonb_array_length(result -> 'rows') <> 1 then
    raise exception 'Payments copy wrong: %', result;
  end if;
  result := public.offline_changes('products', null);
  if jsonb_array_length(result -> 'rows') <> 0 then raise exception 'Products copy wrong'; end if;

  -- Make everything old, then change one customer and delete one invoice.
  set local session_replication_role = replica;
  update public.customers set updated_at = now() - interval '1 day' where user_id = owner_id;
  update public.invoices set updated_at = now() - interval '1 day' where user_id = owner_id;
  update public.payments set updated_at = now() - interval '1 day' where invoice_id in (invoice_a, invoice_b);
  update public.quotations set updated_at = now() - interval '1 day' where id = quote_id;
  set local session_replication_role = origin;
  since := now() - interval '1 hour';
  if jsonb_array_length(public.offline_changes('customers', since) -> 'rows') <> 0
     or jsonb_array_length(public.offline_changes('quotations', since) -> 'rows') <> 0
     or jsonb_array_length(public.offline_changes('payments', since) -> 'rows') <> 0 then
    raise exception 'Unchanged rows downloaded again';
  end if;
  update public.customers set phone = '9876500001' where id = customer_id;
  if (select updated_at from public.customers where id = customer_id) < since then
    raise exception 'updated_at not touched';
  end if;
  result := public.offline_changes('customers', since);
  if jsonb_array_length(result -> 'rows') <> 1 then raise exception 'Changed customer missing'; end if;
  perform public.delete_invoice(invoice_b);
  result := public.offline_changes('invoices', since);
  if jsonb_array_length(result -> 'rows') <> 1
     or result -> 'rows' -> 0 ->> 'id' <> invoice_b::text
     or result -> 'rows' -> 0 ->> 'deleted_at' is null then
    raise exception 'Deleted invoice not reported: %', result;
  end if;
  -- A new payment shows up as changed.
  perform public.record_invoice_payment(invoice_a, 10, 'upi', '2095-04-04');
  if jsonb_array_length(public.offline_changes('payments', since) -> 'rows') < 1 then
    raise exception 'New payment missing';
  end if;

  begin
    perform public.offline_changes('business_profiles', null);
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Unknown table accepted'; end if;

  -- Without a login, nothing.
  perform set_config('request.jwt.claim.sub', '', true);
  failed := false;
  begin
    perform public.offline_changes('customers', null);
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Copy without a login'; end if;
end;
$$;
select 'offline copy regressions reached the end' as result;
rollback;
