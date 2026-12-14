import type { Attendance } from "./api";
import type { AttendanceTally } from "./admin";

// Types and helpers for the teacher, homeroom and admin screens

export type Status = Attendance["status"];
export type Window = "upcoming" | "open" | "closed" | "over";

export type Counts = { total: number; present: number; late: number; excused: number; sick: number; absent: number; none: number };

export type Lesson = {
  id: number;
  subject: string;
  study_group: string;
  study_group_id: number;
  room: string | null;
  teacher: string | null;
  day_of_week: number;
  start_time: string;
  end_time: string;
  period: number | null;
  date: string;
  window: Window;
  counts: Counts;
};

export type TeacherToday = { date: string; now: string; lessons: Lesson[] };

export type Correction = {
  id: number;
  from_status: Status | null;
  to_status: Status;
  reason: string;
  by: string | null;
  at: string;
  request_attendance_id: number | null;
};

export type RosterStudent = {
  id: number;
  nis: string;
  name: string;
  attendance: { id: number; status: Status; check_in_time: string | null; notes: string | null; request_attendance_id: number | null } | null;
  corrections: Correction[];
};

export type Roster = { lesson: Lesson; now: string; students: RosterStudent[] };

export type ReviewRequest = {
  id: number;
  kind: "excused" | "sick";
  start_date: string;
  end_date: string;
  days: number;
  reason: string;
  status: "on_review" | "accepted" | "rejected" | "cancelled";
  reject_reason: string | null;
  has_file: boolean;
  file_type: string | null;
  created_at: string;
  closed_at: string | null;
  closed_by: string | null;
  student: { id: number; name: string; nis: string } | null;
  study_group: string | null;
  written?: number;
  kept?: number;
};

export type Tally = { present: number; late: number; excused: number; sick: number; absent: number; total: number; percent: number | null };

export type Recap = {
  group: { id: number; name: string };
  from: string;
  to: string;
  subject_id: number | null;
  threshold: number;
  students: { id: number; nis: string; name: string; tally: Tally; under_threshold: boolean }[];
  subjects: { id: number; name: string; teachers: string[]; tally: Tally }[];
  dates: { date: string; tally: Tally }[];
};

export type HomeroomGroup = { id: number; name: string; grade_level: number; academic_year: string | null; students: number };

// GET /teacher/attendance-recap: the same breakdown as the admin school recap,
// scoped to the classes this teacher teaches and the classes they are wali of.
export type TeacherRecap = {
  academic_year: { id: number; year: string };
  threshold: number;
  overall: AttendanceTally;
  students: { total: number; under_threshold: number };
  classes: {
    id: number;
    name: string;
    grade_level: number;
    students: number;
    homeroom: boolean;
    attendance: AttendanceTally;
    under_threshold_students: number;
  }[];
  subjects: { id: number; name: string | null; attendance: AttendanceTally }[];
  filters: { study_group_id: number | null; subject_id: number | null };
  options: {
    classes: { id: number; name: string; homeroom: boolean }[];
    subjects: { id: number; name: string | null }[];
  };
};

export type DayGrid = {
  date: string;
  group: { id: number; name: string };
  lessons: { id: number; subject: string; teacher: string | null; start_time: string; end_time: string; period: number }[];
  students: { id: number; nis: string; name: string; statuses: Record<string, Status> }[];
};

export const REQUEST_KIND: Record<ReviewRequest["kind"], string> = { excused: "Izin", sick: "Sakit" };

export const REQUEST_STATUS: Record<ReviewRequest["status"], string> = {
  on_review: "Menunggu",
  accepted: "Disetujui",
  rejected: "Ditolak",
  cancelled: "Dibatalkan",
};

// "2026-11-24" -> "24 Nov" or "24–25 Nov" / "30 Nov–2 Des"
export function dateRange(start: string, end: string) {
  const s = new Date(start);
  const e = new Date(end);
  const fmt = (d: Date, month = true) => d.toLocaleDateString("id-ID", { day: "numeric", ...(month ? { month: "short" } : {}) });
  if (start === end) return fmt(s);
  if (s.getMonth() === e.getMonth()) return `${fmt(s, false)}–${fmt(e)}`;
  return `${fmt(s)}–${fmt(e)}`;
}

export const fullDate = (iso: string) =>
  new Date(iso).toLocaleDateString("id-ID", { weekday: "long", day: "numeric", month: "long", year: "numeric" });

// Local YYYY-MM-DD (en-CA formats dates that way)
export const isoDay = (d: Date) => d.toLocaleDateString("en-CA");
