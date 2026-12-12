-- Public-facing aggregate only: expose the number of submitted membership applications,
-- never member names, phone numbers, emails, student IDs or payment references.

create or replace function public.get_public_registration_count()
returns bigint
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::bigint
  from public.members;
$$;

revoke all on function public.get_public_registration_count() from public;
grant execute on function public.get_public_registration_count() to anon, authenticated;
