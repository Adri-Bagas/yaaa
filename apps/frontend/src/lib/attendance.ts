import type { Attendance, TodayClass } from "./api";

export type Status = Attendance["status"];

export const STATUS_LABEL: Record<Status, string> = {
  present: "Hadir",
  late: "Terlambat",
  excused: "Izin",
  sick: "Sakit",
  absent: "Alpa",
};

// Soft chip: tinted ground + ink of the same status. Shape comes from StatusMark, so colour is never alone.
export const STATUS_TONE: Record<Status, string> = {
  present: "bg-present-soft text-present-ink",
  late: "bg-late-soft text-late-ink",
  excused: "bg-leave-soft text-leave-ink",
  sick: "bg-leave-soft text-leave-ink",
  absent: "bg-absent-soft text-absent-ink",
};

export const WINDOW_LABEL: Record<TodayClass["window"], string> = {
  upcoming: "Belum dibuka",
  open: "Absen dibuka",
  closed: "Ditutup selama pelajaran",
  over: "Waktu absen habis",
};

export function summary(list: Attendance[]) {
  const hadir = list.filter((a) => a.status === "present" || a.status === "late").length;
  const izin = list.filter((a) => a.status === "excused" || a.status === "sick").length;
  const alpa = list.filter((a) => a.status === "absent").length;
  const percent = list.length ? Math.round((hadir / list.length) * 100) : null;
  return { hadir, izin, alpa, percent };
}
