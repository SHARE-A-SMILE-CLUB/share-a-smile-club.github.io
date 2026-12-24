create table if not exists public.club_project_finance_entries (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.club_projects(id) on delete cascade,
  entry_type text not null check (entry_type in ('budget','income','expense')),
  category text not null check (char_length(btrim(category)) between 2 and 100),
  description text not null check (char_length(btrim(description)) between 3 and 1200),
  amount numeric(12,2) not null check (amount > 0),
  transaction_date date not null default current_date,
  reference text,
  status text not null default 'pending' check (status in ('pending','approved','declined')),
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  review_note text not null default ''
);
create index if not exists club_project_finance_entries_project_date_idx on public.club_project_finance_entries(project_id, transaction_date desc);
create index if not exists club_project_finance_entries_status_idx on public.club_project_finance_entries(status, created_at desc);
alter table public.club_project_finance_entries enable row level security;
grant select, insert, update, delete on public.club_project_finance_entries to authenticated;
drop policy if exists "Active executives can view project finance entries" on public.club_project_finance_entries;
create policy "Active executives can view project finance entries" on public.club_project_finance_entries for select to authenticated using (public.current_executive_office() is not null);
drop policy if exists "Executives can submit project finance entries" on public.club_project_finance_entries;
create policy "Executives can submit project finance entries" on public.club_project_finance_entries for insert to authenticated with check (public.current_executive_office() is not null and created_by = (select auth.uid()) and status = 'pending' and reviewed_by is null and reviewed_at is null);
drop policy if exists "Treasurer and Chairperson review project finance entries" on public.club_project_finance_entries;
create policy "Treasurer and Chairperson review project finance entries" on public.club_project_finance_entries for update to authenticated using (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text])) with check (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text]));
drop policy if exists "Chairperson deletes project finance entries" on public.club_project_finance_entries;
create policy "Chairperson deletes project finance entries" on public.club_project_finance_entries for delete to authenticated using (public.current_executive_office() = 'Chairperson'::text);
create or replace function public.sync_approved_project_finance_to_ledger() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status = 'approved' and old.status is distinct from 'approved' and new.entry_type in ('income','expense')
     and not exists (select 1 from public.finance_ledger_entries where reference = 'PROJECT-FINANCE:' || new.id::text) then
    insert into public.finance_ledger_entries (transaction_date, entry_type, category, description, reference, amount, created_by)
    values (new.transaction_date, new.entry_type, 'Project · ' || new.category, left(new.description, 500), 'PROJECT-FINANCE:' || new.id::text, new.amount, coalesce(new.reviewed_by, new.created_by));
  end if;
  return new;
end;
$$;
revoke all on function public.sync_approved_project_finance_to_ledger() from public, anon, authenticated;
drop trigger if exists sync_approved_project_finance_to_ledger on public.club_project_finance_entries;
create trigger sync_approved_project_finance_to_ledger after update of status on public.club_project_finance_entries for each row execute function public.sync_approved_project_finance_to_ledger();
