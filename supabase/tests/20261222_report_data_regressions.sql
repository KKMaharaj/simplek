-- Round 2, R14: report_data returns only the viewing business's rows, with
-- items inside invoices, deleted invoices marked, and payments on its own
-- invoices only. Made-up logins, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  a uuid := gen_random_uuid();
  x uuid := gen_random_uuid();
  result jsonb;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'rd-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'rd-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Report Traders', 'Owner'), (other_id, 'Other', 'Other');
  insert into public.customers (user_id, name, phone) values (owner_id, 'Ravi', '9876543210'),
    (other_id, 'Secret', '');
  insert into public.invoices (id, user_id, invoice_number, invoice_date, status, customer_name,
    total_amount, paid_amount, balance_amount, deleted_at)
  values (a, owner_id, 'INV/1', '2095-04-02', 'paid', 'Ravi', 118, 118, 0, null),
         (gen_random_uuid(), owner_id, 'INV/2', '2095-04-03', 'sent', 'Ravi', 50, 0, 50, now()),
         (x, other_id, 'X/1', '2095-04-02', 'sent', 'Secret', 5, 0, 5, null);
  insert into public.invoice_items (invoice_id, item_name, product_name, quantity, rate, unit_price,
    taxable_amount, gst_percent, gst_rate, tax_amount, amount, total_amount)
  values (a, 'Tea', 'Tea', 2, 50, 50, 100, 18, 18, 18, 118, 118),
         (x, 'Hidden', 'Hidden', 1, 5, 5, 5, 0, 0, 0, 5, 5);
  insert into public.payments (invoice_id, amount, payment_date, payment_method)
  values (a, 118, '2095-04-03', 'upi'), (x, 5, '2095-04-03', 'cash');

  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  result := public.report_data();
  if jsonb_array_length(result -> 'invoices') <> 2
     or jsonb_array_length(result -> 'payments') <> 1
     or jsonb_array_length(result -> 'customers') <> 1
     or result::text like '%Secret%' or result::text like '%Hidden%' then
    raise exception 'report_data shows the wrong rows: %', result;
  end if;
  if (result -> 'invoices' -> 0 -> 'items' -> 0 ->> 'item_name') <> 'Tea'
     or (result -> 'invoices' -> 1 ->> 'deleted_at') is null
     or (result -> 'invoices' -> 0) ? 'user_id' then
    raise exception 'report_data invoice shape differs: %', result -> 'invoices';
  end if;

  perform set_config('request.jwt.claim.sub', '', true);
  result := public.report_data();
  if jsonb_array_length(result -> 'invoices') <> 0 then
    raise exception 'report_data answered without a login';
  end if;
end $$;
rollback;
