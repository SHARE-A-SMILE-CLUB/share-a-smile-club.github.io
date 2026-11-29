-- Share a Smile Charity Club: secure Supabase foundation
-- Run this file in Supabase Dashboard > SQL Editor as project owner.
-- Public visitors may submit registrations, but cannot read the member table.
-- Executive access is authenticated and restricted by office role.

create table if not exists public.executive_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  office text not null check (office in (
    'Chairperson','Vice Chairperson','Secretary General','Assistant Secretary',
    'Treasurer','Organising Secretary','Publicity Officer','Projects Coordinator',
    'Welfare Coordinator','Partnership Coordinator'
  )),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.members (
  id bigint generated always as identity primary key,
  registration_no text unique,
  full_name text not null check (char_length(trim(full_name)) between 2 and 100),
  student_id text not null check (char_length(trim(student_id)) between 2 and 40),
  email text not null check (char_length(trim(email)) <= 120),
  phone text not null check (char_length(trim(phone)) between 7 and 25),
  mpesa_code text not null unique check (mpesa_code ~* '^[a-z0-9]{8,12}$'),
  payment_status text not null default 'pending' check (payment_status in ('pending','approved','rejected')),
  created_at timestamptz not null default now()
);

create table if not exists public.executive_announcements (
  id bigint generated always as identity primary key,
  title text not null,
  body text not null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create table if not exists public.executive_reports (
  id bigint generated always as identity primary key,
  week_start date not null,
  report text not null,
  office text not null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

alter table public.executive_profiles enable row level security;
alter table public.members enable row level security;
alter table public.executive_announcements enable row level security;
alter table public.executive_reports enable row level security;

-- The Chairperson profile is bootstrapped using the Auth user UID supplied
-- by the account owner. This upsert is safe to re-run.
insert into public.executive_profiles (user_id, office, active)
values ('8c53c772-74c4-40f6-b348-03649865e190', 'Chairperson', true)
on conflict (user_id) do update set office = excluded.office, active = true;

-- Helper checks the caller's authenticated office without exposing profile rows.
create or replace function public.current_executive_office()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select ep.office
  from public.executive_profiles ep
  where ep.user_id = (select auth.uid()) and ep.active = true
  limit 1
$$;

revoke all on function public.current_executive_office() from public;
grant execute on function public.current_executive_office() to authenticated;

-- Members: public registration is insert-only. No anonymous reads or edits.
drop policy if exists "Public can submit member registration" on public.members;
create policy "Public can submit member registration"
on public.members for insert to anon, authenticated
with check (
  registration_no is null
  and payment_status = 'pending'
);

drop policy if exists "Executives can read members" on public.members;
create policy "Executives can read members"
on public.members for select to authenticated
using (public.current_executive_office() is not null);

drop policy if exists "Chairperson and Treasurer can update member payment status" on public.members;
create policy "Chairperson and Treasurer can update member payment status"
on public.members for update to authenticated
using (public.current_executive_office() in ('Chairperson','Treasurer'))
with check (public.current_executive_office() in ('Chairperson','Treasurer'));

-- Only the Chairperson may add/update executive assignments. Direct table access
-- is restricted; new office accounts should be invited in Supabase Auth first.
drop policy if exists "Chairperson manages executive profiles" on public.executive_profiles;
create policy "Chairperson manages executive profiles"
on public.executive_profiles for all to authenticated
using (public.current_executive_office() = 'Chairperson')
with check (public.current_executive_office() = 'Chairperson');

drop policy if exists "Executives read announcements" on public.executive_announcements;
create policy "Executives read announcements"
on public.executive_announcements for select to authenticated
using (public.current_executive_office() is not null);

drop policy if exists "Chairperson and Secretary publish announcements" on public.executive_announcements;
create policy "Chairperson and Secretary publish announcements"
on public.executive_announcements for insert to authenticated
with check (
  public.current_executive_office() in ('Chairperson','Secretary General')
  and created_by = (select auth.uid())
);

drop policy if exists "Executives read reports" on public.executive_reports;
create policy "Executives read reports"
on public.executive_reports for select to authenticated
using (public.current_executive_office() is not null);

drop policy if exists "Executives submit own reports" on public.executive_reports;
create policy "Executives submit own reports"
on public.executive_reports for insert to authenticated
with check (
  public.current_executive_office() is not null
  and created_by = (select auth.uid())
  and office = public.current_executive_office()
);

-- Sequence generation is deliberately reserved for a server-side registration
-- workflow in the next integration step. Do not generate IDs in browser code.
