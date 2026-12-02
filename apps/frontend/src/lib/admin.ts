import { api } from "./api";

// Types and calls for the TU (admin) screens

export type AcademicYear = { id: number; year: string; is_active: boolean; study_groups: number };
export type StudyGroup = {
  id: number;
  name: string;
  grade_level: number;
  academic_year_id: number;
  homeroom_teacher_id: number | null;
  homeroom_teacher: string | null;
  students: number;
};
export type GroupStudent = { enrollment_id: number; id: number; name: string; nis: string };
export type AdminStudent = {
  id: number;
  name: string;
  nis: string;
  nisn: string;
  cohort_year: string;
  email: string | null;
  user_id: number | null;
  study_group: string | null;
  study_group_id: number | null;
};
export type AdminTeacher = { id: number; name: string; employee_number: string; email: string | null; user_id: number | null; lessons: number; homeroom_of: string[] };
export type Subject = { id: number; name: string; grade_level: number };
// latitude/longitude null = check-in does not verify location in this room
export type Room = { id: number; name: string; venue: string | null; latitude: number | null; longitude: number | null; radius: number | null };
export type AdminSchedule = {
  id: number;
  study_group_id: number;
  study_group: string;
  subject_id: number;
  subject: string;
  teacher_id: number;
  teacher: string;
  room_id: number;
  room: string;
  day_of_week: number; // 1 Senin .. 7 Minggu
  start_time: string;
  end_time: string;
};
export type Account = { id: number; name: string; email: string; is_active: boolean; roles: string[]; last_login_at: string | null };

export const ROLE_LABEL: Record<string, string> = { admin: "TU", teacher: "Guru", student: "Siswa" };

// 1..7 with 7 = Minggu, as the schedules API speaks
export const WEEKDAYS = [
  { value: 1, label: "Senin" },
  { value: 2, label: "Selasa" },
  { value: 3, label: "Rabu" },
  { value: 4, label: "Kamis" },
  { value: 5, label: "Jumat" },
  { value: 6, label: "Sabtu" },
  { value: 7, label: "Minggu" },
];

export const admin = {
  get: <T>(path: string) => api<T>(`/admin${path}`),
  post: <T>(path: string, body: unknown = {}) => api<T>(`/admin${path}`, { method: "POST", body: JSON.stringify(body) }),
  put: <T>(path: string, body: unknown) => api<T>(`/admin${path}`, { method: "PUT", body: JSON.stringify(body) }),
  del: <T>(path: string) => api<T>(`/admin${path}`, { method: "DELETE" }),
};
