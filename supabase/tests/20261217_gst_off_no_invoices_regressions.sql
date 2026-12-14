-- Owner's answer of 14 Dec 2026: a GST business with no invoice yet turns
-- GST off itself; once an invoice exists (even a draft or a deleted one), it
-- can't, and support does it. Made-up login, rolled back. Run as database
-- owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  row public.business_profiles;
  refused boolean;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'gstoff-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'gstoff-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name, gst_registered, gstin)
  values (owner_id, 'Off Traders', 'Off Owner', true, ''),
         (other_id, 'Busy Traders', 'Busy Owner', true, '');

  -- 1. No invoice yet: allowed, and it works.
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  if not public.gst_off_allowed() then
    raise exception 'A GST business without invoices should be allowed to turn GST off';
  end if;
  perform public.turn_gst_off();
  select * into row from public.business_profiles where user_id = owner_id;
  if row.gst_registered or row.gstin <> '' then
    raise exception 'GST was not turned off: % %', row.gst_registered, row.gstin;
  end if;
  if not exists (select 1 from public.audit_log where business_id = owner_id
                 and action = 'gst_switch' and actor_id = owner_id) then
    raise exception 'Turning GST off was not logged';
  end if;
  if public.gst_off_allowed() then
    raise exception 'A plain business has nothing to turn off';
  end if;

  -- 2. With an invoice (a deleted draft still counts): refused.
  perform set_config('request.jwt.claim.sub', other_id::text, true);
  insert into public.invoices (user_id, invoice_number, customer_name, invoice_date, status, deleted_at)
  values (other_id, 'INV/OFF/01', 'Asha', '2096-04-02', 'draft', now());
  if public.gst_off_allowed() then
    raise exception 'A business with an invoice should not turn GST off itself';
  end if;
  refused := false;
  begin
    perform public.turn_gst_off();
  exception when others then
    refused := sqlerrm like '%only be turned off by support%';
  end;
  if not refused then
    raise exception 'turn_gst_off should refuse a business with invoices';
  end if;
  select * into row from public.business_profiles where user_id = other_id;
  if not row.gst_registered then
    raise exception 'GST was turned off for a business with invoices';
  end if;

  -- 3. A profile save still can't turn GST off.
  refused := false;
  begin
    update public.business_profiles set gst_registered = false where user_id = other_id;
  exception when others then
    refused := true;
  end;
  if not refused then
    raise exception 'A profile save turned GST off';
  end if;

  raise notice 'gst_off_no_invoices: all checks passed';
end;
$$;
rollback;
