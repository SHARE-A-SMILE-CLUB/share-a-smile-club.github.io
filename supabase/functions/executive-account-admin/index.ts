// Supabase Edge Function: executive-account-admin
// Deploy this function with JWT verification enabled.
// Required Edge Function secrets: SUPABASE_URL, SUPABASE_ANON_KEY,
// SUPABASE_SERVICE_ROLE_KEY. Never expose the service-role key to the browser.

import { createClient } from "npm:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

const ALLOWED_ORIGIN = "https://share-a-smile-club.github.io";
const LOGIN_DOMAIN = "officers.shareasmile.invalid";

// Office IDs are fixed server-side. The browser cannot choose an arbitrary
// Auth email or database office value.
const OFFICES: Record<string, string> = {
  "OFF-02": "Vice Chairperson",
  "OFF-03": "Secretary General",
  "OFF-04": "Assistant Secretary",
  "OFF-05": "Treasurer",
  "OFF-06": "Organising Secretary",
  "OFF-07": "Publicity Officer",
  "OFF-08": "Projects Coordinator",
  "OFF-09": "Welfare Coordinator",
  "OFF-10": "Partnership Coordinator",
};

const corsHeaders = {
  "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json; charset=utf-8" },
  });
}

function generatePassword(): string {
  const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@$%*-_";
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => alphabet[b % alphabet.length]).join("");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") return json({ error: "Method not allowed." }, 405);

  const origin = req.headers.get("origin");
  if (origin && origin !== ALLOWED_ORIGIN) return json({ error: "Origin not allowed." }, 403);

  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return json({ error: "Chairperson sign-in required." }, 401);
  const token = authorization.slice(7);

  const caller = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authorization } },
  });
  const { data: userData, error: userError } = await caller.auth.getUser(token);
  if (userError || !userData.user) return json({ error: "Invalid or expired sign-in." }, 401);

  // Resolve office from the authenticated user's database profile, never from
  // a client-supplied office label or browser session.
  const { data: callerOffice, error: officeError } = await caller.rpc("current_executive_office");
  if (officeError || callerOffice !== "Chairperson") {
    return json({ error: "Only the active Chairperson may manage executive accounts." }, 403);
  }

  let body: { action?: string; officeId?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "Invalid request body." }, 400);
  }
  const officeId = String(body.officeId ?? "").toUpperCase();
  const office = OFFICES[officeId];
  if (!office) return json({ error: "Unknown or restricted office ID." }, 400);
  if (body.action !== "provision" && body.action !== "reset") {
    return json({ error: "Action must be provision or reset." }, 400);
  }

  const admin = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const email = `${officeId.toLowerCase()}@${LOGIN_DOMAIN}`;
  const password = generatePassword();

  const { data: existingProfiles, error: profileLookupError } = await admin
    .from("executive_profiles")
    .select("user_id, active")
    .eq("office", office)
    .limit(2);

  if (profileLookupError) return json({ error: "Could not inspect office profile." }, 500);
  if ((existingProfiles ?? []).length > 1) {
    return json({ error: "Multiple profiles exist for this office. Resolve duplicates before proceeding." }, 409);
  }

  const existing = existingProfiles?.[0];
  if (existing && existing.active !== true) {
    return json({ error: "This office profile is inactive. The Chair must resolve its status before account access is issued." }, 409);
  }

  if (body.action === "reset" && !existing) {
    return json({ error: "No active account is linked to this office. Provision it first." }, 404);
  }

  if (existing) {
    const { error: updateError } = await admin.auth.admin.updateUserById(existing.user_id, { password });
    if (updateError) return json({ error: "Could not reset this office password." }, 500);
    return json({
      ok: true,
      action: "reset",
      officeId,
      office,
      temporaryPassword: password,
      message: "Password reset. Share this temporary password privately and ask the officer to change it after signing in.",
    });
  }

  if (body.action !== "provision") return json({ error: "Account does not exist." }, 404);

  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { office_id: officeId, office },
  });
  if (createError || !created.user) {
    return json({ error: "Could not create the office Auth account. Check Auth configuration and retry." }, 500);
  }

  const { error: insertError } = await admin.from("executive_profiles").insert({
    user_id: created.user.id,
    office,
    active: true,
  });
  if (insertError) {
    // Roll back the Auth user if its database office link could not be created.
    await admin.auth.admin.deleteUser(created.user.id);
    return json({ error: "The Auth account was rolled back because its office profile could not be linked." }, 500);
  }

  return json({
    ok: true,
    action: "provision",
    officeId,
    office,
    temporaryPassword: password,
    message: "Account created. Share this temporary password privately and ask the officer to change it after signing in.",
  });
});
