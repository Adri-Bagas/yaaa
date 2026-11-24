// Indonesian time style: 07.00, not 07:00

export const hhmm = (time: string) => time.slice(0, 5).replace(":", ".");

export const clock = (d: Date) =>
  `${String(d.getHours()).padStart(2, "0")}.${String(d.getMinutes()).padStart(2, "0")}`;

export const minutesOf = (time: string) => {
  const [h, m] = time.split(":").map(Number);
  return h * 60 + m;
};

export const minutesNow = (d: Date) => d.getHours() * 60 + d.getMinutes() + d.getSeconds() / 60;

export const DAYS = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];

export const longDate = (d: Date) => d.toLocaleDateString("id-ID", { weekday: "long", day: "numeric", month: "long" });

export const shortDate = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { day: "numeric", month: "short" });

// Muted karton tones for subject tags; the same subject always gets the same tone
const TONES = ["#5e8fc9", "#d9a53b", "#6fa877", "#d0705f", "#4fa3a5", "#b9805a", "#8a8fa8"];
export function subjectTone(name: string) {
  let h = 0;
  for (const ch of name) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  return TONES[h % TONES.length];
}
