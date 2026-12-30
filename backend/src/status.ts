const BASE = "https://api-endpoint.mta.info/Dataservice/mtagtfsfeeds/";
const FEEDS = ["camsys%2Fsubway-alerts.json", "camsys%2Fbus-alerts.json", "nyct%2Fnyct_ene.json"];
const TIMEOUT_MS = 10_000;
const CACHE_SECONDS = 60;
const MAX_ALERTS = 20;
const LINE = /^[A-Za-z0-9+-]{1,8}$/;

/** "1,M50,G" -> unique upper-case ids, or null if invalid. */
export function parseLines(value: string | null): string[] | null {
  const lines = value?.split(",") ?? [];
  if (!lines.length || lines.length > 10 || !lines.every((l) => LINE.test(l))) return null;
  return [...new Set(lines.map((l) => l.toUpperCase()))];
}

const list = (value: unknown): any[] => (Array.isArray(value) ? value : []);
const text = (value: unknown) => (typeof value === "string" ? value.replace(/\s+/g, " ").trim() : "");

/** No periods means always active. Times are Unix seconds; a missing end is open. */
function active(periods: unknown, now: number): boolean {
  const all = list(periods);
  return !all.length || all.some((p) => Number(p?.start ?? 0) <= now && (!p?.end || now < Number(p.end)));
}

export function mapAlerts(feeds: unknown[], lines: string[], nowMs: number) {
  const found = new Map<string, { line: string; text: string }>();
  for (const feed of feeds) {
    for (const entity of list((feed as any)?.entity)) {
      const alert = entity?.alert;
      if (!alert || !active(alert.active_period, nowMs / 1000)) continue;
      const header = text(list(alert.header_text?.translation).find((t) => t?.language === "en")?.text);
      if (!header) continue;
      for (const informed of list(alert.informed_entity)) {
        const line = text(informed?.route_id).toUpperCase();
        if (lines.includes(line)) found.set(`${line}\n${header}`, { line, text: header });
      }
    }
  }
  return [...found.values()].slice(0, MAX_ALERTS);
}

export function mapElevators(feed: unknown) {
  const found = new Map<string, object>();
  for (const e of list(feed)) {
    if (e?.equipmenttype !== "EL" || e.ADA !== "Y" || e.isupcomingoutage !== "N") continue;
    const station = text(e.station);
    const equipment = text(e.equipment);
    if (!station || !equipment) continue;
    found.set(equipment, {
      station,
      lines: text(e.trainno),
      equipment,
      serving: text(e.serving),
      estimatedReturn: text(e.estimatedreturntoservice) || null,
    });
  }
  return [...found.values()];
}

/** Parsed feed, or null if it failed or has the wrong shape. */
async function load(path: string): Promise<unknown> {
  try {
    const response = await fetch(BASE + path, {
      signal: AbortSignal.timeout(TIMEOUT_MS),
      cf: { cacheEverything: true, cacheTtlByStatus: { "200-299": CACHE_SECONDS, "300-599": 0 } },
    } as RequestInit);
    if (!response.ok) throw new Error(`status ${response.status}`);
    const body: any = await response.json();
    if (!Array.isArray(path.includes("alerts") ? body?.entity : body)) throw new Error("unexpected shape");
    return body;
  } catch (error) {
    console.error("MTA feed failed", path, error instanceof Error ? error.message : "unknown");
    return null;
  }
}

/** Null only when every feed failed. */
export async function status(lines: string[]) {
  const [subway, bus, elevators] = await Promise.all(FEEDS.map(load));
  if (!subway && !bus && !elevators) return null;
  return { alerts: mapAlerts([subway, bus], lines, Date.now()), elevators: mapElevators(elevators) };
}
