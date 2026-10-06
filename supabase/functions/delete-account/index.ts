// delete-account: deletes the caller's account. Their pictures go first,
// through the Storage API (deleting storage.objects rows from SQL would leave
// the files behind for good), then the auth user, which cascades to the
// profile, pets, petting state and weekly XP.
//
// POST with the user's access token (the app's SDK sends it):
//   200 {"deleted": true}
//   401 {"error": "not_authenticated"}   no valid session
//   500 {"error": "pictures_remaining"}  a picture couldn't be removed; the
//                                        account stays, so it can be retried
// Runs with the service role, which only this function holds.
import { createClient } from "jsr:@supabase/supabase-js@2";

const BUCKET = "pets";
/** The most objects one Storage list returns. */
const PAGE = 1000;

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/** Removes every picture under `pets/<folder>/`, a page at a time. */
async function removeFolder(folder: string): Promise<void> {
  const bucket = admin.storage.from(BUCKET);
  // Always list from the start: removed pictures drop out of the list.
  for (;;) {
    const { data, error } = await bucket.list(folder, { limit: PAGE });
    if (error) throw error;
    // Entries without an id are subfolders; the bucket's policies never
    // allowed any, and there's nothing to remove for them.
    const names = data.filter((o) => o.id !== null).map((o) => `${folder}/${o.name}`);
    if (names.length === 0) return;
    const { error: removeError } = await bucket.remove(names);
    if (removeError) throw removeError;
  }
}

/** The user's folder, plus its uppercase spelling, which the bucket's first
 * policy let through (Swift's uuidString). */
async function removePictures(uid: string): Promise<void> {
  for (const folder of new Set([uid.toLowerCase(), uid.toUpperCase()])) {
    await removeFolder(folder);
  }
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return reply(405, { error: "method_not_allowed" });
  }

  // Who is asking: Auth checks the token and that its session still exists.
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  const { data: { user }, error: authError } = await admin.auth.getUser(token);
  if (authError || !user) {
    return reply(401, { error: "not_authenticated" });
  }

  try {
    await removePictures(user.id);
  } catch (error) {
    console.error("delete-account: removing pictures failed", user.id, error);
    return reply(500, { error: "pictures_remaining" });
  }

  const { error: deleteError } = await admin.auth.admin.deleteUser(user.id);
  if (deleteError) {
    console.error("delete-account: deleting the user failed", user.id, deleteError);
    return reply(500, { error: "server_error" });
  }

  // An upload already on its way when the folder was emptied could have
  // landed since; with the pets gone, no new one can.
  try {
    await removePictures(user.id);
  } catch (error) {
    console.error("delete-account: final sweep failed", user.id, error);
  }

  return reply(200, { deleted: true });
});
