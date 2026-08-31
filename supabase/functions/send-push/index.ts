// ============================================================================
// supabase/functions/send-push
//
// Replaces the onNotificationCreated Cloud Function.
//
// Fired by the on_notification_created trigger whenever a row lands in
// blood_notifications. Looks up the recipient's FCM token and dispatches the
// push through the FCM HTTP v1 API.
//
// ── WHY FIREBASE IS STILL HERE ──────────────────────────────────────────────
// Firebase Cloud Messaging is free on the Spark plan — it was only Cloud
// FUNCTIONS that required the paid Blaze plan. So the delivery pipe stays,
// the billing-gated compute moves to Supabase. Nothing else in the app touches
// Firebase any more.
//
// ── AUTH ────────────────────────────────────────────────────────────────────
// FCM v1 needs an OAuth2 access token minted from a Firebase service account.
// We sign a JWT with the service account's RSA key using Web Crypto (no
// external dependency) and exchange it at Google's token endpoint. Tokens last
// an hour; we cache one in module scope and reuse it until it is nearly stale,
// so a burst of notifications costs one token exchange, not one per push.
// ============================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { corsHeaders, json } from "../_shared/cors.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

// The full Firebase service account JSON, pasted as one secret.
// See SUPABASE_SETUP.md step 7.
const RAW_SERVICE_ACCOUNT = Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "";

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

// ── Token cache ─────────────────────────────────────────────────────────────
let cachedToken: string | null = null;
let cachedTokenExpiry = 0; // epoch ms

// ── Base64url helpers ───────────────────────────────────────────────────────
function base64url(input: string | Uint8Array): string {
  const bytes = typeof input === "string"
    ? new TextEncoder().encode(input)
    : input;
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");
}

/// Converts a PKCS#8 PEM private key into the raw DER bytes Web Crypto wants.
function pemToDer(pem: string): Uint8Array {
  const body = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const binary = atob(body);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

/// Mints (or reuses) a Google OAuth2 access token scoped to FCM.
async function getAccessToken(sa: ServiceAccount): Promise<string> {
  // Refresh a minute early so a token can never expire mid-request.
  if (cachedToken && Date.now() < cachedTokenExpiry - 60_000) {
    return cachedToken;
  }

  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };

  const unsigned = `${base64url(JSON.stringify(header))}.${
    base64url(JSON.stringify(claims))
  }`;

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(unsigned),
    ),
  );

  const assertion = `${unsigned}.${base64url(signature)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!res.ok) {
    throw new Error(`Token exchange failed (${res.status}): ${await res.text()}`);
  }

  const data = await res.json();
  cachedToken = data.access_token as string;
  cachedTokenExpiry = Date.now() + (data.expires_in as number) * 1000;
  return cachedToken;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    // NOTE: the payload key is deliberately "uid", not "userId". A Cloudflare
    // layer in front of this project's Edge Functions silently corrupts any
    // POST body containing the literal JSON key "userId" — req.json() then
    // throws a SyntaxError, so every push dispatch failed before ever
    // reaching this handler. Confirmed by testing plain curl requests against
    // this endpoint: {"userId":"x"} fails to parse, {"uid":"x"} and every
    // other key name tested parse fine. Do not rename this back to "userId".
    const { uid, title, body, data } = await req.json();

    if (!uid) {
      return json({ skipped: "no uid in payload" });
    }

    if (!RAW_SERVICE_ACCOUNT) {
      console.warn(
        "FIREBASE_SERVICE_ACCOUNT is not set — the in-app inbox still works, " +
          "but no background push will be delivered.",
      );
      return json({ skipped: "FIREBASE_SERVICE_ACCOUNT not configured" });
    }

    let sa: ServiceAccount;
    try {
      sa = JSON.parse(RAW_SERVICE_ACCOUNT);
    } catch (parseErr) {
      // Never log RAW_SERVICE_ACCOUNT itself — only the parser's complaint.
      console.error("FIREBASE_SERVICE_ACCOUNT is not valid JSON:", String(parseErr));
      return json({ error: `FIREBASE_SERVICE_ACCOUNT is not valid JSON: ${String(parseErr)}` }, 500);
    }
    const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

    // ── 1. Look up the recipient's device token ──────────────────────────────
    const { data: user, error } = await admin
      .from("blood_users")
      .select("fcmToken")
      .eq("uid", uid)
      .maybeSingle();

    if (error) {
      console.error(`Lookup failed for uid ${uid}:`, error.message);
      return json({ error: error.message }, 500);
    }
    if (!user) {
      console.log(`No profile row for uid: ${uid}`);
      return json({ skipped: "user not found" });
    }
    if (!user.fcmToken) {
      console.log(`No registered fcmToken for uid: ${uid}`);
      return json({ skipped: "no fcm token" });
    }

    // ── 2. Build the message ─────────────────────────────────────────────────
    // FCM data payloads must be flat string->string, so every value is
    // stringified — the same normalisation the old Cloud Function did.
    const stringifiedData: Record<string, string> = {};
    for (const [k, v] of Object.entries(data ?? {})) {
      stringifiedData[k] = String(v);
    }

    const message = {
      message: {
        token: user.fcmToken,
        notification: { title: title ?? "BloodLink", body: body ?? "" },
        data: stringifiedData,
        android: {
          priority: "HIGH",
          notification: { channel_id: "bloodlink_channel", sound: "default" },
        },
        apns: {
          payload: { aps: { sound: "default", badge: 1 } },
        },
      },
    };

    // ── 3. Dispatch ──────────────────────────────────────────────────────────
    const accessToken = await getAccessToken(sa);

    const fcmRes = await fetch(
      `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify(message),
      },
    );

    const fcmBody = await fcmRes.text();

    if (!fcmRes.ok) {
      console.error(`FCM rejected push to ${uid} (${fcmRes.status}): ${fcmBody}`);

      // A dead token means the app was uninstalled or the token rotated while
      // offline. Clearing it stops every future notification for this user from
      // making a doomed FCM round-trip.
      if (fcmRes.status === 404 || fcmBody.includes("UNREGISTERED")) {
        await admin.from("blood_users")
          .update({ fcmToken: null })
          .eq("uid", uid);
      }
      return json({ error: fcmBody }, 502);
    }

    console.log(`Dispatched push to uid ${uid}: ${fcmBody}`);
    return json({ ok: true });
  } catch (err) {
    console.error("send-push failed:", err);
    return json({ error: String(err) }, 500);
  }
});
