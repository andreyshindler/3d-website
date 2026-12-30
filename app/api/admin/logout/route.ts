import { redirectTo } from "@/lib/redirectTo";

const COOKIE_NAME = "admin_session";

export async function POST() {
  const response = redirectTo("/admin/login");
  response.cookies.delete(COOKIE_NAME);
  return response;
}
