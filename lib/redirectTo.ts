import { NextResponse } from "next/server";

/**
 * 303 redirect with a relative Location. Behind a reverse proxy, request.url
 * holds the internal address (localhost), so an absolute URL built from it
 * would send the browser to the wrong host.
 */
export function redirectTo(path: string): NextResponse {
  return new NextResponse(null, { status: 303, headers: { Location: path } });
}
