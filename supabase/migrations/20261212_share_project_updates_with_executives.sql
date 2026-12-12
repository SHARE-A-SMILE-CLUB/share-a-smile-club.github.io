drop policy if exists "Project updates visible to own office and Chairperson" on public.executive_project_updates;
create policy "Active executives can view project updates"
on public.executive_project_updates for select to authenticated
using ((select public.current_executive_office()) is not null);
