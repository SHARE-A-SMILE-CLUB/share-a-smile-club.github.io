-- Individual member accounts for Share A Smile Charity Club.
-- Run in Supabase Dashboard > SQL Editor after the existing schema and migrations.

alter table public.members
  add column if not exists member_user_id uuid unique references auth.users(id) on delete set null;

-- Each member can read only the registration row they have securely claimed.
drop policy if exists "Members can read their own membership" on public.members;
create policy "Members can read their own membership"
on public.members for select to authenticated
using (member_user_id = (select auth.uid()));

-- Link a signed-in Auth account to a registration only when its verified login
-- email matches the email supplied on that registration.
create or replace function public.claim_member_account(p_registration_no text)
returns table(
  registration_no text,
  full_name text,
  student_id text,
  email text,
  phone text,
  payment_status text,
  chair_approved boolean,
  treasurer_approved boolean,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_email text := lower(coalesce(auth.jwt() ->> 'email',''));
  v_member_id bigint;
begin
  if v_uid is null or v_email = '' then
    raise exception 'Please sign in with your member email first.';
  end if;

  select m.id into v_member_id
  from public.members m
  where upper(m.registration_no) = upper(trim(coalesce(p_registration_no,'')))
    and lower(m.email) = v_email
  order by m.created_at desc
  limit 1
  for update;

  if v_member_id is null then
    raise exception 'No registration matches that number and your signed-in email. Contact the club office if your email needs correction.';
  end if;

  if exists (
    select 1 from public.members m
    where m.id = v_member_id
      and m.member_user_id is not null
      and m.member_user_id <> v_uid
  ) then
    raise exception 'This membership is already linked to another account. Contact the club office.';
  end if;

  update public.members
     set member_user_id = v_uid
   where id = v_member_id
     and (member_user_id is null or member_user_id = v_uid);

  return query
  select m.registration_no, m.full_name, m.student_id, m.email, m.phone,
         m.payment_status, m.chair_approved, m.treasurer_approved, m.created_at
  from public.members m
  where m.id = v_member_id and m.member_user_id = v_uid;
end;
$$;

revoke all on function public.claim_member_account(text) from public;
grant execute on function public.claim_member_account(text) to authenticated;
