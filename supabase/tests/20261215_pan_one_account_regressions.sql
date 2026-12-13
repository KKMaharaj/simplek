-- C10 (13 Dec 2026): one PAN = one account. The PAN is upper-cased and
-- checked, a GST business's PAN comes from its GSTIN, a PAN used by another
-- account is refused (PAN_TAKEN), and deleting an account keeps its free
-- invoices counted for the next account with the same PAN. Made-up logins,
-- rolled back. Run as database owner.
begin;
do $$
declare
  first_id uuid := gen_random_uuid();
  second_id uuid := gen_random_uuid();
  third_id uuid := gen_random_uuid();
  pan_value text;
  usage jsonb;
  header jsonb := jsonb_build_object(
    'customer_name', 'PAN fixture', 'invoice_date', '2093-04-10',
    'subtotal', 100, 'tax_amount', 0, 'total_amount', 100,
    'tax_type', 'none', 'place_of_supply', 'Kerala', 'money_rule', 'paise-v1');
  items jsonb := jsonb_build_array(jsonb_build_object(
    'item_name', 'Widget', 'quantity', 1, 'unit_price', 100, 'taxable_amount', 100,
    'gst_rate', 0, 'tax_amount', 0, 'total_amount', 100));
  saved public.invoices;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  select id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'pan-' || id || '@example.com', now(), now()
  from unnest(array[first_id, second_id, third_id]) as id;

  -- Upper-cased and trimmed.
  insert into public.business_profiles (user_id, business_name, owner_name, pan)
  values (first_id, 'PAN One', 'Owner One', ' zzzpa1234q ');
  select pan into pan_value from public.business_profiles where user_id = first_id;
  if pan_value <> 'ZZZPA1234Q' then raise exception 'PAN not tidied: %', pan_value; end if;

  -- A wrong shape is refused.
  begin
    insert into public.business_profiles (user_id, business_name, owner_name, pan)
    values (second_id, 'PAN Two', 'Owner Two', 'ZZZPA123');
    raise exception 'A wrong PAN was accepted';
  exception when check_violation then null;
  end;

  -- The same PAN on another account is refused with the message.
  begin
    insert into public.business_profiles (user_id, business_name, owner_name, pan)
    values (second_id, 'PAN Two', 'Owner Two', 'ZZZPA1234Q');
    raise exception 'A second account took the PAN';
  exception when unique_violation then
    if sqlerrm not like 'This PAN is already used in a Simplek account.%' then
      raise exception 'Wrong message: %', sqlerrm;
    end if;
  end;

  -- A GST business: the PAN comes from the GSTIN, whatever was typed.
  insert into public.business_profiles (user_id, business_name, owner_name, pan,
                                        gst_registered, gstin)
  values (second_id, 'PAN Two', 'Owner Two', 'QQQQQ0000Q', true, '32ZZZPB5678R1Z3');
  select pan into pan_value from public.business_profiles where user_id = second_id;
  if pan_value <> 'ZZZPB5678R' then raise exception 'PAN not from GSTIN: %', pan_value; end if;

  -- pan_available, as each owner.
  perform set_config('request.jwt.claim.sub', first_id::text, true);
  set local role authenticated;
  if public.pan_available('zzzpb5678r') then raise exception 'Taken PAN shown as free'; end if;
  if not public.pan_available('ZZZPA1234Q') then raise exception 'Own PAN shown as taken'; end if;
  if not public.pan_available('ZZZPC0000C') then raise exception 'Free PAN shown as taken'; end if;
  reset role;

  -- Free invoices carry over: the first account issues 2 invoices and a
  -- draft, is deleted, and a new account with the same PAN starts at 2.
  saved := public.save_invoice(gen_random_uuid(), header, items, false, 'PN', null, false);
  saved := public.save_invoice(gen_random_uuid(), header, items, false, 'PN', null, false);
  saved := public.save_invoice(gen_random_uuid(), header, items, false, 'PN', null, true);
  usage := public.plan_usage(first_id);
  if (usage ->> 'used')::int <> 2 then raise exception 'Before: %', usage; end if;
  perform public.purge_account(first_id);
  if exists (select 1 from public.pan_invoice_usage where pan_hash = 'ZZZPA1234Q') then
    raise exception 'The PAN itself was kept';
  end if;
  insert into public.business_profiles (user_id, business_name, owner_name, pan)
  values (third_id, 'PAN Three', 'Owner Three', 'ZZZPA1234Q');
  usage := public.plan_usage(third_id);
  if (usage ->> 'used')::int <> 2 or (usage ->> 'carried')::int <> 2 then
    raise exception 'Not carried over: %', usage;
  end if;

  -- Masked for the admin.
  if public.mask_pan('ZZZPA1234Q') <> 'ZZZPA****Q' then raise exception 'Mask wrong'; end if;
end $$;
select 'pan one account reached the end' as result;
rollback;
