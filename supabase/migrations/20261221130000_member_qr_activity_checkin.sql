create table if not exists public.club_activity_checkin_codes (
  activity_id uuid primary key references public.executive_calendar_activities(id) on delete cascade,
  checkin_code uuid not null default gen_random_uuid(),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  rotated_at timestamptz not null default now()
);

alter table public.club_activity_checkin_codes enable row level security;

drop policy if exists "Chairperson manages activity check-in codes" on public.club_activity_checkin_codes;
create policy "Chairperson manages activity check-in codes"
on public.club_activity_checkin_codes
for all to authenticated
using ((select public.current_executive_office()) = 'Chairperson')
with check ((select public.current_executive_office()) = 'Chairperson' and created_by = (select auth.uid()));

create or replace function public.chairperson_issue_activity_checkin(p_activity_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code uuid;
begin
  if auth.uid() is null or public.current_executive_office() <> 'Chairperson' then
    raise exception 'Chairperson access is required.';
  end if;
  if not exists (select 1 from public.executive_calendar_activities a where a.id = p_activity_id) then
    raise exception 'The selected activity could not be found.';
  end if;
  insert into public.club_activity_checkin_codes(activity_id, checkin_code, created_by, rotated_at)
  values (p_activity_id, gen_random_uuid(), auth.uid(), now())
  on conflict (activity_id) do update
    set checkin_code = excluded.checkin_code, created_by = excluded.created_by, rotated_at = now()
  returning checkin_code into v_code;
  return v_code;
end;
$$;

revoke execute on function public.chairperson_issue_activity_checkin(uuid) from public, anon;
grant execute on function public.chairperson_issue_activity_checkin(uuid) to authenticated;

create or replace function public.member_check_in_activity(p_activity_id uuid, p_checkin_code uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_member_id bigint;
  v_activity public.executive_calendar_activities%rowtype;
  v_attendance_id uuid;
begin
  if auth.uid() is null then
    raise exception 'Please sign in with your approved member account first.';
  end if;
  select m.id into v_member_id
  from public.members m
  where m.member_user_id = auth.uid()
    and lower(coalesce(m.payment_status,'')) = 'approved'
    and m.chair_approved is true
  limit 1;
  if v_member_id is null then
    raise exception 'Only fully approved club members can check in.';
  end if;
  select a.* into v_activity
  from public.executive_calendar_activities a
  join public.club_activity_checkin_codes c on c.activity_id = a.id
  where a.id = p_activity_id and c.checkin_code = p_checkin_code;
  if v_activity.id is null then
    raise exception 'This activity QR code is invalid or has been replaced.';
  end if;
  if now() < v_activity.starts_at - interval '2 hours'
     or now() > coalesce(v_activity.ends_at, v_activity.starts_at + interval '6 hours') + interval '24 hours' then
    raise exception 'Check-in is not currently open for this activity.';
  end if;
  insert into public.club_activity_attendance(activity_id, member_id, attendance_status, volunteer_hours, notes, recorded_by)
  values (p_activity_id, v_member_id, 'present', 0, 'Member QR check-in', auth.uid())
  on conflict (activity_id, member_id) do update
    set attendance_status = 'present',
        notes = case
          when coalesce(public.club_activity_attendance.notes,'') = '' then 'Member QR check-in'
          when position('Member QR check-in' in public.club_activity_attendance.notes) > 0 then public.club_activity_attendance.notes
          else public.club_activity_attendance.notes || ' · Member QR check-in'
        end
  returning id into v_attendance_id;
  return jsonb_build_object('attendance_id', v_attendance_id, 'activity_title', v_activity.title, 'checked_in_at', now());
end;
$$;

revoke execute on function public.member_check_in_activity(uuid, uuid) from public, anon;
grant execute on function public.member_check_in_activity(uuid, uuid) to authenticated;
