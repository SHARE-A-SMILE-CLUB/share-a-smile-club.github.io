create table if not exists public.club_donations (
  id uuid primary key default gen_random_uuid(),
  donor_name text,
  donor_email text,
  donor_phone text,
  is_anonymous boolean not null default false,
  contribution_type text not null check (contribution_type in ('cash','in_kind')),
  amount numeric(12,2),
  item_description text,
  project_id uuid references public.club_projects(id) on delete set null,
  purpose text not null default '',
  payment_channel text not null check (payment_channel in ('mpesa','bank_transfer','cash_handover','pledge','in_kind')),
  transaction_reference text,
  donor_message text not null default '',
  status text not null default 'pending' check (status in ('pending','verified','declined')),
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  review_note text not null default '',
  constraint club_donations_cash_amount_check check (
    (contribution_type = 'cash' and amount is not null and amount > 0 and item_description is null)
    or
    (contribution_type = 'in_kind' and amount is null and char_length(btrim(coalesce(item_description,''))) >= 3 and payment_channel = 'in_kind')
  ),
  constraint club_donations_anonymous_name_check check (
    is_anonymous is true or nullif(btrim(coalesce(donor_name,'')), '') is not null
  ),
  constraint club_donations_contact_check check (
    donor_email is null or donor_email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}
  )
);
create index if not exists club_donations_created_status_idx on public.club_donations(status, created_at desc);
create index if not exists club_donations_project_idx on public.club_donations(project_id, created_at desc);
alter table public.club_donations enable row level security;
grant insert on public.club_donations to anon;
grant select, update on public.club_donations to authenticated;
drop policy if exists "Public can submit donation records" on public.club_donations;
create policy "Public can submit donation records" on public.club_donations for insert to anon, authenticated
with check (status = 'pending' and reviewed_by is null and reviewed_at is null and review_note = '' and
  ((contribution_type = 'cash' and amount > 0 and payment_channel in ('mpesa','bank_transfer','cash_handover','pledge')) or
   (contribution_type = 'in_kind' and amount is null and payment_channel = 'in_kind' and char_length(btrim(coalesce(item_description,''))) >= 3)));
drop policy if exists "Active executives can view donation register" on public.club_donations;
create policy "Active executives can view donation register" on public.club_donations for select to authenticated using (public.current_executive_office() is not null);
drop policy if exists "Treasurer and Chairperson review donations" on public.club_donations;
create policy "Treasurer and Chairperson review donations" on public.club_donations for update to authenticated
using (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text]))
with check (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text]) and status in ('verified','declined') and reviewed_by = (select auth.uid()) and reviewed_at is not null);
create or replace function public.sync_verified_donation_to_finance_ledger()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare project_title text;
begin
  if new.status = 'verified' and old.status is distinct from 'verified' and new.contribution_type = 'cash'
     and new.payment_channel <> 'pledge' and new.reviewed_by is not null
     and not exists (select 1 from public.finance_ledger_entries where reference = 'CLUB-DONATION:' || new.id::text) then
    if new.project_id is not null then select title into project_title from public.club_projects where id = new.project_id; end if;
    insert into public.finance_ledger_entries (transaction_date, entry_type, category, description, reference, amount, created_by)
    values (coalesce(new.reviewed_at::date, new.created_at::date), 'income',
      case when project_title is null then 'Donations' else 'Donation · ' || left(project_title, 150) end,
      left('Verified donation from ' || case when new.is_anonymous then 'Anonymous donor' else coalesce(new.donor_name,'Donor') end ||
        case when nullif(btrim(new.purpose),'') is null then '' else ' — ' || btrim(new.purpose) end, 500),
      'CLUB-DONATION:' || new.id::text, new.amount, new.reviewed_by);
  end if;
  return new;
end;
$$;
revoke all on function public.sync_verified_donation_to_finance_ledger() from public, anon, authenticated;
drop trigger if exists sync_verified_donation_to_finance_ledger on public.club_donations;
create trigger sync_verified_donation_to_finance_ledger after update of status on public.club_donations for each row execute function public.sync_verified_donation_to_finance_ledger();

  )
);
create index if not exists club_donations_created_status_idx on public.club_donations(status, created_at desc);
create index if not exists club_donations_project_idx on public.club_donations(project_id, created_at desc);
alter table public.club_donations enable row level security;
grant insert on public.club_donations to anon;
grant select, update on public.club_donations to authenticated;
drop policy if exists "Public can submit donation records" on public.club_donations;
create policy "Public can submit donation records" on public.club_donations for insert to anon, authenticated
with check (status = 'pending' and reviewed_by is null and reviewed_at is null and review_note = '' and
  ((contribution_type = 'cash' and amount > 0 and payment_channel in ('mpesa','bank_transfer','cash_handover','pledge')) or
   (contribution_type = 'in_kind' and amount is null and payment_channel = 'in_kind' and char_length(btrim(coalesce(item_description,''))) >= 3)));
drop policy if exists "Active executives can view donation register" on public.club_donations;
create policy "Active executives can view donation register" on public.club_donations for select to authenticated using (public.current_executive_office() is not null);
drop policy if exists "Treasurer and Chairperson review donations" on public.club_donations;
create policy "Treasurer and Chairperson review donations" on public.club_donations for update to authenticated
using (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text]))
with check (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text]) and status in ('verified','declined') and reviewed_by = (select auth.uid()) and reviewed_at is not null);
create or replace function public.sync_verified_donation_to_finance_ledger()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare project_title text;
begin
  if new.status = 'verified' and old.status is distinct from 'verified' and new.contribution_type = 'cash'
     and new.payment_channel <> 'pledge' and new.reviewed_by is not null
     and not exists (select 1 from public.finance_ledger_entries where reference = 'CLUB-DONATION:' || new.id::text) then
    if new.project_id is not null then select title into project_title from public.club_projects where id = new.project_id; end if;
    insert into public.finance_ledger_entries (transaction_date, entry_type, category, description, reference, amount, created_by)
    values (coalesce(new.reviewed_at::date, new.created_at::date), 'income',
      case when project_title is null then 'Donations' else 'Donation · ' || left(project_title, 150) end,
      left('Verified donation from ' || case when new.is_anonymous then 'Anonymous donor' else coalesce(new.donor_name,'Donor') end ||
        case when nullif(btrim(new.purpose),'') is null then '' else ' — ' || btrim(new.purpose) end, 500),
      'CLUB-DONATION:' || new.id::text, new.amount, new.reviewed_by);
  end if;
  return new;
end;
$$;
revoke all on function public.sync_verified_donation_to_finance_ledger() from public, anon, authenticated;
drop trigger if exists sync_verified_donation_to_finance_ledger on public.club_donations;
create trigger sync_verified_donation_to_finance_ledger after update of status on public.club_donations for each row execute function public.sync_verified_donation_to_finance_ledger();
