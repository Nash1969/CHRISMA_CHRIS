// Node 22 test for the FCM helpers (node --experimental-strip-types --test). Uses a throwaway RSA key and a fake fetch;
// nothing is sent to Google.
import { test } from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, createVerify } from "node:crypto";
import { buildMessage, signAssertion, sendOne } from "./fcm.ts";

const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const sa = {
  project_id: "demo-test",
  client_email: "push@demo-test.iam.gserviceaccount.com",
  private_key: privateKey.export({ type: "pkcs8", format: "pem" }).toString(),
};

test("assertion is a valid RS256 JWT for the FCM scope", async () => {
  const jwt = await signAssertion(sa, 1_800_000_000);
  const [h, c, s] = jwt.split(".");
  const v = createVerify("RSA-SHA256");
  v.update(`${h}.${c}`);
  assert.ok(v.verify(publicKey, Buffer.from(s, "base64url")));
  const claims = JSON.parse(Buffer.from(c, "base64url").toString());
  assert.equal(claims.scope, "https://www.googleapis.com/auth/firebase.messaging");
  assert.equal(claims.exp - claims.iat, 3600);
});

test("message carries only generic text, route and kind", () => {
  const m = buildMessage("tok", { notification_id: "n1", title: "New task from your Chris", body: "Open it to accept or decline.", route: "/tasks/1", kind: "task_received" });
  assert.deepEqual(Object.keys(m.message.data).sort(), ["kind", "notification_id", "route"]);
  assert.equal(m.message.android.notification.channel_id, "chrisma_game");
});

test("unregistered tokens are reported as invalid, server errors as retry", async () => {
  const item = { notification_id: "n", title: "t", body: "b", route: null, kind: "message" };
  const fake = (status: number, body: string) => (async () => new Response(body, { status })) as unknown as typeof fetch;
  assert.equal(await sendOne("p", "a", "t", item, fake(200, "{}")), "sent");
  assert.equal(await sendOne("p", "a", "t", item, fake(404, '{"error":{"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}')), "invalid_token");
  assert.equal(await sendOne("p", "a", "t", item, fake(503, "unavailable")), "retry");
});
