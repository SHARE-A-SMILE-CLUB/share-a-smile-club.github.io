alter table public.club_donations
  drop constraint if exists club_donations_contact_check,
  drop constraint if exists club_donations_text_lengths_check;
alter table public.club_donations
  add constraint club_donations_contact_check
    check (donor_email is null or donor_email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+[.][A-Z]{2,}$'),
  add constraint club_donations_text_lengths_check
    check (
      char_length(coalesce(donor_name,'')) <= 140
      and char_length(coalesce(donor_email,'')) <= 160
      and char_length(coalesce(donor_phone,'')) <= 40
      and char_length(coalesce(item_description,'')) <= 1200
      and char_length(coalesce(purpose,'')) <= 1000
      and char_length(coalesce(transaction_reference,'')) <= 160
      and char_length(coalesce(donor_message,'')) <= 1000
      and char_length(coalesce(review_note,'')) <= 1000
    );

drop policy if exists "Public can submit donation records" on public.club_donations;
create policy "Public can submit donation records"
on public.club_donations for insert to anon, authenticated
with check (
  status = 'pending'
  and reviewed_by is null
  and reviewed_at is null
  and review_note = ''
  and (
    (contribution_type = 'cash' and amount > 0 and payment_channel in ('mpesa','bank_transfer','cash_handover','pledge'))
    or
    (contribution_type = 'in_kind' and amount is null and payment_channel = 'in_kind'
      and char_length(btrim(coalesce(item_description,''))) >= 3)
  )
  and (
    project_id is null
    or exists (
      select 1 from public.club_projects p
      where p.id = project_id
        and p.public_visible is true
        and p.status in ('approved','in_progress','completed')
    )
  )
);