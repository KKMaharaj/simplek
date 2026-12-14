-- Part O3: the phone works out totals itself when offline. These are the
-- same invoices and the same expected numbers as test/local_totals_test.dart,
-- so the phone's totals and the server's agree. Made-up login, rolled back.
-- Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c uuid := gen_random_uuid();
  result jsonb;
  rows_text text;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'totals-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Totals Traders', 'Totals Owner');

  insert into public.invoices (id, user_id, invoice_number, invoice_date, status, customer_name,
    customer_gstin, total_amount, paid_amount, balance_amount, subtotal, tax_amount,
    cgst_amount, sgst_amount, igst_amount, deleted_at)
  values
    (a, owner_id, 'INV/A', '2095-04-02', 'paid', 'Asha Traders', '29ABCDE1234F1Z5',
     118, 118, 0, 100, 18, 9, 9, 0, null),
    (b, owner_id, 'INV/B', '2095-04-05', 'partial', 'Ravi', '',
     236.50, 100.25, 136.25, 200.42, 36.08, 0, 0, 36.08, null),
    (c, owner_id, 'INV/C', '2095-04-20', 'sent', 'Asha Traders', '',
     50.10, 0, 50.10, 50.10, 0, 0, 0, 0, null),
    (gen_random_uuid(), owner_id, 'INV/E', '2095-04-22', 'cancelled', 'Ravi', '',
     777, 0, 777, 777, 0, 0, 0, 0, null),
    (gen_random_uuid(), owner_id, 'INV/F', '2095-04-23', 'sent', 'Ravi', '',
     555, 0, 555, 555, 0, 0, 0, 0, now());
  insert into public.invoices (user_id, invoice_number, invoice_date, status, customer_name,
    total_amount, paid_amount, balance_amount)
  values (owner_id, null, '2095-04-21', 'draft', 'Ravi', 999, 0, 999);
  insert into public.invoice_items (invoice_id, item_name, product_name, quantity, rate, unit_price,
    taxable_amount, gst_percent, gst_rate, tax_amount, amount, total_amount)
  values (a, 'Tea', 'Tea', 2, 50, 50, 100, 18, 18, 18, 118, 118),
         (b, 'Coffee', 'Coffee', 1, 200.42, 200.42, 200.42, 18, 18, 36.08, 236.50, 236.50),
         (c, 'Tea', 'Tea', 1, 50.10, 50.10, 50.10, 0, 0, 0, 50.10, 50.10);

  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  result := public.dashboard_totals(null, null, null);
  if (result ->> 'total_sales')::numeric <> 404.60
     or (result ->> 'collected')::numeric <> 218.25
     or (result ->> 'to_collect')::numeric <> 186.35
     or (result ->> 'invoice_count')::int <> 3
     or (result ->> 'unpaid_count')::int <> 2
     or (result ->> 'partly_paid_count')::int <> 1
     or (result ->> 'paid_count')::int <> 1 then
    raise exception 'dashboard_totals differs from the phone: %', result;
  end if;
  result := public.dashboard_totals('2095-04-01', '2095-04-10', null);
  if (result ->> 'total_sales')::numeric <> 354.50 or (result ->> 'invoice_count')::int <> 2 then
    raise exception 'dashboard_totals by dates differs: %', result;
  end if;
  result := public.dashboard_totals(null, null, 'Asha Traders');
  if (result ->> 'total_sales')::numeric <> 168.10 or (result ->> 'to_collect')::numeric <> 50.10 then
    raise exception 'dashboard_totals by customer differs: %', result;
  end if;

  result := public.report_summary(null, null);
  if (result ->> 'sales')::numeric <> 404.60
     or (result ->> 'collected')::numeric <> 218.25
     or (result ->> 'outstanding')::numeric <> 186.35
     or (result ->> 'invoice_count')::int <> 3
     or (result ->> 'paid_count')::int <> 1
     or (result ->> 'pending_count')::int <> 2
     or (result ->> 'taxable')::numeric <> 300.42
     or (result ->> 'cgst')::numeric <> 9
     or (result ->> 'sgst')::numeric <> 9
     or (result ->> 'igst')::numeric <> 36.08
     or (result ->> 'tax')::numeric <> 54.08
     or (result ->> 'b2b_count')::int <> 1
     or (result ->> 'b2b_total')::numeric <> 118
     or (result ->> 'b2c_count')::int <> 1
     or (result ->> 'b2c_total')::numeric <> 236.50
     or (result ->> 'plain_count')::int <> 1 then
    raise exception 'report_summary differs from the phone: %', result;
  end if;
  select string_agg((w ->> 'start') || '..' || (w ->> 'end') || '=' || ((w ->> 'sales')::numeric)::text, ' ')
    into rows_text from jsonb_array_elements(result -> 'weeks') w;
  if rows_text <> '2095-03-24..2095-03-30=0 2095-03-31..2095-04-06=354.50 '
                  '2095-04-07..2095-04-13=0 2095-04-14..2095-04-20=50.10' then
    raise exception 'report_summary weeks differ: %', rows_text;
  end if;

  select string_agg(customer || ':' || invoice_count || ':' || sales || ':' || tax || ':' || outstanding, ' ')
    into rows_text from public.report_customers(null, null);
  if rows_text <> 'Ravi:1:236.50:36.08:136.25 Asha Traders:2:168.10:18.00:50.10' then
    raise exception 'report_customers differs: %', rows_text;
  end if;
  select string_agg(item || ':' || quantity || ':' || taxable || ':' || tax || ':' || sales, ' ')
    into rows_text from public.report_items(null, null);
  if rows_text <> 'Coffee:1.000:200.42:36.08:236.50 Tea:3.000:150.10:18.00:168.10' then
    raise exception 'report_items differs: %', rows_text;
  end if;
end;
$$;
select 'local totals regressions reached the end' as result;
rollback;
