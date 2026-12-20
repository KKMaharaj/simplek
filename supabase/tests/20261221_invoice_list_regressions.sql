-- Round 2, R12/R13: invoice_list. "Today" is 2095-04-25. The same invoices
-- and answers are checked on the phone in test/round2_invoice_list_test.dart.
-- Made-up login, rolled back. Run as database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  result jsonb;
  rows_text text;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'list-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'list-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'List Traders', 'List Owner'), (other_id, 'Other', 'Other');

  insert into public.invoices (user_id, invoice_number, invoice_date, due_date, status,
    customer_name, customer_gstin, total_amount, paid_amount, balance_amount, deleted_at)
  values
    (owner_id, 'INV/A', '2095-04-02', '2095-04-09', 'paid', 'Asha Traders', '29ABCDE1234F1Z5', 118, 118, 0, null),
    (owner_id, 'INV/B', '2095-04-05', '2095-04-12', 'partial', 'Ravi', '', 236.50, 100.25, 136.25, null),
    (owner_id, 'INV/C', '2095-04-20', '2095-04-27', 'sent', 'Asha Traders', '', 50.10, 0, 50.10, null),
    (owner_id, 'INV/D', '2095-03-10', '2095-03-17', 'sent', 'Ravi', '', 300, 0, 300, null),
    (owner_id, 'INV/G', '2095-04-24', null, 'partial', 'Bala', '', 80, 30, 50, null),
    (owner_id, 'INV/F', '2095-04-23', '2095-04-24', 'sent', 'Ravi', '', 555, 0, 555, now());
  insert into public.invoices (user_id, invoice_number, invoice_date, status, customer_name,
    total_amount, paid_amount, balance_amount)
  values (owner_id, null, '2095-04-21', 'draft', 'Ravi', 999, 0, 999),
         (other_id, 'X/1', '2095-04-21', 'sent', 'Ravi', 5, 0, 5);

  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  result := public.invoice_list(p_today => '2095-04-25');
  if result -> 'counts' <> '{"all": 6, "unpaid": 1, "overdue": 2, "part_paid": 1, "paid": 1, "draft": 1}'::jsonb
     or (result ->> 'total')::int <> 6 then
    raise exception 'invoice_list counts differ: %', result -> 'counts';
  end if;
  select string_agg(coalesce(x ->> 'invoice_number', 'draft') || ':' || (x ->> 'state'), ' ')
    into rows_text from jsonb_array_elements(result -> 'rows') x;
  if rows_text <> 'INV/G:part_paid draft:draft INV/C:unpaid INV/B:overdue INV/A:paid INV/D:overdue' then
    raise exception 'invoice_list newest first differs: %', rows_text;
  end if;

  result := public.invoice_list('overdue', p_today => '2095-04-25');
  if (result ->> 'total')::int <> 2 or (result ->> 'due')::numeric <> 436.25 then
    raise exception 'invoice_list overdue summary differs: %', result;
  end if;

  result := public.invoice_list('all', '2095-04-01', '2095-04-30', 'ravi', null, false,
                                '2095-04-25', 'amount_desc', 0, 1);
  select string_agg(coalesce(x ->> 'invoice_number', 'draft'), ' ')
    into rows_text from jsonb_array_elements(result -> 'rows') x;
  if (result ->> 'total')::int <> 2 or rows_text <> 'draft' then
    raise exception 'invoice_list customer, dates and paging differ: % %', result ->> 'total', rows_text;
  end if;

  result := public.invoice_list(p_term => '1234F', p_with_gstin => true, p_today => '2095-04-25');
  if (result ->> 'total')::int <> 1 then
    raise exception 'invoice_list GSTIN search differs: %', result;
  end if;
  result := public.invoice_list(p_term => '1234F', p_with_gstin => false, p_today => '2095-04-25');
  if (result ->> 'total')::int <> 0 then
    raise exception 'invoice_list searched GSTIN when not asked: %', result;
  end if;

  result := public.invoice_list(p_sort => 'customer', p_today => '2095-04-25');
  select string_agg(x ->> 'customer_name', ',')
    into rows_text from jsonb_array_elements(result -> 'rows') x;
  if rows_text not like 'Asha Traders,Asha Traders,Bala,Ravi%' then
    raise exception 'invoice_list customer A-Z differs: %', rows_text;
  end if;

  result := public.invoice_list(p_sort => 'due', p_today => '2095-04-25');
  select string_agg(coalesce(x ->> 'invoice_number', 'draft'), ' ')
    into rows_text from jsonb_array_elements(result -> 'rows') x;
  if rows_text <> 'INV/D INV/A INV/B INV/C INV/G draft' then
    raise exception 'invoice_list due date soonest differs: %', rows_text;
  end if;
end $$;
rollback;
