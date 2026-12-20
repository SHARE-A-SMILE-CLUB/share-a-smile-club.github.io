-- Allow a member to view only the activity metadata for events they personally attended.
grant select on public.executive_calendar_activities to authenticated;
drop policy if exists "Members can view activities they attended" on public.executive_calendar_activities;
create policy "Members can view activities they attended"
on public.executive_calendar_activities
for select
to authenticated
using (
  exists (
    select 1
    from public.club_activity_attendance a
    join public.members m on m.id = a.member_id
    where a.activity_id = executive_calendar_activities.id
      and m.member_user_id = (select auth.uid())
  )
);
