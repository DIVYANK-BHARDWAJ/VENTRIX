import { NextResponse } from "next/server";
import { getBootstrapStatus } from "@/modules/staff/server/service";

export async function GET() {
  try {
    const status = await getBootstrapStatus();
    return NextResponse.json({
      needsSetup: !status.completed,
      secretConfigured: status.secretConfigured,
    });
  } catch {
    return NextResponse.json({ needsSetup: false, secretConfigured: false });
  }
}
