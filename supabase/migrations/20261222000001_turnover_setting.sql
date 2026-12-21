-- Round 2, R15 (21 Dec 2026): the business's turnover in the last financial
-- year, for the GSTR-1 checks. The GST portal needs at least 6 digits of
-- HSN when the annual aggregate turnover (AATO) is above Rs 5 crore, and at
-- least 4 digits up to Rs 5 crore (GSTR-1 user manual and FAQ, tutorial.gst.gov.in).
-- False (up to Rs 5 crore) by default, the case for nearly every Simplek
-- business.
begin;

alter table public.business_profiles
  add column if not exists turnover_above_5_crore boolean not null default false;

commit;

notify pgrst, 'reload schema';
