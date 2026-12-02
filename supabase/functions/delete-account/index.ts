import { createClient } from "npm:@supabase/supabase-js@2.49.1";

function json(body: Record<string, unknown>, status: number) {
  return Response.json(body, { status });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return json({ error: "Method not allowed" }, 405);
  }

  const token = request.headers.get("Authorization")?.match(/^Bearer (\S+)$/i)?.[1];
  if (!token) return json({ error: "Authorization required" }, 401);

  try {
    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { autoRefreshToken: false, persistSession: false } },
    );
    const { data: { user }, error } = await admin.auth.getUser(token);
    if (error || !user) return json({ error: "Session expired" }, 401);

    const { confirmation } = await request.json().catch(() => ({}));
    if (confirmation !== "ELIMINAR") {
      return json({ error: "Confirmation required" }, 400);
    }

    // Re-query the first page after removal. A failed request is safe to retry.
    for (let batch = 0; batch < 50; batch++) {
      const { data: objects, error: listError } = await admin.rpc(
        "rivalfit_account_objects",
        { p_user_id: user.id },
      );
      if (listError) throw listError;
      if (!objects?.length) {
        const { error: deleteError } = await admin.rpc(
          "rivalfit_delete_account",
          { p_user_id: user.id },
        );
        if (deleteError) throw deleteError;
        return json({ deleted: true }, 200);
      }

      const byBucket = new Map<string, string[]>();
      for (const { bucket, name } of objects as { bucket: string; name: string }[]) {
        const names = byBucket.get(bucket) ?? [];
        names.push(name);
        byBucket.set(bucket, names);
      }
      for (const [bucket, files] of byBucket) {
        const { error: storageError } = await admin.storage
          .from(bucket).remove(files);
        if (storageError) throw storageError;
      }
    }
    return json({ error: "Account cleanup incomplete. Retry." }, 503);
  } catch (error) {
    console.error("Account deletion failed", error);
    return json({ error: "Account deletion failed" }, 500);
  }
});
