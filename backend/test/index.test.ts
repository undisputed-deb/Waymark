import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { afterEach, test } from "node:test";
import worker, { clientKey, type Env } from "../src/index.ts";
import { mapPlan, polylineMeters } from "../src/map.ts";

const fixture = readFileSync(new URL("./fixture.json", import.meta.url), "utf8");
const realFetch = globalThis.fetch;
// Every test replaces fetch: nothing here may reach the live service.
const stub = (impl: (url: URL, init?: RequestInit) => Promise<Response>) => {
  globalThis.fetch = impl as typeof fetch;
};
afterEach(() => void (globalThis.fetch = realFetch));
stub(async () => assert.fail("unexpected upstream call"));

const env: Env = { CONTACT: "https://example.invalid" };
const call = async (path: string, e: Env = env, method = "GET") => {
  const res = await worker.fetch(new Request(`http://localhost${path}`, { method }), e);
  return { status: res.status, body: (await res.json()) as any };
};
const PLAN = "/plan?from=42.3601,-71.0589&to=42.3736,-71.1097";

test("health, unknown path, method", async () => {
  assert.deepEqual((await call("/health", {})).body, { ok: true, planConfigured: false });
  assert.equal((await call("/nope")).status, 404);
  assert.equal((await call("/plan", env, "POST")).status, 405);
});

test("no contact or placeholder means no upstream call", async () => {
  stub(async () => assert.fail("called upstream"));
  for (const CONTACT of [undefined, "", "replace-me"]) {
    assert.equal((await call(PLAN, { CONTACT })).body.error.code, "not_configured");
  }
});

test("rejects bad input", async () => {
  stub(async () => assert.fail("called upstream"));
  const bad = [
    "/plan", "/plan?from=1,2", "/plan?from=91,0&to=1,1", "/plan?from=1,181&to=1,1", "/plan?from=a,b&to=1,1",
    "/plan?from=1,1,1&to=1,1", `${PLAN}&time=tomorrow`, `${PLAN}&time=2026-01-15T14:00:00`,
    `${PLAN}&time=2026-13-15T14:00:00Z`,
  ];
  for (const path of bad) assert.equal((await call(path)).status, 400, path);
});

test("maps the fixture and sends a safe upstream request", async () => {
  stub(async (url, init) => {
    assert.equal(url.origin + url.pathname, "https://api.transitous.org/api/v5/plan");
    assert.equal(url.searchParams.get("fromPlace"), "42.36010,-71.05890");
    assert.equal(url.searchParams.get("time"), "2026-01-15T14:00:00.000Z");
    assert.match(new Headers(init?.headers).get("User-Agent") ?? "", /^Legwise\/0\.1 \(https:/);
    assert.ok(init?.signal);
    return new Response(fixture);
  });
  const { status, body } = await call(`${PLAN}&time=2026-01-15T09:00:42-05:00`);
  assert.equal(status, 200);
  assert.equal(body.itineraries.length, 2);
  const [scooter, subway] = body.itineraries.map((i: any) => i.legs[0]);
  assert.equal(scooter.mode, "scooter");
  assert.equal(scooter.lineName, "Test Scooters");
  assert.equal(scooter.distanceMeters, 4400);
  assert.equal(scooter.geometry, null);
  assert.equal(subway.mode, "subway");
  assert.equal(subway.color, "#DA291C");
  assert.equal(subway.realtime, true);
  assert.equal(subway.stops[0].name, "B");
  assert.equal(subway.from.scheduledDeparture, "2026-01-15T13:59:00Z");
  assert.equal(body.itineraries[1].startTime, "2026-01-15T14:00:00Z");
  assert.equal(body.itineraries[1].fare, null);
  // No `distance` upstream: measured from the geometry.
  assert.ok(subway.distanceMeters > 0);
});

test("polyline length", () => {
  // Google's documented example, precision 5: three points, about 789 km.
  const meters = polylineMeters({ points: "_p~iF~ps|U_ulLnnqC_mqNvxq`@", precision: 5 });
  assert.ok(meters! > 780_000 && meters! < 800_000, String(meters));
  for (const points of ["", "!!!!", "~~~~~~~~~~~~", "_p~iF"]) assert.equal(polylineMeters({ points, precision: 6 }), null);
});

test("malformed data never throws", () => {
  for (const body of [null, 1, "x", [], {}, { itineraries: 1 }, { itineraries: [null, { legs: [{}] }] }]) {
    assert.equal(mapPlan(body), null);
  }
  assert.deepEqual(mapPlan({ itineraries: [] })!.itineraries, []);
  // One broken leg drops its whole trip, not the others.
  const data = JSON.parse(fixture);
  data.itineraries[0].legs.push({ mode: "WALK" });
  assert.equal(mapPlan(data)!.itineraries.length, 1);
});

test("upstream failures become clean errors", async () => {
  const cases: [() => Promise<Response>, number, string][] = [
    [async () => new Response("secret stack", { status: 500 }), 502, "upstream_error"],
    [async () => new Response("", { status: 429 }), 503, "upstream_busy"],
    [async () => new Response("<html>"), 502, "upstream_error"],
    [async () => new Response("{}"), 502, "upstream_error"],
    [async () => Promise.reject(new TypeError("dns secret")), 502, "upstream_error"],
    [async () => Promise.reject(new DOMException("t", "TimeoutError")), 504, "upstream_timeout"],
  ];
  for (const [impl, status, code] of cases) {
    stub(impl);
    const res = await call(PLAN);
    assert.equal(res.status, status);
    assert.equal(res.body.error.code, code);
    assert.doesNotMatch(JSON.stringify(res.body), /secret/);
  }
});

test("rate limit", async () => {
  const res = await call(PLAN, { ...env, LIMITER: { limit: async () => ({ success: false }) } });
  assert.equal(res.status, 429);
});

test("rental bikes and intercity rail keep their own modes", () => {
  const data = JSON.parse(fixture);
  const base = data.itineraries[0];
  const modes = (legs: object[]) =>
    mapPlan({ itineraries: legs.map((extra) => ({ ...base, legs: [{ ...base.legs[0], ...extra }] })) })!
      .itineraries.map((i) => i.legs[0]!.mode);
  assert.deepEqual(
    modes([
      { mode: "RENTAL", rental: { formFactor: "BICYCLE" } }, { mode: "BIKE" }, { mode: "HIGHSPEED_RAIL" },
      { mode: "LONG_DISTANCE" }, { mode: "NIGHT_RAIL" }, { mode: "REGIONAL_RAIL" },
    ]),
    ["bikeshare", "bike", "intercity", "intercity", "intercity", "train"],
  );
});

test("IPv6 clients are limited by /64", () => {
  assert.equal(clientKey("203.0.113.7"), "203.0.113.7");
  assert.equal(clientKey("2001:db8:1:2:aaaa::1"), clientKey("2001:0DB8:0001:0002:bbbb:cccc:dddd:eeee"));
  assert.notEqual(clientKey("2001:db8:1:2::1"), clientKey("2001:db8:1:3::1"));
  assert.equal(clientKey("2001:db8::1"), "2001:db8:0:0::/64");
});

test("global cap, and closed without limiters outside local dev", async () => {
  stub(async () => assert.fail("called upstream"));
  const open = { limit: async () => ({ success: true }) };
  let globalKey = "";
  const full = { limit: async ({ key }: { key: string }) => ((globalKey = key), { success: false }) };
  assert.equal((await call(PLAN, { ...env, LIMITER: open, GLOBAL_LIMITER: full })).status, 429);
  assert.equal(globalKey, "global");
  for (const limiters of [{}, { LIMITER: open }, { GLOBAL_LIMITER: open }]) {
    const res = await worker.fetch(new Request(`https://api.example.invalid${PLAN}`), { ...env, ...limiters });
    assert.equal(res.status, 503);
  }
});
