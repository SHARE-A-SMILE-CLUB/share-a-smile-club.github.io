-- Stage 1: office task management for Share A Smile Charity Club.
-- Tasks are assigned to an executive office. Only the Chairperson creates tasks;
-- each office can read its own tasks and change only the task status via RPC.

create table if not exists public.executive_tasks (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(trim(title)) between 3 and 120),
  description text not null default '' check (char_length(description) <= 2000),
  assigned_office text not null,
  due_date date,
  priority text not null default 'normal'
    check (priority in ('low','normal','high','urgent')),
  status text not null default 'pending'
    check (status in ('pending','in_progress','completed')),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);

create index if not exists executive_tasks_office_status_due_idx
  on public.executive_tasks (assigned_office, status, due_date);

alter table public.executive_tasks enable row level security;

drop policy if exists "Active offices read assigned tasks" on public.executive_tasks;
create policy "Active offices read assigned tasks"
on public.executive_tasks for select
to authenticated
using (
  public.current_executive_office() = 'Chairperson'
  or assigned_office = public.current_executive_office()
);

drop policy if exists "Chairperson creates office tasks" on public.executive_tasks;
create policy "Chairperson creates office tasks"
on public.executive_tasks for insert
to authenticated
with check (
  public.current_executive_office() = 'Chairperson'
  and created_by = (select auth.uid())
);

grant select, insert on public.executive_tasks to authenticated;

create or replace function public.update_executive_task_status(
  p_task_id uuid,
  p_status text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_office text;
  v_assigned_office text;
begin
  v_office := public.current_executive_office();
  if v_office is null or auth.uid() is null then
    raise exception 'An active executive session is required.';
  end if;

  if p_status not in ('pending','in_progress','completed') then
    raise exception 'Invalid task status.';
  end if;

  select t.assigned_office
    into v_assigned_office
    from public.executive_tasks t
   where t.id = p_task_id
   for update;

  if v_assigned_office is null then
    raise exception 'Task not found.';
  end if;

  if v_office <> 'Chairperson' and v_office <> v_assigned_office then
    raise exception 'You can only update tasks assigned to your office.';
  end if;

  update public.executive_tasks
     set status = p_status,
         updated_at = now(),
         completed_at = case when p_status = 'completed' then now() else null end
   where id = p_task_id;
end;
$$;

revoke all on function public.update_executive_task_status(uuid,text) from public, anon;
grant execute on function public.update_executive_task_status(uuid,text) to authenticated;
