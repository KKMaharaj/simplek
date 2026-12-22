-- Round 2, R21: stock is worked out from stock_movements. Opening 200, sell
-- 30, add 100, sample 2, count 262 gives 262; deleting the sale puts 30
-- back; drafts and invoices before the opening date don't count; an edit
-- that replaces the items books only the difference; two invoices saved
-- from two phones each take stock once; sales can't be written by the app;
-- another business sees nothing. Made-up logins, rolled back. Run as
-- database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  other_id uuid := gen_random_uuid();
  tea uuid := gen_random_uuid();
  plate uuid := gen_random_uuid();
  a uuid := gen_random_uuid();
  b uuid := gen_random_uuid();
  c uuid := gen_random_uuid();
  d uuid := gen_random_uuid();
  early uuid := gen_random_uuid();
  in_stock numeric;
  rows_now int;
  result jsonb;
  refused boolean;

begin
  set constraints all immediate;
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'st-' || owner_id || '@example.com', now(), now()),
         (other_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'st-' || other_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name)
  values (owner_id, 'Stock Traders', 'Owner'), (other_id, 'Other', 'Other');
  insert into public.products (id, user_id, name, product_type, track_stock, low_stock_at)
  values (tea, owner_id, 'Tea powder', 'product', true, 300),
         (plate, owner_id, 'Plate', 'product', false, null);

  -- Opening 200 on 1 Apr.
  insert into public.stock_movements (user_id, product_id, movement_date, kind, quantity)
  values (owner_id, tea, '2095-04-01', 'opening', 200);

  -- Sell 30 (and 5 plates, not tracked); an invoice before the opening
  -- date and a draft take nothing.
  insert into public.invoices (id, user_id, invoice_number, invoice_date, status, customer_name,
    total_amount, paid_amount, balance_amount)
  values (a, owner_id, 'INV/1', '2095-04-02', 'sent', 'Ravi', 100, 0, 100),
         (early, owner_id, 'INV/0', '2095-03-20', 'sent', 'Ravi', 10, 0, 10),
         (b, owner_id, null, '2095-04-03', 'draft', 'Ravi', 10, 0, 10);
  insert into public.invoice_items (invoice_id, product_id, item_name, product_name, quantity, rate,
    unit_price, taxable_amount, gst_percent, gst_rate, tax_amount, amount, total_amount)
  values (a, tea, 'Tea powder', 'Tea powder', 30, 1, 1, 30, 0, 0, 0, 30, 30),
         (a, plate, 'Plate', 'Plate', 5, 1, 1, 5, 0, 0, 0, 5, 5),
         (early, tea, 'Tea powder', 'Tea powder', 7, 1, 1, 7, 0, 0, 0, 7, 7),
         (b, tea, 'Tea powder', 'Tea powder', 10, 1, 1, 10, 0, 0, 0, 10, 10);

  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 170 then
    raise exception 'after selling 30 of 200 the stock is %, not 170', in_stock;
  end if;
  if exists (select 1 from public.stock_movements where product_id = plate) then
    raise exception 'an item that does not track stock got stock rows';
  end if;

  -- Add 100, give 2 as a sample, count 262.
  insert into public.stock_movements (user_id, product_id, movement_date, kind, quantity,
    supplier_name, purchase_bill_no, purchase_value)
  values (owner_id, tea, '2095-04-04', 'stock_in', 100, 'Coorg Estates', 'B-17', 25000);
  insert into public.stock_movements (user_id, product_id, movement_date, kind, quantity, reason)
  values (owner_id, tea, '2095-04-05', 'stock_out', -2, 'sample');
  insert into public.stock_movements (user_id, product_id, movement_date, kind, quantity, reason,
    counted, expected)
  values (owner_id, tea, '2095-04-30', 'count_adjustment', 262 - 268, 'count', 262, 268);
  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 262 then
    raise exception 'opening 200, sell 30, add 100, sample 2, count 262 gives %', in_stock;
  end if;

  -- Saving the invoice again (items replaced in one transaction) books
  -- nothing new; selling 35 instead of 30 books 5 more.
  set constraints all deferred;
  delete from public.invoice_items where invoice_id = a;
  insert into public.invoice_items (invoice_id, product_id, item_name, product_name, quantity, rate,
    unit_price, taxable_amount, gst_percent, gst_rate, tax_amount, amount, total_amount)
  values (a, tea, 'Tea powder', 'Tea powder', 30, 1, 1, 30, 0, 0, 0, 30, 30);
  set constraints all immediate;
  select count(*) into rows_now from public.stock_movements where invoice_id = a;
  if rows_now <> 1 then
    raise exception 'saving an unchanged invoice again wrote % stock rows, not 1', rows_now;
  end if;
  update public.invoice_items set quantity = 35 where invoice_id = a and product_id = tea;
  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 257 then
    raise exception 'selling 35 instead of 30 gives %, not 257', in_stock;
  end if;
  update public.invoice_items set quantity = 30 where invoice_id = a and product_id = tea;

  -- Deleting the sale puts 30 back.
  update public.invoices set deleted_at = now() where id = a;
  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 292 then
    raise exception 'deleting the sale of 30 gives %, not 292', in_stock;
  end if;
  if not exists (select 1 from public.stock_movements
                 where invoice_id = a and kind = 'sale_reversal') then
    raise exception 'deleting the sale left no sale_reversal row';
  end if;

  -- Issuing the draft takes its 10.
  update public.invoices set status = 'sent', invoice_number = 'INV/2' where id = b;
  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 282 then
    raise exception 'issuing the draft of 10 gives %, not 282', in_stock;
  end if;

  -- Two phones, offline, each upload one sale: both count, once each, even
  -- when booked again.
  insert into public.invoices (id, user_id, invoice_number, invoice_date, status, customer_name,
    total_amount, paid_amount, balance_amount)
  values (c, owner_id, 'P1/1', '2095-05-01', 'sent', 'Ravi', 1, 0, 1),
         (d, owner_id, 'P2/1', '2095-05-01', 'sent', 'Ravi', 1, 0, 1);
  insert into public.invoice_items (invoice_id, product_id, item_name, product_name, quantity, rate,
    unit_price, taxable_amount, gst_percent, gst_rate, tax_amount, amount, total_amount)
  values (c, tea, 'Tea powder', 'Tea powder', 4, 1, 1, 4, 0, 0, 0, 4, 4),
         (d, tea, 'Tea powder', 'Tea powder', 6, 1, 1, 6, 0, 0, 0, 6, 6);
  perform public.sync_invoice_stock(c);
  perform public.sync_invoice_stock(d);
  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 272 then
    raise exception 'two phones selling 4 and 6 give %, not 272', in_stock;
  end if;

  -- Home lists it: 272 is under the alert at 300.
  perform set_config('request.jwt.claim.sub', owner_id::text, true);
  result := public.stock_alerts();
  if jsonb_array_length(result) <> 1 or (result -> 0 ->> 'in_stock')::numeric <> 272 then
    raise exception 'stock_alerts gives %', result;
  end if;
  result := public.report_data();
  if jsonb_array_length(result -> 'stock_movements') <> 4 then
    raise exception 'report_data should give the 4 rows the owner wrote: %', result -> 'stock_movements';
  end if;
  result := public.offline_changes('stock_movements', null);
  if jsonb_array_length(result -> 'rows') <> 4 then
    raise exception 'offline_changes should give the 4 rows the owner wrote: %', result;
  end if;

  -- The app can't write a sale, or stock for someone else's item, or
  -- change a row other than the opening stock.
  set local role authenticated;
  refused := false;
  begin
    insert into public.stock_movements (user_id, product_id, movement_date, kind, quantity, invoice_id)
    values (owner_id, tea, '2095-05-02', 'sale', -1, c);
  exception when insufficient_privilege or check_violation then
    refused := true;
  end;
  if not refused then
    raise exception 'the app wrote a sale row';
  end if;
  update public.stock_movements set quantity = 999 where product_id = tea and kind = 'stock_in';
  update public.stock_movements set quantity = 210 where product_id = tea and kind = 'opening';
  reset role;
  if exists (select 1 from public.stock_movements where quantity = 999) then
    raise exception 'an Add stock row was overwritten';
  end if;
  select sum(quantity) into in_stock from public.stock_movements where product_id = tea;
  if in_stock <> 282 then
    raise exception 'opening 210 instead of 200 should give 282, not %', in_stock;
  end if;

  perform set_config('request.jwt.claim.sub', other_id::text, true);
  set local role authenticated;
  select count(*) into rows_now from public.stock_movements;
  refused := false;
  begin
    insert into public.stock_movements (user_id, product_id, movement_date, kind, quantity)
    values (other_id, tea, '2095-05-02', 'stock_in', 5);
  exception when insufficient_privilege then
    refused := true;
  end;
  reset role;
  if rows_now <> 0 then
    raise exception 'another business sees % stock rows', rows_now;
  end if;
  if not refused then
    raise exception 'another business added stock to this item';
  end if;
  result := public.stock_alerts();
  if jsonb_array_length(result) <> 0 then
    raise exception 'another business sees the stock alerts';
  end if;
end $$;
rollback;
