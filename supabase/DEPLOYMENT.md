# Share a Smile — secure portal deployment

## Important current state
The existing `index.html` is still the browser-only demo and must not be described as a live shared portal. The backend files in this directory are deployment components, not proof of a completed deployment.

## 1. Apply the database migration
In the Supabase project SQL Editor, run `supabase/migrations/20261129_shared_registration.sql` after the existing `supabase/schema.sql`.

This adds server-generated registration numbers and private verification. It does not expose a public member directory.

## 2. Deploy the office credential function
Install/use Supabase CLI and link the project:
```sh
supabase login
supabase link --project-ref csywwokylektaxegqvhp
supabase secrets set SUPABASE_URL=https://csywwokylektaxegqvhp.supabase.co
supabase secrets set SUPABASE_ANON_KEY=YOUR_SUPABASE_PUBLISHABLE_OR_ANON_KEY
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=YOUR_SUPABASE_SERVICE_ROLE_KEY
supabase functions deploy issue-office-pin
```
The service-role key is a secret. Enter it only into the Supabase CLI prompt/secret store. Never put it in GitHub, HTML, screenshots, or chat.

## 3. Chairperson access
The existing Chairperson Auth account is mapped in `schema.sql` to UID `8c53c772-74c4-40f6-b348-03649865e190`. Sign in with that account. The Edge Function checks the authenticated user's active Chairperson role before it can issue or reset another office account.

The nine non-chair offices are created on first issue. Use a strong unique credential of at least 12 characters (not a short numeric PIN). The function maps each office to an internal non-deliverable Auth email, so officers do not need personal email addresses. Hand each credential directly to its office holder and do not publish it.

## 4. Office names
- Chairperson
- Vice Chairperson
- Secretary General
- Assistant Secretary
- Treasurer
- Organising Secretary
- Publicity Officer
- Projects Coordinator
- Welfare Coordinator
- Partnership Coordinator

## 5. Before announcing the portal
The frontend still needs to be connected to Supabase Auth and these RPCs, and all ten office accounts must be issued and tested. GitHub Pages publishing alone does not deploy Supabase SQL or Edge Functions. Do not announce executive access as operational until those checks pass.
