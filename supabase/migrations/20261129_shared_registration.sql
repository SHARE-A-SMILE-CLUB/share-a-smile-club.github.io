-- Shared registration and private verification for Share a Smile.
-- Run after supabase/schema.sql in the Supabase SQL Editor.

create sequence if not exists public.member_registration_seq start 1;

create or replace function public.submit_member_registration(
  p_full_name text,
  p_student_id text,
  p_email text,
  p_phone text,
  p_mpesa_code text
)
returns table(registration_no text, payment_status text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id text;
begin
  if length(trim(coalesce(p_full_name,''))) not between 2 and 100
     or length(trim(coalesce(p_student_id,''))) not between 2 and 40
     or length(trim(coalesce(p_email,''))) not between 5 and 120
     or length(trim(coalesce(p_phone,''))) not between 7 and 25
     or upper(trim(coalesce(p_mpesa_code,''))) !~ '^[A-Z0-9]{8,12}$' then
    raise exception 'Please check all registration details.';
  end if;

  v_id := 'SCC-' || to_char(current_date, 'YYYY') || '-' ||
          lpad(nextval('public.member_registration_seq')::text, 5, '0');

  insert into public.members
    (registration_no, full_name, student_id, email, phone, mpesa_code, payment_status)
  values
    (v_id, trim(p_full_name), trim(p_student_id), trim(p_email),
     trim(p_phone), upper(trim(p_mpesa_code)), 'pending');

  return query select v_id, 'pending'::text;
end;
$$;

create or replace function public.verify_member_registration(
  p_registration_no text,
  p_phone text
)
returns table(registration_no text, full_name text, payment_status text)
language sql
stable
security definer
set search_path = ''
as $$
  select m.registration_no, m.full_name, m.payment_status
  from public.members m
  where upper(m.registration_no) = upper(trim(coalesce(p_registration_no,'')))
    and regexp_replace(m.phone, '\\s', '', 'g') =
        regexp_replace(trim(coalesce(p_phone,'')), '\\s', '', 'g')
  limit 1
$$;

revoke all on function public.submit_member_registration(text,text,text,text,text) from public;
revoke all on function public.verify_member_registration(text,text) from public;
grant execute on function public.submit_member_registration(text,text,text,text,text) to anon, authenticated;
grant execute on function public.verify_member_registration(text,text) to anon, authenticated;

-- Restrict anonymous table access; public callers must use the two RPCs above.
revoke all on public.members from anon;

-- Allow each signed-in executive to read only their own office assignment.
drop policy if exists "Executives can read own profile" on public.executive_profiles;
create policy "Executives can read own profile"
on public.executive_profiles for select to authenticated
using (user_id = (select auth.uid()));
