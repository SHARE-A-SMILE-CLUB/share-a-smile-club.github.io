create or replace function public.chairperson_issue_activity_checkin(p_activity_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_code uuid;
begin
  if auth.uid() is null or public.current_executive_office() is distinct from 'Chairperson' then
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