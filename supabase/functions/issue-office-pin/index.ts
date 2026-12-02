// Supabase Edge Function: issue-office-pin
// Required secrets: SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
// Deploy with: supabase functions deploy issue-office-pin
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const offices = [
  "Vice Chairperson", "Secretary General", "Assistant Secretary", "Treasurer",
  "Organising Secretary", "Publicity Officer", "Projects Coordinator",
  "Welfare Coordinator", "Partnership Coordinator"
];

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS"
};

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const authorization = req.headers.get("Authorization") || "";
  if (!authorization.startsWith("Bearer ")) return json({ error: "Sign in as Chairperson first." }, 401);

  const caller = createClient(url, anonKey, { global: { headers: { Authorization: authorization } } });
  const { data: userData, error: userError } = await caller.auth.getUser();
  if (userError || !userData.user) return json({ error: "Your session is invalid. Sign in again." }, 401);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
  const { data: profile, error: profileError } = await admin
    .from("executive_profiles").select("office,active").eq("user_id", userData.user.id).maybeSingle();

  if (profileError || profile?.office !== "Chairperson" || profile.active !== true)
    return json({ error: "Only the active Chairperson can issue office credentials." }, 403);

  let body: { office?: string; password?: string; pin?: string };
  try { body = await req.json(); } catch { return json({ error: "Invalid request." }, 400); }
  const office = String(body.office || "");
  const pin = String(body.password || body.pin || "");
  if (!offices.includes(office)) return json({ error: "Select a valid office. Chairperson credentials cannot be reset here." }, 400);
  if (!/^[A-Za-z0-9!@#$%^&*()_+=.-]{12,64}$/.test(pin))
    return json({ error: "Use a strong password of at least 12 letters, numbers or symbols." }, 400);

  const email = `${slug(office)}@office.shareasmile.invalid`;
  const { data: listed, error: listError } = await admin.auth.admin.listUsers({ page: 1, perPage: 1000 });
  if (listError) return json({ error: "Could not locate the office account." }, 500);

  const existing = listed.users.find((u) => u.email === email);
  let userId = existing?.id;
  if (existing) {
    const { error } = await admin.auth.admin.updateUserById(existing.id, {
      password: pin, email_confirm: true, user_metadata: { office }
    });
    if (error) return json({ error: "Could not reset this office credential." }, 500);
  } else {
    const { data, error } = await admin.auth.admin.createUser({
      email, password: pin, email_confirm: true, user_metadata: { office }
    });
    if (error || !data.user) return json({ error: error?.message || "Could not create office account." }, 500);
    userId = data.user.id;
  }

  const { error: upsertError } = await admin.from("executive_profiles").upsert({
    user_id: userId, office, active: true
  });
  if (upsertError) return json({ error: "Account created but office assignment failed. Contact technical support." }, 500);

  return json({ success: true, office, message: `Credential issued for ${office}. Give the password directly to the office holder.` });
});
