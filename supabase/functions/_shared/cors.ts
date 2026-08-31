// Shared CORS headers.
//
// The Flutter admin panel runs on the web, so any Edge Function it calls
// directly must answer the browser's preflight OPTIONS request. Functions that
// are only ever invoked by a database trigger (send-push, send-sms-alert) do
// not strictly need this, but they use it too so they can be curl-tested from
// a browser during setup.
export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
