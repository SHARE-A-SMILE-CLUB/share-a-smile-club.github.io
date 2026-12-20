-- Let authenticated members read only their own recorded attendance and volunteer hours.
-- Existing executive attendance policies remain unchanged; members receive read-only access.
alter table public.club_activity_attendance enable row level security;
grant select on public.club_activity_attendance to authenticated;
drop policy if exists "Members can view their own activity attendance" on public.club_activity_attendance;
create policy "Members can view their own activity attendance"
on public.club_activity_attendance
for select
to authenticated
using (
  exists (
    select 1
    from public.members m
    where m.id = club_activity_attendance.member_id
      and m.member_user_id = (select auth.uid())
  )
);
