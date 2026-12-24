drop policy if exists "Active executives can view donation register" on public.club_donations;
create policy "Donation register visible to designated offices"
on public.club_donations for select to authenticated
using (public.current_executive_office() = any (array['Chairperson'::text,'Treasurer'::text,'Donations Coordinator'::text]));