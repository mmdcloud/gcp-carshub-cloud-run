import { NextResponse } from "next/server";

export const dynamic = "force-dynamic";

/** Returns runtime backend/CDN URLs configured via container environment variables. */
export async function GET() {
  return NextResponse.json({
    BASE_URL: process.env.BASE_URL || "",
    CDN_URL: process.env.CDN_URL || "",
  });
}
