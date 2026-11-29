-- Share A Smile: executive approvals and shared portal workflow
-- Run once after schema.sql and 20261129_shared_registration.sql.

alter table public.members
  add column if not exists chair_approved boolean not null default false,
  add column if not exists treasurer_approved boolean not null default false;

create or replace function public.approve_member(p_member_id bigint, p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_office text;
begin
  v_office := public.current_executive_office();
  if v_office is null then
    raise exception 'Not authorised.';
  end if;

  if p_action = 'reject' then
    if v_office not in ('Chairperson','Treasurer') then
      raise exception 'Only the Chairperson or Treasurer can reject a registration.';
    end if;
    update public.members
       set payment_status = 'rejected',
           chair_approved = false,
           treasurer_approved = false
     where id = p_member_id;
    return;
  end if;

  if p_action = 'chair' and v_office = 'Chairperson' then
    update public.members set chair_approved = true
     where id = p_member_id and payment_status = 'pending';
  elsif p_action = 'treasurer' and v_office = 'Treasurer' then
    update public.members set treasurer_approved = true
     where id = p_member_id and payment_status = 'pending';
  else
    raise exception 'Your office cannot perform this approval.';
  end if;

  update public.members
     set payment_status = 'approved'
   where id = p_member_id
     and chair_approved = true
     and treasurer_approved = true
     and payment_status = 'pending';
end;
$$;

revoke all on function public.approve_member(bigint,text) from public;
grant execute on function public.approve_member(bigint,text) to authenticated;

-- Public clients must use the registration and verification RPCs.
revoke all on public.members from anon;
