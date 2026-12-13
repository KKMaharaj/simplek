-- C3 (change request 13 Dec 2026): new quotations are valid for 6 days by
-- default. The business can change the default in Settings; each quotation
-- can still change its own date. Older rows get 6, the owner's choice.
alter table public.business_profiles
  add column if not exists quote_valid_days integer not null default 6
  constraint business_profiles_quote_valid_days_range
    check (quote_valid_days between 1 and 365);
