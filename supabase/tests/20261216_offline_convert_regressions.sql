-- Part O4: a quotation converted on a phone becomes an invoice in the
-- phone's series, with the id the phone gave it; sending it twice makes one
-- invoice; it is never refused for the plan limit; without the new
-- arguments the main series is used as before.
-- Made-up login, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  quote_a uuid := gen_random_uuid();
  quote_b uuid := gen_random_uuid();
  phone_invoice uuid := gen_random_uuid();
  saved public.invoices;
  again public.invoices;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'convert-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Convert Traders', 'Convert Owner');
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  perform public.register_device('install-convert', 'Phone');

  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date, total_amount)
  values (quote_a, owner_id, 'QTN/2095-96/P1-01', 'Asha', '2095-04-02', 100),
         (quote_b, owner_id, 'QTN/2095-96/01', 'Ravi', '2095-04-02', 50);
  insert into public.quotation_items (quotation_id, item_name, quantity, unit_price, taxable_amount,
    gst_rate, tax_amount, total_amount)
  values (quote_a, 'Tea', 1, 100, 100, 0, 0, 100),
         (quote_b, 'Coffee', 1, 50, 50, 0, 0, 50);

  -- At the plan limit, a phone's conversion still goes through.
  update public.platform_settings set value = 'true' where key = 'enforce_plan_limits';
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status)
  select owner_id, 'FILL/' || n, 'Customer', '2095-05-01', 'sent' from generate_series(1, 50) n;

  saved := public.convert_quotation_to_invoice(quote_a, '2095-04-03', 'INV',
    'INV/2095-96/P1-01', phone_invoice);
  if saved.id <> phone_invoice or saved.invoice_number <> 'INV/2095-96/P1-01' then
    raise exception 'Phone conversion wrong: % %', saved.id, saved.invoice_number;
  end if;
  -- Sent twice (an upload whose answer was lost): the same invoice.
  again := public.convert_quotation_to_invoice(quote_a, '2095-04-03', 'INV',
    'INV/2095-96/P1-01', phone_invoice);
  if again.id <> phone_invoice
     or (select count(*) from public.invoices where user_id = owner_id
         and invoice_number = 'INV/2095-96/P1-01') <> 1 then
    raise exception 'Conversion made twice';
  end if;
  if (select converted_invoice_id from public.quotations where id = quote_a) <> phone_invoice
     or (select count(*) from public.invoice_items it where it.invoice_id = saved.id) <> 1 then
    raise exception 'Quotation not linked or items missing';
  end if;

  -- The web's conversion is still refused at the limit, with the main series.
  begin
    perform public.convert_quotation_to_invoice(quote_b, '2095-04-03', 'INV');
    raise exception 'The web conversion passed the limit';
  exception when sqlstate 'P0001' then
    if sqlerrm not like '%free invoices%' and sqlerrm not like '%invoices in your plan%' then
      raise;
    end if;
  end;
  update public.platform_settings set value = 'false' where key = 'enforce_plan_limits';
  saved := public.convert_quotation_to_invoice(quote_b, '2095-04-03', 'INV');
  -- (The 50 filler invoices above count in the main series.)
  if saved.invoice_number <> 'INV/2095-96/51' then
    raise exception 'Main series conversion wrong: %', saved.invoice_number;
  end if;

  -- Edited on two devices: both copies go to the audit log.
  perform public.log_edit_conflict(phone_invoice, 'keep_theirs',
    jsonb_build_object('p_header', jsonb_build_object('customer_name', 'Mine')));
  if not exists (select 1 from public.audit_log a
                 where a.entity_id = phone_invoice and a.action = 'edit_conflict'
                   and a.old_values ->> 'choice' = 'keep_theirs'
                   and a.old_values #>> '{mine,p_header,customer_name}' = 'Mine'
                   and a.old_values #>> '{theirs,invoice,customer_name}' = 'Asha') then
    raise exception 'Edit conflict not logged';
  end if;
  begin
    perform public.log_edit_conflict(phone_invoice, 'whatever', '{}'::jsonb);
    raise exception 'A wrong choice was logged';
  exception when sqlstate '22000' then null;
  end;
end;
$$;
select 'offline convert regressions reached the end' as result;
rollback;
