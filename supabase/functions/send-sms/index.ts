// ============================================================================
// supabase/functions/send-sms
//
// Sends one of a fixed set of transactional SMS alerts via EbulkSMS. Replaces
// send-welcome-sms — that function fired at registration time and always sent
// the same "welcome" text; this one is invoked at three distinct moments in
// the donor/request lifecycle, each with its own template:
//
//   1. 'account_approved'  — admin approves/verifies a donor or staff account
//      (UserProvider.verifyUser). NOT sent at registration anymore — only
//      once an admin has actually reviewed and approved the account.
//   2. 'request_matched'   — a staff-raised request matches a donor and they
//      are notified to respond (MatchingProvider.notifyDonors).
//   3. 'donor_approved'    — staff approves a donor's commitment to a
//      specific request (RequestProvider.approveDonorResponse).
//
// Message text is built server-side from structured fields (not a free-text
// field from the client) so the content staff/donors receive can't be
// tampered with by whatever called this function.
// ============================================================================

import { corsHeaders, json } from "../_shared/cors.ts";

const EBULKSMS_EMAIL = Deno.env.get("EBULKSMS_EMAIL") ?? "";
const EBULKSMS_API_KEY = Deno.env.get("EBULKSMS_API_KEY") ?? "";

type SmsType = "account_approved" | "request_matched" | "donor_approved";

function buildMessage(
  type: SmsType,
  fullName: string,
  hospital: string,
  bloodGroup: string,
): string | null {
  const name = fullName ? fullName.split(" ")[0] : "there";
  switch (type) {
    case "account_approved":
      return `Hi ${name}, your BloodLink account has been approved and verified by the admin. You're all set — thank you for joining BloodLink.`;
    case "request_matched":
      return `Hi ${name}, a blood request matching your group${bloodGroup ? ` (${bloodGroup})` : ""} needs help at ${hospital || "a nearby hospital"}. Open BloodLink to respond if you can help.`;
    case "donor_approved":
      return `Hi ${name}, your offer to donate for the request at ${hospital || "the hospital"} has been approved. Please proceed there when ready.`;
    default:
      return null;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const { type, phone, fullName, hospital, bloodGroup } = await req.json();

    if (!phone) {
      return json({ skipped: "no phone in payload" }, 400);
    }

    const messageText = buildMessage(type as SmsType, fullName ?? "", hospital ?? "", bloodGroup ?? "");
    if (!messageText) {
      return json({ skipped: `unknown sms type: ${type}` }, 400);
    }

    if (!EBULKSMS_EMAIL || !EBULKSMS_API_KEY) {
      console.error(
        "EBULKSMS_EMAIL and/or EBULKSMS_API_KEY are not set. SMS dispatch skipped.",
      );
      return json({ skipped: "SMS credentials not configured" });
    }

    const payload = {
      SMS: {
        auth: { username: EBULKSMS_EMAIL, apikey: EBULKSMS_API_KEY },
        message: { sender: "BloodLink", messagetext: messageText, flash: "0" },
        recipients: {
          gsm: [{
            msidn: phone,
            msgid: crypto.randomUUID().replace(/-/g, "").substring(0, 30),
          }],
        },
        dndsender: 1,
      },
    };

    const res = await fetch("https://api.ebulksms.com/sendsms.json", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });

    const raw = await res.text();
    console.log(`SMS (${type}) to ${phone}:`, raw);

    if (!res.ok) {
      return json({ error: `EbulkSMS HTTP ${res.status}`, body: raw }, 502);
    }

    return json({ ok: true, response: raw });
  } catch (err) {
    console.error("send-sms failed:", err);
    return json({ error: String(err) }, 500);
  }
});
