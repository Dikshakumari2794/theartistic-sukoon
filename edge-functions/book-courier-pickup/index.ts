// Supabase Edge Function: book-courier-pickup
// Admin-only. Creates an order in Shiprocket for an already-paid
// artwork order, so the admin doesn't have to retype shipping
// details inside Shiprocket's own dashboard. The admin still opens
// Shiprocket afterwards to pick a courier and schedule the actual
// pickup (AWB assignment) — this function only creates the order.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const SHIPROCKET_BASE = "https://apiv2.shiprocket.in/v1/external";

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

async function getShiprocketToken() {
  const email = Deno.env.get("SHIPROCKET_EMAIL")!;
  const password = Deno.env.get("SHIPROCKET_PASSWORD")!;

  const res = await fetch(`${SHIPROCKET_BASE}/auth/login`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });

  const data = await res.json();

  if (!res.ok || !data.token) {
    throw new Error(
      "Shiprocket login failed: " + (data.message || res.status)
    );
  }

  return data.token as string;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization") || "";

    // ---- Check the caller is a logged-in admin ----
    const supabaseClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } }
    );

    const {
      data: { user },
      error: userError,
    } = await supabaseClient.auth.getUser();

    if (userError || !user) {
      return jsonResponse({ success: false, error: "Not authenticated" }, 401);
    }

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
    );

    const { data: adminRow, error: adminError } = await supabaseAdmin
      .from("admin_users")
      .select("user_id")
      .eq("user_id", user.id)
      .maybeSingle();

    if (adminError) {
      console.error("admin_users lookup error:", adminError);
    }
    console.log("checking admin for user.id =", user.id, "found:", adminRow);

    if (!adminRow) {
      return jsonResponse(
        {
          success: false,
          error: "Only an admin can book a courier pickup",
          debug_user_id: user.id,
          debug_lookup_error: adminError?.message || null,
        },
        403
      );
    }

    // ---- Read input ----
    const {
      order_id,
      pincode,
      city,
      state,
    } = await req.json();

    if (!order_id || !pincode || !city || !state) {
      return jsonResponse(
        { success: false, error: "order_id, pincode, city and state are required" },
        400
      );
    }

    // ---- Load the order ----
    const { data: order, error: fetchError } = await supabaseAdmin
      .from("artwork_orders")
      .select(
        "id, artwork_name, price, buyer_name, email, phone, address, status, courier_status"
      )
      .eq("id", order_id)
      .maybeSingle();

    if (fetchError) {
      return jsonResponse(
        { success: false, error: "Lookup failed: " + fetchError.message },
        500
      );
    }

    if (!order) {
      return jsonResponse({ success: false, error: "Order not found" }, 404);
    }

    if (order.status !== "Payment Verified" && order.status !== "Shipped") {
      return jsonResponse(
        {
          success: false,
          error:
            "This order's payment is not verified yet. Verify the payment before booking a pickup.",
        },
        400
      );
    }

    if (order.courier_status && order.courier_status !== "Not Booked") {
      return jsonResponse({
        success: true,
        already: true,
        courier_status: order.courier_status,
        shiprocket_order_id: order.shiprocket_order_id,
      });
    }

    // ---- Authenticate with Shiprocket ----
    const token = await getShiprocketToken();

    const pickupLocation = Deno.env.get("SHIPROCKET_PICKUP_LOCATION")!;

    const nameParts = (order.buyer_name || "Customer").trim().split(" ");
    const firstName = nameParts[0];
    const lastName = nameParts.slice(1).join(" ") || firstName;

    const shiprocketOrderId = "TAS-" + order.id + "-" + Date.now();

    const orderPayload = {
      order_id: shiprocketOrderId,
      order_date: new Date().toISOString().slice(0, 19).replace("T", " "),
      pickup_location: pickupLocation,
      billing_customer_name: firstName,
      billing_last_name: lastName,
      billing_address: order.address,
      billing_city: city,
      billing_pincode: pincode,
      billing_state: state,
      billing_country: "India",
      billing_email: order.email,
      billing_phone: (order.phone || "").replace(/\D/g, "").slice(-10) ||
        "9999999999",
      shipping_is_billing: true,
      order_items: [
        {
          name: order.artwork_name || "Artwork",
          sku: "ART-" + order.id,
          units: 1,
          selling_price: Number(order.price) || 0,
        },
      ],
      payment_method: "Prepaid",
      sub_total: Number(order.price) || 0,
      length: 30,
      breadth: 30,
      height: 5,
      weight: 1,
    };

    const createRes = await fetch(
      `${SHIPROCKET_BASE}/orders/create/adhoc`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${token}`,
        },
        body: JSON.stringify(orderPayload),
      }
    );

    const createData = await createRes.json();

    if (!createRes.ok || createData.status_code === 0 || !createData.order_id) {
      console.error("Shiprocket create order failed:", createData);
      return jsonResponse(
        {
          success: false,
          error:
            "Shiprocket could not create the order: " +
            (createData.message || JSON.stringify(createData)),
        },
        502
      );
    }

    const { error: updateError } = await supabaseAdmin
      .from("artwork_orders")
      .update({
        courier_status: "Order Created",
        shiprocket_order_id: String(createData.order_id),
        shiprocket_shipment_id: createData.shipment_id
          ? String(createData.shipment_id)
          : null,
        shipping_pincode: pincode,
        shipping_city: city,
        shipping_state: state,
      })
      .eq("id", order_id);

    if (updateError) throw updateError;

    return jsonResponse({
      success: true,
      courier_status: "Order Created",
      shiprocket_order_id: createData.order_id,
      shiprocket_shipment_id: createData.shipment_id,
    });
  } catch (error) {
    console.error("book-courier-pickup error:", error);
    return jsonResponse({ success: false, error: error.message }, 500);
  }
});
