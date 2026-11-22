-- HADI SMS: bank accounts for bank-style fee receipts.
-- School adds its bank account details in Settings; fee receipts/challans
-- are generated with these details and fee is collected against them.
-- School scoped, same RLS shape as the operations modules.

create extension if not exists pgcrypto;

create table if not exists public.bank_accounts (
  id uuid primary key default gen_random_uuid(),
  school_id integer not null references public.schools(id) on delete cascade,
  bank_name text not null,
  account_title text not null,
  account_number text not null,
  iban text,
  branch text,
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (school_id, account_number)
);

create unique index if not exists bank_accounts_one_default_per_school
  on public.bank_accounts (school_id) where is_default;

alter table public.bank_accounts enable row level security;

drop policy if exists bank_accounts_school_read on public.bank_accounts;
create policy bank_accounts_school_read on public.bank_accounts
  for select to authenticated
  using (school_id = (select p.school_id from public.profiles p where p.id = auth.uid()));

drop policy if exists bank_accounts_school_write on public.bank_accounts;
create policy bank_accounts_school_write on public.bank_accounts
  for all to authenticated
  using (school_id = (select p.school_id from public.profiles p where p.id = auth.uid()))
  with check (school_id = (select p.school_id from public.profiles p where p.id = auth.uid()));
