-- C14 b (13 Dec 2026): draft invoices. A draft has no number and doesn't
-- count toward the plan; saving it as an invoice gives it the next number
-- and checks the limit; an issued invoice can't become a draft again.
-- Made-up login, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  draft_id uuid := gen_random_uuid();
  issued_id uuid := gen_random_uuid();
  header jsonb := jsonb_build_object(
    'customer_name', 'Draft fixture', 'invoice_date', '2093-04-01',
    'subtotal', 100, 'tax_amount', 18, 'total_amount', 118,
    'tax_type', 'igst', 'igst_amount', 18, 'place_of_supply', 'Kerala',
    'money_rule', 'paise-v1');
  items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Widget', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 18, 'tax_amount', 18, 'cgst_amount', 0, 'sgst_amount', 0,
    'igst_amount', 18, 'total_amount', 118));
  saved public.invoices;
  usage jsonb;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'draft-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Draft Traders', 'Draft Owner');
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  -- A new draft: no number, status draft, not counted, no number used up.
  saved := public.save_invoice(draft_id, header || '{"invoice_number":"DR/7"}', items,
                               false, 'DR', null, true);
  if saved.invoice_number is not null or saved.status <> 'draft' then
    raise exception 'Draft saved wrongly: % %', saved.invoice_number, saved.status;
  end if;
  usage := public.plan_usage(owner_id);
  if (usage ->> 'used')::int <> 0 then raise exception 'A draft counted: %', usage; end if;
  if public.preview_document_number('invoice', 'DR', '2093-04-01') <> 'DR/2093-94/01' then
    raise exception 'A draft used a number up';
  end if;
  if (select count(*) from public.invoice_items where invoice_id = draft_id) <> 1 then
    raise exception 'Draft items not saved';
  end if;

  -- Saved again as a draft: still no number.
  saved := public.save_invoice(draft_id, header || '{"customer_name":"Draft fixture 2"}',
                               items, true, 'DR', null, true);
  if saved.invoice_number is not null or saved.customer_name <> 'Draft fixture 2' then
    raise exception 'Draft re-save wrong';
  end if;

  -- Saved as an invoice: the next number, counted.
  saved := public.save_invoice(draft_id, header, items, true, 'DR', null, false);
  if saved.invoice_number <> 'DR/2093-94/01' or saved.status <> 'sent' then
    raise exception 'Draft not issued: % %', saved.invoice_number, saved.status;
  end if;
  usage := public.plan_usage(owner_id);
  if (usage ->> 'used')::int <> 1 then raise exception 'Issued draft not counted: %', usage; end if;

  -- An issued invoice can't go back to being a draft.
  begin
    perform public.save_invoice(draft_id, header, items, true, 'DR', null, true);
    raise exception 'An issued invoice became a draft';
  exception when sqlstate '22000' then null;
  end;

  -- The older app's call (no p_as_draft) still issues a numbered invoice.
  saved := public.save_invoice(issued_id, header, items, false, 'DR');
  if saved.invoice_number <> 'DR/2093-94/02' or saved.status <> 'sent' then
    raise exception 'Old-style save wrong: % %', saved.invoice_number, saved.status;
  end if;

  -- Only a draft may be without a number.
  begin
    update public.invoices set invoice_number = null where id = issued_id;
    raise exception 'An issued invoice lost its number';
  exception when check_violation then null;
  end;

  -- A draft becoming an invoice is refused at the limit while enforced.
  update public.platform_settings set value = 'true' where key = 'enforce_plan_limits';
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status)
  select owner_id, 'FILL/' || n, 'Customer', '2093-05-01', 'sent' from generate_series(1, 48) n;
  saved := public.save_invoice(gen_random_uuid(), header, items, false, 'DR', null, true);
  if saved.status <> 'draft' then raise exception 'A draft was refused at the limit'; end if;
  begin
    perform public.save_invoice(saved.id, header, items, true, 'DR', null, false);
    raise exception 'The 51st invoice was issued from a draft';
  exception when sqlstate 'P0001' then null;
  end;
end;
$$;

select 'draft invoice regressions reached the end' as result;
rollback;
