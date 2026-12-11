// Supabase Edge Function: verify-custom-order-payment
// Verifies a Razorpay payment for a Custom Order (milestone escrow
// flow) and marks it "Paid". Ownership is checked by email, because
// custom_orders does not store a buyer_id column (it's identified by
// the email the buyer typed on the Custom Order form).
//
// This does NOT touch the custom_orders.status lifecycle column
// (Pending / Accepted / In Progress / Completed / Cancelled) — that
// is managed separately by the admin. This function only writes to
// payment_status, razorpay_order_id and razorpay_payment_id.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

async function hmacSha256Hex(message: string, secret: string) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const signatureBuffer = await crypto.subtle.sign(
    "HMAC",
    key,
    enc.encode(message)
  );
  return Array.from(new Uint8Array(signatureBuffer))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization") || "";

    const supabaseClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } }
    );

    const {
      data: { user },
      error: userError,
    } = await supabaseClient.auth.getUser();

    if (userError || !user || !user.email) {
      return new Response(
        JSON.stringify({ success: false, error: "Not authenticated" }),
        { status: 401, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const {
      razorpay_order_id,
      razorpay_payment_id,
      razorpay_signature,
      order_id,
    } = await req.json();

    if (
      !razorpay_order_id || !razorpay_payment_id || !razorpay_signature ||
      !order_id
    ) {
      return new Response(
        JSON.stringify({ success: false, error: "Missing fields" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // ---- Verify the Razorpay signature ----
    const keySecret = Deno.env.get("RAZORPAY_KEY_SECRET")!;
    const expectedSignature = await hmacSha256Hex(
      `${razorpay_order_id}|${razorpay_payment_id}`,
      keySecret
    );

    if (expectedSignature !== razorpay_signature) {
      return new Response(
        JSON.stringify({ success: false, error: "Payment signature mismatch" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // ---- Use the service role to check ownership + update the order ----
    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    const { data: orderRow, error: fetchError } = await supabaseAdmin
      .from("custom_orders")
      .select("id, email, quoted_price, payment_status")
      .eq("id", order_id)
      .maybeSingle();

    if (fetchError) {
      return new Response(
        JSON.stringify({ success: false, error: "Lookup failed: " + fetchError.message }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (!orderRow) {
      return new Response(
        JSON.stringify({ success: false, error: "Order not found" }),
        { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (
      !orderRow.email ||
      orderRow.email.toLowerCase() !== user.email.toLowerCase()
    ) {
      return new Response(
        JSON.stringify({ success: false, error: "This order does not belong to you" }),
        { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (!orderRow.quoted_price) {
      return new Response(
        JSON.stringify({ success: false, error: "This order has no quoted price yet" }),
        { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    if (orderRow.payment_status === "Paid") {
      return new Response(
        JSON.stringify({ success: true, status: "Paid", already: true }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    const { error: updateError } = await supabaseAdmin
      .from("custom_orders")
      .update({
        payment_status: "Paid",
        razorpay_order_id,
        razorpay_payment_id,
      })
      .eq("id", order_id);

    if (updateError) throw updateError;

    return new Response(
      JSON.stringify({ success: true, status: "Paid" }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (error) {
    console.error("verify-custom-order-payment error:", error);
    return new Response(
      JSON.stringify({ success: false, error: error.message }),
      { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});
