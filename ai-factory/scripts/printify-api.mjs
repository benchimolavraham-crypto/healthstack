// Thin Printify REST client (https://developers.printify.com). Uses a personal access token,
// which (unlike Etsy's login tokens) doesn't expire every hour.
import { die } from "./lib.mjs";

const BASE = "https://api.printify.com/v1";

export async function printify(method, pathname, body) {
  const token = process.env.PRINTIFY_TOKEN || die("PRINTIFY_TOKEN is not set (put it in ai-factory/.env)");
  for (let attempt = 0; attempt < 4; attempt++) {
    const res = await fetch(BASE + pathname, {
      method,
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json", "User-Agent": "ai-factory/1.0" },
      body: body ? JSON.stringify(body) : undefined,
    });
    if (res.status === 429 || res.status >= 500) {
      await new Promise((r) => setTimeout(r, 2000 * 2 ** attempt));
      continue;
    }
    const text = await res.text();
    const data = text ? JSON.parse(text) : {};
    if (!res.ok) throw new Error(`Printify ${method} ${pathname} → ${res.status}: ${text.slice(0, 400)}`);
    return data;
  }
  throw new Error(`Printify ${method} ${pathname}: still failing after retries`);
}
