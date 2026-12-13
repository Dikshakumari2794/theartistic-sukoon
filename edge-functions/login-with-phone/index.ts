// Supabase Edge Function: login-with-phone
//
// The login page lets a user sign in with their phone number instead of
// their email. Supabase's password login only works with an email, so
// this function looks up which email a phone number belongs to
// (from public.profiles), and the browser then signs in normally with
// that email + the password the user typed. No password is handled here.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const { phone } = await req.json();

    if (!phone || typeof phone !== "string") {
      return jsonResponse({ error: "Phone number is required." }, 400);
    }

    // Service-role client: needed because looking up another user's
    // profile row and reading their auth email must bypass RLS.
    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    const { data: profile, error: profileError } = await supabaseAdmin
      .from("profiles")
      .select("id")
      .eq("phone", phone)
      .maybeSingle();

    if (profileError) {
      console.error("profile lookup error:", profileError);
      return jsonResponse(
        { error: "Could not look up that phone number." },
        500
      );
    }

    if (!profile) {
      return jsonResponse(
        { error: "No account found with this phone number." },
        404
      );
    }

    const { data: userData, error: userError } =
      await supabaseAdmin.auth.admin.getUserById(profile.id);

    if (userError || !userData?.user?.email) {
      console.error("auth user lookup error:", userError);
      return jsonResponse(
        { error: "Could not find an account for this phone number." },
        404
      );
    }

    return jsonResponse({ email: userData.user.email });
  } catch (error) {
    console.error(error);
    return jsonResponse({ error: (error as Error).message }, 500);
  }
});
