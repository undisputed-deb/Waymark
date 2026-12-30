import { mapPlan } from "./map.ts";
import { parseLines, status } from "./status.ts";

type Limiter = { limit(options: { key: string }): Promise<{ success: boolean }> };
export interface Env {
  CONTACT?: string;
  LIMITER?: Limiter;
  GLOBAL_LIMITER?: Limiter;
}
const LOCAL_HOSTS = ["localhost", "127.0.0.1", "[::1]"];

const UPSTREAM = "https://api.transitous.org/api/v5/plan";
const TIMEOUT_MS = 10_000;
const CACHE_SECONDS = 30;
const COORD = /^(-?\d{1,3}(?:\.\d{1,15})?),(-?\d{1,3}(?:\.\d{1,15})?)$/;
const TIME = /^\d{4}-\d\d-\d\dT\d\d:\d\d(:\d\d(\.\d+)?)?(Z|[+-]\d\d:\d\d)$/;

const json = (body: unknown, status = 200) => Response.json(body, { status });
const fail = (status: number, code: string, message: string) => json({ error: { code, message } }, status);

/** An IPv6 client usually holds a whole /64, so limit by that prefix. IPv4 stays as is. */
export function clientKey(ip: string): string {
  if (!ip.includes(":") || ip.includes(".")) return ip;
  const [head = "", tail] = ip.toLowerCase().split("::");
  const left = head ? head.split(":") : [];
  const right = tail ? tail.split(":") : [];
  const zeros = tail === undefined ? [] : Array<string>(Math.max(0, 8 - left.length - right.length)).fill("0");
  const groups = [...left, ...zeros, ...right].slice(0, 4).map((g) => g.replace(/^0+(?=.)/, ""));
  return `${groups.join(":")}::/64`;
}

/** "lat,lon" rounded to ~1 m (also helps cache hits), or null if invalid. */
function coordinate(value: string | null): string | null {
  const match = value?.match(COORD);
  if (!match) return null;
  const lat = Number(match[1]);
  const lon = Number(match[2]);
  if (Math.abs(lat) > 90 || Math.abs(lon) > 180) return null;
  return `${lat.toFixed(5)},${lon.toFixed(5)}`;
}

async function plan(params: URLSearchParams, contact: string): Promise<Response> {
  const from = coordinate(params.get("from"));
  const to = coordinate(params.get("to"));
  if (!from || !to) return fail(400, "invalid_request", "from and to must be 'lat,lon' in range.");

  const url = new URL(UPSTREAM);
  url.searchParams.set("fromPlace", from);
  url.searchParams.set("toPlace", to);
  url.searchParams.set("directModes", "WALK,BIKE,RENTAL");

  const time = params.get("time");
  if (time !== null) {
    const date = TIME.test(time) ? Date.parse(time) : NaN;
    if (Number.isNaN(date)) {
      return fail(400, "invalid_request", "time must be ISO 8601 with a zone, e.g. 2026-01-31T14:30:00Z.");
    }
    url.searchParams.set("time", new Date(date - (date % 60_000)).toISOString());
  }

  let body: unknown;
  try {
    const upstream = await fetch(url, {
      headers: { "User-Agent": `Legwise/0.1 (${contact})`, Accept: "application/json" },
      signal: AbortSignal.timeout(TIMEOUT_MS),
      // Cloudflare-only option; only successful answers are cached.
      cf: { cacheEverything: true, cacheTtlByStatus: { "200-299": CACHE_SECONDS, "300-599": 0 } },
    } as RequestInit);
    if (!upstream.ok) {
      console.error("upstream status", upstream.status);
      return upstream.status === 429
        ? fail(503, "upstream_busy", "The trip planner is busy. Try again shortly.")
        : fail(502, "upstream_error", "The trip planner could not answer.");
    }
    body = await upstream.json(); // the timeout also covers reading the body
  } catch (error) {
    const timedOut = error instanceof Error && error.name === "TimeoutError";
    console.error("upstream failed", timedOut ? "timeout" : "network or bad JSON");
    return timedOut
      ? fail(504, "upstream_timeout", "The trip planner took too long.")
      : fail(502, "upstream_error", "The trip planner could not answer.");
  }

  const result = mapPlan(body);
  return result ? json(result) : fail(502, "upstream_error", "The trip planner sent an unreadable answer.");
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    try {
      const { hostname, pathname, searchParams } = new URL(request.url);
      if (request.method !== "GET") return fail(405, "method_not_allowed", "Only GET is supported.");
      // Transitous requires an email address or website URL in the User-Agent.
      const contact = env.CONTACT?.trim() ?? "";
      const configured = /@|^https?:\/\//.test(contact);
      if (pathname === "/health") return json({ ok: true, planConfigured: configured });
      if (pathname !== "/plan" && pathname !== "/status") return fail(404, "not_found", "Unknown path.");
      // A deployed Worker without its limiters stays closed; only local dev may run without them.
      if (!(env.LIMITER && env.GLOBAL_LIMITER) && !LOCAL_HOSTS.includes(hostname)) {
        return fail(503, "not_configured", "The server has no rate limiter set.");
      }
      const key = clientKey(request.headers.get("CF-Connecting-IP") ?? "local");
      // Per client first, so one blocked client can't use up the shared allowance.
      const limited =
        (env.LIMITER && !(await env.LIMITER.limit({ key })).success) ||
        (env.GLOBAL_LIMITER && !(await env.GLOBAL_LIMITER.limit({ key: "global" })).success);
      if (limited) return fail(429, "rate_limited", "Too many requests. Wait a minute.");
      if (pathname === "/status") {
        const lines = parseLines(searchParams.get("lines"));
        if (!lines) return fail(400, "invalid_request", "lines must be 1 to 10 line names, e.g. 1,M50,G.");
        const result = await status(lines);
        return result ? json(result) : fail(503, "upstream_error", "MTA service status is unavailable.");
      }
      if (!configured) return fail(503, "not_configured", "The server has no contact set.");
      return await plan(searchParams, contact);
    } catch (error) {
      console.error("unhandled", error instanceof Error ? error.message : "unknown");
      return fail(500, "internal", "Something went wrong.");
    }
  },
};
