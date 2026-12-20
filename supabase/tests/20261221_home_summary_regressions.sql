-- Round 2, R10: home_summary. The same invoices as the local totals test,
-- plus due dates, payments, quotations and a customer's mobile. The same
-- numbers are checked on the phone in test/round2_home_test.dart.
-- "Today" is 2095-04-25; the period is 1–25 Apr 2095, compared with
-- 1–25 Mar 2095. Made-up login, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c uuid := gen_random_uuid();
  d uuid := gen_random_uuid();
  f uuid := gen_random_uuid();
  result jsonb;
  rows_text text;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'home-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Home Traders', 'Home Owner');
  insert into public.customers (user_id, name, phone)
  values (owner_id, 'Ravi', '9876543210'), (owner_id, 'Asha Traders', '');

  insert into public.invoices (id, user_id, invoice_number, invoice_date, due_date, status,
    customer_name, customer_gstin, total_amount, paid_amount, balance_amount, subtotal,
    tax_amount, cgst_amount, sgst_amount, igst_amount, deleted_at)
  values
    (a, owner_id, 'INV/A', '2095-04-02', '2095-04-09', 'paid', 'Asha Traders', '29ABCDE1234F1Z5',
     118, 118, 0, 100, 18, 9, 9, 0, null),
    (b, owner_id, 'INV/B', '2095-04-05', '2095-04-12', 'partial', 'Ravi', '',
     236.50, 100.25, 136.25, 200.42, 36.08, 0, 0, 36.08, null),
    (c, owner_id, 'INV/C', '2095-04-20', '2095-04-27', 'sent', 'Asha Traders', '',
     50.10, 0, 50.10, 50.10, 0, 0, 0, 0, null),
    (d, owner_id, 'INV/D', '2095-03-10', '2095-03-17', 'sent', 'Ravi', '',
     300, 0, 300, 300, 0, 0, 0, 0, null),
    (gen_random_uuid(), owner_id, 'INV/E', '2095-04-22', '2095-04-23', 'cancelled', 'Ravi', '',
     777, 0, 777, 777, 0, 0, 0, 0, null),
    (f, owner_id, 'INV/F', '2095-04-23', '2095-04-24', 'sent', 'Ravi', '',
     555, 0, 555, 555, 0, 0, 0, 0, now());
  insert into public.invoices (user_id, invoice_number, invoice_date, status, customer_name,
    total_amount, paid_amount, balance_amount)
  values (owner_id, null, '2095-04-21', 'draft', 'Ravi', 999, 0, 999);
  insert into public.invoice_items (invoice_id, item_name, product_name, quantity, rate, unit_price,
    taxable_amount, gst_percent, gst_rate, tax_amount, amount, total_amount)
  values (a, 'Tea', 'Tea', 2, 50, 50, 100, 18, 18, 18, 118, 118),
         (b, 'Coffee', 'Coffee', 1, 200.42, 200.42, 200.42, 18, 18, 36.08, 236.50, 236.50),
         (c, 'Tea', 'Tea', 1, 50.10, 50.10, 50.10, 0, 0, 0, 50.10, 50.10);
  insert into public.payments (invoice_id, amount, payment_date, payment_method)
  values (a, 118, '2095-04-03', 'upi'),
         (b, 100.25, '2095-04-06', 'cash'),
         -- On a deleted invoice: not counted.
         (f, 10, '2095-04-24', 'cash');
  insert into public.quotations (user_id, quotation_number, customer_name, quotation_date,
    valid_until, status, total_amount, is_gst_quotation)
  values (owner_id, 'QTN/1', 'Ravi', '2095-04-24', '2095-04-26', 'sent', 80, false),
         (owner_id, 'QTN/2', 'Asha Traders', '2095-04-10', '2095-04-25', 'accepted', 90, false),
         (owner_id, 'QTN/3', 'Ravi', '2095-03-30', '2095-04-30', 'sent', 70, false);

  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  result := public.home_summary('2095-04-01', '2095-04-25', '2095-03-01', '2095-03-25',
                                '2095-04-25', 7);
  if (result ->> 'sales')::numeric <> 404.60
     or (result ->> 'invoice_count')::int <> 3
     or (result ->> 'prev_sales')::numeric <> 300
     or (result ->> 'collected')::numeric <> 218.25
     or (result ->> 'payment_count')::int <> 2
     or (result ->> 'quotation_count')::int <> 2
     or (result ->> 'to_collect')::numeric <> 486.35
     or (result ->> 'unpaid_count')::int <> 3
     or (result ->> 'overdue')::numeric <> 436.25
     or (result ->> 'overdue_count')::int <> 2 then
    raise exception 'home_summary totals differ: %', result;
  end if;

  select string_agg((x ->> 'day') || '=' || ((x ->> 'sales')::numeric)::text || '/' || (x ->> 'count'), ' ')
    into rows_text from jsonb_array_elements(result -> 'days') x;
  if rows_text <> '2095-04-19=0/0 2095-04-20=50.10/1 2095-04-21=0/0 2095-04-22=0/0 '
                  '2095-04-23=0/0 2095-04-24=0/0 2095-04-25=0/0' then
    raise exception 'home_summary days differ: %', rows_text;
  end if;

  select string_agg((x ->> 'invoice_number') || ':' || (x ->> 'days_overdue') || ':'
                    || ((x ->> 'balance_amount')::numeric)::text || ':' || coalesce(x ->> 'phone', '-'), ' ')
    into rows_text from jsonb_array_elements(result -> 'overdue_invoices') x;
  if rows_text <> 'INV/D:39:300.00:9876543210 INV/B:13:136.25:9876543210' then
    raise exception 'home_summary overdue invoices differ: %', rows_text;
  end if;

  select string_agg((x ->> 'quotation_number') || ':' || (x ->> 'days_left'), ' ')
    into rows_text from jsonb_array_elements(result -> 'expiring_quotations') x;
  if rows_text <> 'QTN/1:1' then
    raise exception 'home_summary expiring quotations differ: %', rows_text;
  end if;

  select string_agg((x ->> 'method') || ':' || ((x ->> 'amount')::numeric)::text || ':' || (x ->> 'count'), ' ')
    into rows_text from jsonb_array_elements(result -> 'methods') x;
  if rows_text <> 'upi:118.00:1 cash:100.25:1' then
    raise exception 'home_summary methods differ: %', rows_text;
  end if;

  select string_agg((x ->> 'customer') || ':' || ((x ->> 'sales')::numeric)::text, ' ')
    into rows_text from jsonb_array_elements(result -> 'top_customers') x;
  if rows_text <> 'Ravi:236.50 Asha Traders:168.10' then
    raise exception 'home_summary top customers differ: %', rows_text;
  end if;

  select string_agg((x ->> 'item') || ':' || ((x ->> 'quantity')::numeric)::text, ' ')
    into rows_text from jsonb_array_elements(result -> 'best_sellers') x;
  if rows_text <> 'Tea:3.000 Coffee:1.000' then
    raise exception 'home_summary best sellers differ: %', rows_text;
  end if;

  -- Another login sees nothing of this business.
  perform set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
  result := public.home_summary('2095-04-01', '2095-04-25', '2095-03-01', '2095-03-25',
                                '2095-04-25', 7);
  if (result ->> 'sales')::numeric <> 0 or (result ->> 'to_collect')::numeric <> 0
     or jsonb_array_length(result -> 'expiring_quotations') <> 0 then
    raise exception 'home_summary leaks another business: %', result;
  end if;
end;
$$;
select 'home summary regressions reached the end' as result;
rollback;
