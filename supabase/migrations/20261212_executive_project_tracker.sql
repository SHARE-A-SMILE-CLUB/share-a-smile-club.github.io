create table if not exists public.executive_project_updates (
  id uuid primary key default gen_random_uuid(),
  project_code text not null default 'FEB2027_OLKALOU_SPECIAL_NEEDS',
  office text not null,
  entry_type text not null check (entry_type in ('progress','adjustment')),
  title text not null check (char_length(trim(title)) between 3 and 140),
  details text not null check (char_length(trim(details)) between 3 and 4000),
  requested_change text,
  status text not null default 'pending' check (status in ('pending','approved','declined')),
  created_by uuid not null references auth.users(id) on delete restrict default auth.uid(),
  created_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  review_note text
);
create index if not exists executive_project_updates_project_created_idx on public.executive_project_updates(project_code, created_at desc);
create index if not exists executive_project_updates_office_idx on public.executive_project_updates(office, created_at desc);
alter table public.executive_project_updates enable row level security;
grant select, insert, update on public.executive_project_updates to authenticated;
drop policy if exists "Project updates visible to own office and Chairperson" on public.executive_project_updates;
create policy "Project updates visible to own office and Chairperson" on public.executive_project_updates for select to authenticated using ((select public.current_executive_office()) = 'Chairperson' or office = (select public.current_executive_office()));
drop policy if exists "Executives submit project updates for own office" on public.executive_project_updates;
create policy "Executives submit project updates for own office" on public.executive_project_updates for insert to authenticated with check (office = (select public.current_executive_office()) and created_by = (select auth.uid()));
drop policy if exists "Chairperson reviews project updates" on public.executive_project_updates;
create policy "Chairperson reviews project updates" on public.executive_project_updates for update to authenticated using ((select public.current_executive_office()) = 'Chairperson') with check ((select public.current_executive_office()) = 'Chairperson');
