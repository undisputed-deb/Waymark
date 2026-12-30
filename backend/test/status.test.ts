import assert from "node:assert/strict";
import { afterEach, test } from "node:test";
import worker from "../src/index.ts";
import { mapAlerts, mapElevators, parseLines } from "../src/status.ts";

const realFetch = globalThis.fetch;
afterEach(() => void (globalThis.fetch = realFetch));
// Feeds by URL substring; a missing one answers 500. Nothing reaches the live service.
const stub = (feeds: Record<string, unknown>) => {
  globalThis.fetch = (async (url: string) => {
    const key = Object.keys(feeds).find((k) => String(url).includes(k));
    return key ? Response.json(feeds[key]) : new Response("no", { status: 500 });
  }) as typeof fetch;
};
const call = async (query: string) => {
  const res = await worker.fetch(new Request(`http://localhost/status${query}`), {});
  return { status: res.status, body: (await res.json()) as any };
};

const alert = (route: string, textValue: string, active_period?: object[]) => ({
  alert: {
    active_period,
    informed_entity: [{ route_id: route }, { stop_id: "x" }],
    header_text: {
      translation: [
        { language: "en-html", text: "<p>no</p>" },
        { language: "en", text: textValue },
      ],
    },
  },
});
const outage = (equipment: string, extra: object = {}) => ({
  station: "Euclid Av", trainno: "A/C", equipment, equipmenttype: "EL", serving: "street",
  ADA: "Y", isupcomingoutage: "N", estimatedreturntoservice: "12/30/2026 02:00:00 AM", ...extra,
});

test("validates lines", async () => {
  assert.deepEqual(parseLines("g,M15+,G"), ["G", "M15+"]);
  for (const bad of [null, "", "1,", "a b", "123456789", "1,2,3,4,5,6,7,8,9,10,11"]) {
    assert.equal(parseLines(bad), null, String(bad));
  }
  assert.equal((await call("")).status, 400);
});

test("keeps only active, matching, unique alerts, at most 20", () => {
  const entity = [
    alert("G", "now\nhere"),
    alert("G", "now here"),
    alert("G", "over", [{ start: 1, end: 50 }]),
    alert("G", "later", [{ start: 200 }]),
    alert("A", "other line"),
    null, { alert: {} }, { alert: { informed_entity: "bad", header_text: 3 } },
  ];
  assert.deepEqual(mapAlerts([{ entity }, null], ["G"], 100_000), [{ line: "G", text: "now here" }]);
  const many = Array.from({ length: 30 }, (_, i) => alert("G", `n${i}`));
  assert.equal(mapAlerts([{ entity: many }], ["G"], 0).length, 20);
});

test("keeps only current ADA elevator outages", () => {
  const feed = [
    outage("EL1"), outage("EL1"), outage("EL2", { estimatedreturntoservice: "" }),
    outage("ES3", { equipmenttype: "ES" }), outage("EL4", { ADA: "N" }),
    outage("EL5", { isupcomingoutage: "Y" }), null, 7,
  ];
  assert.deepEqual(mapElevators(feed).map((e: any) => [e.equipment, e.estimatedReturn]), [
    ["EL1", "12/30/2026 02:00:00 AM"],
    ["EL2", null],
  ]);
});

test("one failed feed keeps the rest; all failed is 503", async () => {
  stub({ "bus-alerts": { entity: [alert("M50", "detour")] }, "subway-alerts": "bad shape" });
  assert.deepEqual(await call("?lines=M50"), {
    status: 200,
    body: { alerts: [{ line: "M50", text: "detour" }], elevators: [] },
  });
  stub({ nyct_ene: [outage("EL1")] });
  assert.equal((await call("?lines=G")).body.elevators.length, 1);
  stub({});
  assert.equal((await call("?lines=G")).status, 503);
});
