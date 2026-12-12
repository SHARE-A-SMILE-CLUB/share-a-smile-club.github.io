create table if not exists public.impact_gallery_items (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 3 and 120),
  description text not null default '' check (char_length(description) <= 600),
  activity_date date,
  image_path text not null,
  published boolean not null default false,
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.impact_gallery_items enable row level security;
grant select on public.impact_gallery_items to anon, authenticated;
grant insert, update, delete on public.impact_gallery_items to authenticated;
drop policy if exists "Public can view published impact gallery" on public.impact_gallery_items;
create policy "Public can view published impact gallery" on public.impact_gallery_items
for select to anon, authenticated using (published = true or public.current_executive_office() = 'Chairperson');
drop policy if exists "Approved offices can add impact gallery items" on public.impact_gallery_items;
create policy "Approved offices can add impact gallery items" on public.impact_gallery_items
for insert to authenticated with check (
  created_by = (select auth.uid())
  and public.current_executive_office() in ('Chairperson','Publicity Officer','Director of Community Outreach','Projects Coordinator')
);
drop policy if exists "Approved offices can update impact gallery items" on public.impact_gallery_items;
create policy "Approved offices can update impact gallery items" on public.impact_gallery_items
for update to authenticated using (
  public.current_executive_office() in ('Chairperson','Publicity Officer','Director of Community Outreach','Projects Coordinator')
) with check (
  public.current_executive_office() in ('Chairperson','Publicity Officer','Director of Community Outreach','Projects Coordinator')
);
drop policy if exists "Approved offices can delete impact gallery items" on public.impact_gallery_items;
create policy "Approved offices can delete impact gallery items" on public.impact_gallery_items
for delete to authenticated using (
  public.current_executive_office() in ('Chairperson','Publicity Officer','Director of Community Outreach','Projects Coordinator')
);
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('club-impact-gallery','club-impact-gallery',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];
drop policy if exists "Approved offices upload impact gallery images" on storage.objects;
create policy "Approved offices upload impact gallery images" on storage.objects
for insert to authenticated with check (
  bucket_id = 'club-impact-gallery'
  and public.current_executive_office() in ('Chairperson','Publicity Officer','Director of Community Outreach','Projects Coordinator')
);
drop policy if exists "Approved offices delete impact gallery images" on storage.objects;
create policy "Approved offices delete impact gallery images" on storage.objects
for delete to authenticated using (
  bucket_id = 'club-impact-gallery'
  and public.current_executive_office() in ('Chairperson','Publicity Officer','Director of Community Outreach','Projects Coordinator')
);
