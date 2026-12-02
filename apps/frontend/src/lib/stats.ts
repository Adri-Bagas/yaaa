import type { Attendance, ClassSummary } from "./api";

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];

const isAttended = (a: Attendance) => a.status === "present" || a.status === "late";
const isExcused = (a: Attendance) => a.status === "excused" || a.status === "sick";
const percent = (part: number, total: number) => (total ? Math.round((part * 100) / total) : null);

const minutes = (time: string) => {
  const [h, m] = time.split(":").map(Number);
  return h * 60 + m;
};

// Totals for a set of attendance rows; class lengths come from the schedules
export function totals(list: Attendance[], classes: ClassSummary[]) {
  const length = new Map(classes.map((c) => [c.id, minutes(c.end_time) - minutes(c.start_time)]));
  const attended = list.filter(isAttended);
  const attendedMinutes = attended.reduce((sum, a) => sum + (length.get(a.schedule_id) ?? 0), 0);
  return {
    attended: attended.length,
    excused: list.filter(isExcused).length,
    percent: percent(attended.length, list.length),
    hours: Math.round(attendedMinutes / 60),
  };
}

// Attendance percentage for each of the last `count` months, oldest first
export function monthly(list: Attendance[], now = new Date(), count = 6) {
  return Array.from({ length: count }, (_, i) => {
    const month = new Date(now.getFullYear(), now.getMonth() - (count - 1 - i), 1);
    const rows = list.filter((a) => {
      const d = new Date(a.attendance_date);
      return d.getFullYear() === month.getFullYear() && d.getMonth() === month.getMonth();
    });
    return { label: MONTHS[month.getMonth()], percent: percent(rows.filter(isAttended).length, rows.length) };
  });
}

// School semesters: Ganjil runs Jul–Dec, Genap runs Jan–Jun (of the next calendar year)
export function semesterOf(iso: string) {
  const d = new Date(iso);
  const ganjil = d.getMonth() >= 6;
  const startYear = ganjil ? d.getFullYear() : d.getFullYear() - 1;
  return {
    key: startYear * 2 + (ganjil ? 0 : 1),
    label: `${ganjil ? "Ganjil" : "Genap"} ${startYear}/${String(startYear + 1).slice(2)}`,
  };
}

// Rows grouped by semester, newest semester first
export function bySemester(list: Attendance[]) {
  const groups = new Map<number, { label: string; rows: Attendance[] }>();
  for (const a of list) {
    const { key, label } = semesterOf(a.attendance_date);
    if (!groups.has(key)) groups.set(key, { label, rows: [] });
    groups.get(key)!.rows.push(a);
  }
  return [...groups.entries()].sort(([a], [b]) => b - a).map(([, g]) => g);
}
