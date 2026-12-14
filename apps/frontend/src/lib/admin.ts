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
export type AdminStaff = { id: number; name: string; employee_number: string; email: string | null };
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

// Present + late count as attended; percent is null until a meeting is recorded.
export type AttendanceTally = {
  total: number;
  present: number;
  late: number;
  excused: number;
  sick: number;
  absent: number;
  percent: number | null;
};
export type SubjectTally = { id: number; name: string | null; tally: AttendanceTally };

// Detail responses from GET /admin/students/:id, /teachers/:id, /staffs/:id
export type ProfileClass = {
  id: number;
  name: string;
  grade_level: number;
  academic_year: string | null;
  homeroom_teacher: string | null;
  students: number;
  status?: string;
  homeroom?: boolean;
  attendance?: AttendanceTally;
  under_threshold_students?: number;
};
export type StudentProfile = {
  account: Account | null;
  student: AdminStudent;
  class: ProfileClass | null;
  enrollments: {
    id: number;
    academic_year: string | null;
    study_group: string | null;
    study_group_id: number;
    status: string;
  }[];
  schedules: AdminSchedule[];
  attendance: { overall: AttendanceTally; subjects: SubjectTally[]; threshold: number };
};
export type TeacherProfile = {
  account: Account | null;
  teacher: AdminTeacher;
  classes: ProfileClass[];
  schedules: AdminSchedule[];
};
export type StaffProfile = { account: Account | null; staff: AdminStaff };

// GET /admin/attendance-recap
export type SchoolAttendance = {
  academic_year: { id: number; year: string };
  threshold: number;
  overall: AttendanceTally;
  students: { total: number; under_threshold: number };
  classes: {
    id: number;
    name: string;
    grade_level: number;
    students: number;
    attendance: AttendanceTally;
    under_threshold_students: number;
  }[];
  subjects: { id: number; name: string | null; attendance: AttendanceTally }[];
  filters: { study_group_id: number | null; subject_id: number | null };
};

// GET /admin/study-groups/:id
export type ClassStudentAttendance = {
  id: number;
  nis: string;
  name: string;
  email: string | null;
  attendance: AttendanceTally;
  under_threshold: boolean;
};
export type StudyGroupDetail = {
  group: {
    id: number;
    name: string;
    grade_level: number;
    academic_year: string | null;
    academic_year_id: number;
    homeroom_teacher: string | null;
    homeroom_teacher_id: number | null;
    students: number;
  };
  students: ClassStudentAttendance[];
  schedules: AdminSchedule[];
  attendance: { overall: AttendanceTally; subjects: SubjectTally[]; threshold: number };
};

// GET /admin/subjects/:id
export type SubjectDetail = {
  subject: Subject;
  classes: {
    id: number;
    name: string;
    grade_level: number;
    academic_year: string | null;
    students: number;
    teachers: string[];
    attendance: AttendanceTally;
    under_threshold_students: number;
  }[];
  schedules: AdminSchedule[];
  teachers: string[];
  attendance: { overall: AttendanceTally; threshold: number };
};

export const ROLE_LABEL: Record<string, string> = { admin: "TU", teacher: "Guru", student: "Siswa", staff: "Staff" };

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
