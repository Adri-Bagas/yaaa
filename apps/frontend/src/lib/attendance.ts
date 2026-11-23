import type { Attendance, TodayClass } from "./api";

export const STATUS_LABEL: Record<Attendance["status"], string> = {
  present: "Hadir",
  late: "Terlambat",
  excused: "Izin",
  sick: "Sakit",
  absent: "Alpa",
};

// Tailwind classes for the soft status chip
export const STATUS_TONE: Record<Attendance["status"], string> = {
  present: "bg-success-soft text-success-text",
  late: "bg-warning-soft text-warning-text",
  excused: "bg-warning-soft text-warning-text",
  sick: "bg-warning-soft text-warning-text",
  absent: "bg-danger-soft text-danger-text",
};

const WINDOW_LABEL: Record<TodayClass["window"], string> = {
  upcoming: "Mendatang",
  open: "Belum absen",
  closed: "Absen ditutup",
  over: "Selesai",
};

const BAR: Record<Attendance["status"], string> = {
  present: "bg-success",
  late: "bg-warning",
  excused: "bg-warning",
  sick: "bg-warning",
  absent: "bg-danger",
};

const clock = (iso: string) => new Date(iso).toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" }).replace(".", ":");

// How a class card on Beranda looks: side bar color, optional status chip, and the detail line
export function classState(c: TodayClass) {
  const a = c.attendance;
  if (!a) {
    return { bar: c.window === "open" ? "bg-warning" : "bg-primary-soft", chip: null, detail: `${c.room} · ${WINDOW_LABEL[c.window]}` };
  }
  const chip = { label: a.status === "absent" ? "Tidak hadir" : STATUS_LABEL[a.status], tone: STATUS_TONE[a.status] };
  const parts = [c.room];
  if (a.check_in_time) parts.push(clock(a.check_in_time));
  if (a.status === "present") parts.push("Tepat waktu");
  return { bar: BAR[a.status], chip, detail: parts.join(" · ") };
}

export function summary(list: Attendance[]) {
  const hadir = list.filter((a) => a.status === "present" || a.status === "late").length;
  const izin = list.filter((a) => a.status === "excused" || a.status === "sick").length;
  const alpa = list.filter((a) => a.status === "absent").length;
  const percent = list.length ? Math.round((hadir / list.length) * 100) : null;
  const grade = percent === null ? "Baru" : percent >= 90 ? "Sangat Baik" : percent >= 75 ? "Baik" : "Perlu Perhatian";
  return { hadir, izin, alpa, percent, grade };
}
