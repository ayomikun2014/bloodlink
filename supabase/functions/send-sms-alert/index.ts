// ============================================================================
// supabase/functions/send-sms-alert
//
// Replaces the onBloodAlertCreated Cloud Function. Fired by the
// on_blood_alert_created trigger whenever a row lands in blood_alerts.
//
// Sends an emergency SMS to every recipient via the EbulkSMS JSON API.
// The payload shape, sender id, message wording and msgid generation are
// carried over unchanged from functions/index.js so delivery behaves exactly
// as it did before.
//
// NOTE: nothing in the Flutter app currently writes to blood_alerts — the old
// Cloud Function had no callers either. This is ported so the capability is
// ready; to use it, insert a row:
//
//   await supabase.from('blood_alerts').insert({
//     'condition':    'Emergency',
//     'hospitalName': 'Federal Medical Centre',
//     'address':      '12 Hospital Road, Ilorin',
//     'recipients':   ['2348012345678', '2348098765432'],
//   });
// ============================================================================

import { corsHeaders, json } from "../_shared/cors.ts";

const EBULKSMS_EMAIL = Deno.env.get("EBULKSMS_EMAIL") ?? "";
const EBULKSMS_API_KEY = Deno.env.get("EBULKSMS_API_KEY") ?? "";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const { condition, hospitalName, address, recipients } = await req.json();

    if (!condition || !hospitalName || !address) {
      console.error(
        "Missing critical alert fields (condition, hospitalName, or address). " +
          "Skipping SMS dispatch.",
      );
      return json({ skipped: "missing required fields" }, 400);
    }

    if (!Array.isArray(recipients) || recipients.length === 0) {
      console.log("No recipients specified. Skipping SMS dispatch.");
      return json({ skipped: "no recipients" });
    }

    if (!EBULKSMS_EMAIL || !EBULKSMS_API_KEY) {
      console.error(
        "EBULKSMS_EMAIL and/or EBULKSMS_API_KEY are not set. " +
          "Critical medical alert dispatch failed.",
      );
      return json({ error: "SMS credentials not configured" }, 500);
    }

    const messageText =
      `[${String(condition).toUpperCase()} ALERT] Urgent blood donor needed at ` +
      `${hospitalName}. Address: ${address}. Please help save a life.`;

    // EbulkSMS requires a unique msgid per recipient, max 30 chars.
    const gsm = recipients.map((phone: string) => ({
      msidn: phone,
      msgid: crypto.randomUUID().replace(/-/g, "").substring(0, 30),
    }));

    const payload = {
      SMS: {
        auth: { username: EBULKSMS_EMAIL, apikey: EBULKSMS_API_KEY },
        message: { sender: "BloodAlert", messagetext: messageText, flash: "0" },
        recipients: { gsm },
        dndsender: 1,
      },
    };

    console.log(`Dispatching emergency SMS alert to ${recipients.length} recipients...`);

    const res = await fetch("https://api.ebulksms.com/sendsms.json", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });

    const raw = await res.text();
    console.log("EbulkSMS response:", raw);

    if (!res.ok) {
      return json({ error: `EbulkSMS HTTP ${res.status}`, body: raw }, 502);
    }

    return json({ ok: true, sent: recipients.length, response: raw });
  } catch (err) {
    console.error("send-sms-alert failed:", err);
    return json({ error: String(err) }, 500);
  }
});
