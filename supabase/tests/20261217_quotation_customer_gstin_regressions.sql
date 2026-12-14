-- Owner's answer of 14 Dec 2026: a quotation keeps the customer's GSTIN and
-- the converted invoice keeps it (GST quotations only); a quotation saved
-- without it (older app) still works. Made-up login, rolled back. Run as
-- database owner.
begin;
do $$
declare
  owner_id uuid := gen_random_uuid();
  gst_quote uuid := gen_random_uuid();
  plain_quote uuid := gen_random_uuid();
  old_quote uuid := gen_random_uuid();
  saved public.invoices;
begin
  insert into auth.users (id, instance_id, aud, role, email, created_at, updated_at)
  values (owner_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          'qgstin-' || owner_id || '@example.com', now(), now());
  insert into public.business_profiles (user_id, business_name, owner_name, gst_registered)
  values (owner_id, 'Quote Traders', 'Quote Owner', true);
  perform set_config('request.jwt.claim.sub', owner_id::text, true);

  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date,
    total_amount, tax_amount, customer_gstin, is_gst_quotation)
  values (gst_quote, owner_id, 'QTN/2097-98/01', 'Buyer Ltd', '2097-04-02', 118, 18,
          '29AABCU9603R1ZM', true),
         (plain_quote, owner_id, 'QTN/2097-98/02', 'Asha', '2097-04-02', 100, 0,
          '29AABCU9603R1ZM', false);
  insert into public.quotations (id, user_id, quotation_number, customer_name, quotation_date,
    total_amount)
  values (old_quote, owner_id, 'QTN/2097-98/03', 'Ravi', '2097-04-02', 50);
  insert into public.quotation_items (quotation_id, item_name, quantity, unit_price, taxable_amount,
    gst_rate, tax_amount, total_amount)
  values (gst_quote, 'Steel', 1, 100, 100, 18, 18, 118),
         (plain_quote, 'Tea', 1, 100, 100, 0, 0, 100),
         (old_quote, 'Coffee', 1, 50, 50, 0, 0, 50);

  if (select customer_gstin from public.quotations where id = old_quote) <> '' then
    raise exception 'A quotation without a GSTIN should keep an empty one';
  end if;

  saved := public.convert_quotation_to_invoice(gst_quote, '2097-04-03', 'INV');
  if saved.customer_gstin <> '29AABCU9603R1ZM' then
    raise exception 'The converted invoice lost the GSTIN: "%"', saved.customer_gstin;
  end if;
  saved := public.convert_quotation_to_invoice(plain_quote, '2097-04-03', 'INV');
  if saved.customer_gstin <> '' then
    raise exception 'A plain quotation gave its invoice a GSTIN';
  end if;
  saved := public.convert_quotation_to_invoice(old_quote, '2097-04-03', 'INV');
  if saved.customer_gstin <> '' then
    raise exception 'An old quotation gave its invoice a GSTIN';
  end if;

  raise notice 'quotation_customer_gstin: all checks passed';
end;
$$;
rollback;
