// send-push: drains the notification queue to FCM. Invoked every minute by pg_cron + pg_net (see supabase/deploy/schedule_push.sql).
// Secrets (set with `supabase secrets set`, never committed): FIREBASE_SERVICE_ACCOUNT (JSON), PUSH_DISPATCH_SECRET.
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are injected by the Edge runtime.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { getAccessToken, sendOne, type PushItem, type ServiceAccount } from "../_shared/fcm.ts";

Deno.serve(async (req) => {
  const secret = Deno.env.get("PUSH_DISPATCH_SECRET");
  if (!secret || req.headers.get("x-dispatch-secret") !== secret) {
    return new Response("forbidden", { status: 403 });
  }
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const saRaw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  const { data: batch, error } = await admin.rpc("claim_push_batch", { p_limit: 200 });
  if (error) return Response.json({ error: error.message }, { status: 500 });
  if (!batch?.length) return Response.json({ claimed: 0 });

  if (!saRaw) {
    // Firebase not configured yet: keep everything in the in-app inbox and stop retrying pushes.
    for (const n of batch) await admin.rpc("complete_push", { p_notification: n.notification_id, p_status: "skipped" });
    return Response.json({ claimed: batch.length, skipped: batch.length, reason: "firebase_not_configured" });
  }
  const sa = JSON.parse(saRaw) as ServiceAccount;
  const token = await getAccessToken(sa);
  let sent = 0, failed = 0, skipped = 0;
  for (const n of batch as (PushItem & { tokens: string[] })[]) {
    if (!n.tokens?.length) {
      skipped++;
      await admin.rpc("complete_push", { p_notification: n.notification_id, p_status: "skipped" });
      continue;
    }
    const invalid: string[] = [];
    let anySent = false, anyRetry = false;
    for (const t of n.tokens) {
      const r = await sendOne(sa.project_id, token, t, n);
      if (r === "sent") anySent = true;
      else if (r === "invalid_token") invalid.push(t);
      else anyRetry = true;
    }
    const status = anySent ? "sent" : anyRetry ? "failed" : "skipped";
    if (status === "sent") sent++; else if (status === "failed") failed++; else skipped++;
    await admin.rpc("complete_push", { p_notification: n.notification_id, p_status: status, p_invalid_tokens: invalid });
  }
  return Response.json({ claimed: batch.length, sent, failed, skipped });
});
