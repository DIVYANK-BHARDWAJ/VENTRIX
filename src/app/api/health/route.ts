import { NextResponse } from "next/server";
import { createAdminSupabaseClient } from "@/lib/supabase/admin";

export async function GET() {
  let dbReachable = false;
  try {
    const admin = createAdminSupabaseClient();
    const { data, error } = await admin
      .from("event_state")
      .select("id")
      .eq("id", 1)
      .maybeSingle();
    dbReachable = !error && data?.id === 1;
  } catch {
    dbReachable = false;
  }

  const commitSha =
    process.env.VERCEL_GIT_COMMIT_SHA?.slice(0, 7) ||
    process.env.NEXT_PUBLIC_COMMIT_SHA ||
    "local";

  return NextResponse.json(
    {
      status: dbReachable ? "ok" : "degraded",
      app: "VENTRIX",
      version: "1.0.0",
      commitSha,
      dbReachable,
      serverTimestamp: new Date().toISOString(),
    },
    {
      status: dbReachable ? 200 : 503,
      headers: {
        "Cache-Control": "no-store, max-age=0",
      },
    }
  );
}
