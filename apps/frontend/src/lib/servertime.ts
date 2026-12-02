// The server clock is the single source of truth (PRODUCT.md principle 1).
// The server sends its time as an ISO string with its own offset (WIB). We keep its wall-clock reading,
// so "07.32" means 07.32 at school even on a device set to another time zone, and tick it forward locally.

// "2026-11-24T07:32:10+07:00" -> a Date whose local fields read 2026-11-24 07:32:10
export function wallClock(iso: string) {
  const [date, rest] = iso.split("T");
  const [y, m, d] = date.split("-").map(Number);
  const [hh, mm, ss] = rest.slice(0, 8).split(":").map(Number);
  return new Date(y, m - 1, d, hh, mm, ss);
}

// "…T07:32:10+07:00" -> "07.32" (server wall clock, no time-zone conversion)
export const isoClock = (iso: string) => iso.slice(11, 16).replace(":", ".");

// A clock that starts at the server's time and advances with the device's own timer
export function serverClock(iso: string) {
  const base = wallClock(iso).getTime();
  const started = performance.now();
  return () => new Date(base + (performance.now() - started));
}
