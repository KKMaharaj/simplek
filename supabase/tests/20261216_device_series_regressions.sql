-- Part O2 (29 Nov 2026): each phone has its own invoice series. Two phones
-- on one account get P1 and P2; phone numbers never move the main series;
-- an unknown series and a duplicate are refused; a phone invoice is never
-- refused for the plan limit; an edit over a newer server copy is refused
-- with EDIT_CONFLICT; documents issued lists each series.
-- Made-up logins, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  header jsonb := jsonb_build_object(
    'customer_name', 'Series fixture', 'invoice_date', '2095-04-02',
    'subtotal', 100, 'tax_amount', 0, 'total_amount', 100, 'tax_type', 'none',
    'money_rule', 'paise-v1');
  items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Thing', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 0, 'tax_amount', 0, 'cgst_amount', 0, 'sgst_amount', 0,
    'igst_amount', 0, 'total_amount', 100));
  result jsonb;
  web_a uuid := gen_random_uuid();
  web_b uuid := gen_random_uuid();
  phone_a uuid := gen_random_uuid();
  phone_b uuid := gen_random_uuid();
  number text;
  failed boolean;
  seen timestamptz;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'series-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'series-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Series Traders', 'Series Owner'), (other_id, 'Other Traders', 'Other Owner');

  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  -- Two phones get P1 and P2; the same install keeps its code.
  if public.register_device('install-one', 'Redmi Note 12') ->> 'code' <> 'P1'
     or public.register_device('install-two', 'Galaxy A14') ->> 'code' <> 'P2'
     or public.register_device('install-one', '') ->> 'code' <> 'P1'
     or (public.register_device('install-one', '') ->> 'new')::boolean then
    raise exception 'Device codes wrong';
  end if;
  -- Another business has its own P1.
  perform set_config('request.jwt.claim.sub', other_id::text, true);
  if public.register_device('install-one', 'Other phone') ->> 'code' <> 'P1' then
    raise exception 'Codes not per business';
  end if;
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  -- Web: main series 01, 02.
  perform public.save_invoice(web_a, header, items, false, 'INV', null, false);
  perform public.save_invoice(web_b, header, items, false, 'INV', null, false);
  -- Phone: P1-01, P1-02 (numbered on the phone).
  perform public.save_invoice(phone_a, header || jsonb_build_object('invoice_number', 'INV/2095-96/P1-01'),
    items, false, 'INV', null, false);
  perform public.save_invoice(phone_b, header || jsonb_build_object('invoice_number', 'INV/2095-96/P1-02'),
    items, false, 'INV', null, false);
  -- The main series carries on at 03, ignoring P1-02.
  if public.preview_document_number('invoice', 'INV', '2095-04-03') <> 'INV/2095-96/03' then
    raise exception 'Main series moved by a phone number: %',
      public.preview_document_number('invoice', 'INV', '2095-04-03');
  end if;
  number := (public.save_invoice(gen_random_uuid(), header, items, false, 'INV', null, false)).invoice_number;
  if number <> 'INV/2095-96/03' then raise exception 'Main series wrong: %', number; end if;

  -- An unknown series (P9) is refused.
  failed := false;
  begin
    perform public.save_invoice(gen_random_uuid(),
      header || jsonb_build_object('invoice_number', 'INV/2095-96/P9-01'), items, false, 'INV', null, false);
  exception when others then
    failed := sqlerrm like '%phone series%';
  end;
  if not failed then raise exception 'Unknown series accepted'; end if;
  -- A duplicate phone number is refused, never renumbered.
  failed := false;
  begin
    perform public.save_invoice(gen_random_uuid(),
      header || jsonb_build_object('invoice_number', 'INV/2095-96/P1-02'), items, false, 'INV', null, false);
  exception when unique_violation then failed := true;
  when others then failed := sqlerrm ilike '%already%';
  end;
  if not failed then raise exception 'Duplicate phone number accepted'; end if;

  -- Each series with its device and last number.
  result := public.device_series(null);
  if jsonb_array_length(result) <> 2
     or result -> 0 ->> 'last_invoice' <> 'INV/2095-96/P1-02'
     or (result -> 0 ->> 'invoices')::int <> 2
     or result -> 0 ->> 'device_name' <> 'Redmi Note 12'
     or result -> 1 ->> 'last_invoice' is not null then
    raise exception 'device_series wrong: %', result;
  end if;
  -- Not another business's.
  failed := false;
  begin
    perform public.device_series(other_id);
  exception when others then failed := true;
  end;
  if not failed then raise exception 'device_series of another business'; end if;

  -- Edited on two devices: an edit from an older copy is refused.
  select updated_at into seen from public.invoices where id = phone_a;
  set local session_replication_role = replica;
  update public.invoices set updated_at = seen + interval '1 minute' where id = phone_a;
  set local session_replication_role = origin;
  failed := false;
  begin
    perform public.save_invoice(phone_a, header || jsonb_build_object(
      'invoice_number', 'INV/2095-96/P1-01', 'base_updated_at', seen), items, true, 'INV', null, false);
  exception when others then
    failed := sqlerrm like '%another device%';
  end;
  if not failed then raise exception 'Edit conflict not found'; end if;
  -- "Use mine" sends force.
  perform public.save_invoice(phone_a, header || jsonb_build_object(
    'invoice_number', 'INV/2095-96/P1-01', 'base_updated_at', seen, 'force', true),
    items, true, 'INV', null, false);

  -- Documents issued: one line per series, from first to last.
  -- (Made tax invoices directly: the Part G trigger keeps each invoice's own kind.)
  set local session_replication_role = replica;
  update public.invoices set is_tax_invoice = true where user_id = owner_id;
  set local session_replication_role = origin;
  if (select count(*) from public.report_documents_issued('2095-04-01', '2096-03-31')) <> 2 then
    raise exception 'Documents issued not per series';
  end if;
  if not exists (select 1 from public.report_documents_issued('2095-04-01', '2096-03-31')
                 where series = 'INV/2095-96/P1-' and first_number = 'INV/2095-96/P1-01'
                   and last_number = 'INV/2095-96/P1-02' and total = 2) then
    raise exception 'Phone series line wrong';
  end if;
  if not exists (select 1 from public.report_documents_issued('2095-04-01', '2096-03-31')
                 where series = 'INV/2095-96/' and first_number = 'INV/2095-96/01'
                   and last_number = 'INV/2095-96/03' and total = 3) then
    raise exception 'Main series line wrong';
  end if;
end;
$$;

-- A phone invoice is never refused for the plan limit (it was already shared).
do $$
declare
  owner_id uuid := gen_random_uuid();
  header jsonb := jsonb_build_object(
    'customer_name', 'Limit fixture', 'invoice_date', '2095-04-02',
    'subtotal', 100, 'tax_amount', 0, 'total_amount', 100, 'tax_type', 'none',
    'money_rule', 'paise-v1');
  items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Thing', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 0, 'tax_amount', 0, 'cgst_amount', 0, 'sgst_amount', 0,
    'igst_amount', 0, 'total_amount', 100));
  failed boolean := false;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'limit-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Limit Traders', 'Limit Owner');
  update public.platform_settings set value = 'true' where key = 'enforce_plan_limits';
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status)
  select owner_id, 'FILL/' || n, 'Customer', '2095-05-01', 'sent' from generate_series(1, 50) n;
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  perform public.register_device('install-limit', 'Phone');
  begin
    perform public.save_invoice(gen_random_uuid(), header, items, false, 'INV', null, false);
  exception when others then failed := true;
  end;
  if not failed then raise exception 'Plan limit not checked on the web'; end if;
  perform public.save_invoice(gen_random_uuid(),
    header || jsonb_build_object('invoice_number', 'INV/2095-96/P1-01'), items, false, 'INV', null, false);
end;
$$;
select 'device series regressions reached the end' as result;
rollback;
