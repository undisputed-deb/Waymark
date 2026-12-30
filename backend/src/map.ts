// MOTIS plan response -> the app's shape. Treats all input as untrusted.

type Obj = Record<string, unknown>;

const obj = (v: unknown): Obj | null => (typeof v === "object" && v !== null && !Array.isArray(v) ? (v as Obj) : null);
const list = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);
const str = (v: unknown): string | null => (typeof v === "string" && v !== "" ? v : null);
const num = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);
/** Whole-second UTC, so Swift's .iso8601 decoding strategy can read it. */
const time = (v: unknown): string | null => {
  const t = typeof v === "string" ? Date.parse(v) : NaN;
  return Number.isNaN(t) ? null : new Date(t).toISOString().replace(/\.\d{3}Z$/, "Z");
};
const color = (v: unknown): string | null => {
  const hex = typeof v === "string" ? v.replace(/^#/, "") : "";
  return /^[0-9a-f]{6}$/i.test(hex) ? `#${hex.toUpperCase()}` : null;
};

const MODES: Record<string, string> = {
  WALK: "walk", BIKE: "bike", CAR: "car", BUS: "bus", COACH: "bus", SUBWAY: "subway", TRAM: "tram", FERRY: "ferry",
  RAIL: "train", HIGHSPEED_RAIL: "intercity", LONG_DISTANCE: "intercity", NIGHT_RAIL: "intercity", REGIONAL_RAIL: "train",
  REGIONAL_FAST_RAIL: "train", SUBURBAN: "train", METRO: "train",
};

function mode(leg: Obj): string {
  if (leg.mode === "RENTAL") {
    const factor = String(obj(leg.rental)?.formFactor);
    if (factor.startsWith("SCOOTER")) return "scooter";
    // Not "bike": a rental may be an e-bike, so it can't count as zero CO2 or free.
    if (factor.endsWith("BICYCLE")) return "bikeshare";
    return "other";
  }
  return MODES[String(leg.mode)] ?? "other";
}

function stop(value: unknown) {
  const p = obj(value);
  const lat = num(p?.lat);
  const lon = num(p?.lon);
  if (!p || lat === null || lon === null || Math.abs(lat) > 90 || Math.abs(lon) > 180) return null;
  return {
    id: str(p.stopId),
    name: str(p.name) ?? "",
    lat,
    lon,
    track: str(p.track) ?? str(p.scheduledTrack),
    scheduledArrival: time(p.scheduledArrival),
    arrival: time(p.arrival),
    scheduledDeparture: time(p.scheduledDeparture),
    departure: time(p.departure),
    cancelled: p.cancelled === true,
  };
}

function geometry(value: unknown) {
  const g = obj(value);
  const points = str(g?.points);
  const precision = num(g?.precision);
  return points && precision !== null && Number.isInteger(precision) && precision >= 5 && precision <= 7
    ? { points, precision }
    : null;
}

/** Length of an encoded polyline (Google format) in meters, or null if unreadable. */
export function polylineMeters({ points, precision }: { points: string; precision: number }): number | null {
  const scale = 10 ** precision;
  let index = 0;
  const next = (): number => {
    let result = 0;
    let shift = 0;
    let byte: number;
    do {
      byte = points.charCodeAt(index++) - 63;
      if (!(byte >= 0 && byte < 64) || shift > 30) return NaN;
      result += (byte & 31) * 2 ** shift;
      shift += 5;
    } while (byte >= 32);
    return result % 2 ? -(result + 1) / 2 : result / 2;
  };
  const coords: [number, number][] = [];
  let lat = 0;
  let lon = 0;
  while (index < points.length) {
    lat += next();
    lon += next();
    if (!(Math.abs(lat / scale) <= 90 && Math.abs(lon / scale) <= 180)) return null;
    coords.push([lat / scale, lon / scale]);
  }
  return coords.length > 1 ? pathMeters(coords) : null;
}

function pathMeters(coords: [number, number][]): number {
  const rad = Math.PI / 180;
  let total = 0;
  for (let i = 1; i < coords.length; i++) {
    const [aLat, aLon] = coords[i - 1]!;
    const [bLat, bLon] = coords[i]!;
    const h =
      Math.sin(((bLat - aLat) * rad) / 2) ** 2 +
      Math.cos(aLat * rad) * Math.cos(bLat * rad) * Math.sin(((bLon - aLon) * rad) / 2) ** 2;
    total += 2 * 6_371_000 * Math.asin(Math.min(1, Math.sqrt(h)));
  }
  return total;
}

function leg(value: unknown) {
  const l = obj(value);
  if (!l) return null;
  const from = stop(l.from);
  const to = stop(l.to);
  const startTime = time(l.startTime);
  const endTime = time(l.endTime);
  if (!from || !to || !startTime || !endTime) return null;
  const stops = list(l.intermediateStops).map(stop).filter((s) => s !== null);
  const shape = geometry(l.legGeometry);
  // MOTIS only promises `distance` for non-transit legs, so measure the path otherwise.
  const distance =
    num(l.distance) ??
    (shape && polylineMeters(shape)) ??
    pathMeters([from, ...stops, to].map((s) => [s.lat, s.lon]));
  // Transitous flags footpaths as cancelled; only a vehicle can be cancelled.
  if (mode(l) === "walk") {
    for (const stop of [from, ...stops, to]) stop.cancelled = false;
  }
  return {
    mode: mode(l),
    lineName: str(l.displayName) ?? str(l.routeShortName) ?? str(l.routeLongName) ?? str(obj(l.rental)?.systemName),
    color: color(l.routeColor),
    textColor: color(l.routeTextColor),
    agency: str(l.agencyName),
    headsign: str(l.headsign),
    from,
    to,
    stops,
    scheduledStartTime: time(l.scheduledStartTime) ?? startTime,
    scheduledEndTime: time(l.scheduledEndTime) ?? endTime,
    startTime,
    endTime,
    realtime: l.realTime === true,
    cancelled: mode(l) !== "walk" && l.cancelled === true,
    distanceMeters: Math.round(Math.max(0, distance)),
    geometry: shape,
  };
}

function itinerary(value: unknown) {
  const i = obj(value);
  if (!i) return null;
  const startTime = time(i.startTime);
  const endTime = time(i.endTime);
  const raw = list(i.legs);
  const legs = raw.map(leg).filter((l) => l !== null);
  // A trip with a missing leg would be wrong, so drop the whole trip.
  if (!startTime || !endTime || raw.length === 0 || legs.length !== raw.length) return null;
  return {
    startTime,
    endTime,
    durationSeconds: num(i.duration) ?? (Date.parse(endTime) - Date.parse(startTime)) / 1000,
    transfers: num(i.transfers) ?? 0,
    // ponytail: always null (no fares seen from Transitous); map `feedFares` if that changes.
    fare: null as { amount: number; currency: string } | null,
    legs,
  };
}

export function mapPlan(body: unknown) {
  const root = obj(body);
  if (!root || !Array.isArray(root.itineraries)) return null;
  const raw = [...list(root.direct), ...root.itineraries];
  const itineraries = raw.map(itinerary).filter((i) => i !== null);
  if (raw.length > 0 && itineraries.length === 0) return null;
  return {
    itineraries,
    attribution: { text: "Transit data: Transitous and OpenStreetMap contributors", url: "https://transitous.org/sources/" },
  };
}
