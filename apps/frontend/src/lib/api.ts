const BASE = import.meta.env.VITE_API_URL ?? "http://localhost:3000/api";

export type Role = "student" | "teacher" | "homeroom" | "admin" | "staff";
export type User = { id: number; name: string; email: string; roles?: Role[] };
export type Me = User & {
  roles: Role[];
  student: { local_student_id: string; national_student_id: string; study_group: string | null } | null;
  teacher: { employee_number: string; homeroom_groups: { id: number; name: string }[] } | null;
};
export type Attendance = {
  id: number;
  schedule_id: number;
  subject?: string | null;
  status: "present" | "late" | "excused" | "sick" | "absent";
  attendance_date: string;
  check_in_time: string | null;
};
export type TodayClass = {
  id: number;
  subject: string;
  room: string;
  // The room verifies location, so check-in sends the phone's position
  needs_location?: boolean;
  start_time: string;
  end_time: string;
  window: "upcoming" | "open" | "closed" | "over";
  attendance: Attendance | null;
};

export type ClassSummary = {
  id: number;
  subject: string;
  room: string;
  teacher: string | null;
  day_of_week: number;
  start_time: string;
  end_time: string;
  meetings: number;
  attended: number;
  percent: number | null;
  last_attended_at: string | null;
};
export type ClassDetail = ClassSummary & { recent: Attendance[] };

export const session = {
  get token() {
    return localStorage.getItem("token");
  },
  get user(): User | null {
    return JSON.parse(localStorage.getItem("user") ?? "null");
  },
  save(token: string, user: User) {
    localStorage.setItem("token", token);
    localStorage.setItem("user", JSON.stringify(user));
  },
  clear() {
    localStorage.removeItem("token");
    localStorage.removeItem("user");
  },
};

export class ApiError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

function request(path: string, init: RequestInit) {
  return fetch(BASE + path, {
    ...init,
    headers: {
      // FormData sets its own multipart content-type
      ...(init.body instanceof FormData ? {} : { "content-type": "application/json" }),
      ...(session.token ? { authorization: `Bearer ${session.token}` } : {}),
      ...init.headers,
    },
  });
}

async function fail(res: Response): Promise<never> {
  const body = await res.json().catch(() => ({}));
  if (res.status === 401) session.clear();
  const errors = body.errors ?? body.error;
  const error = Array.isArray(errors) ? errors.join(", ") : errors;
  throw new ApiError(res.status, error ?? "Terjadi kesalahan");
}

export async function api<T>(path: string, init: RequestInit = {}): Promise<T> {
  const res = await request(path, init);
  if (!res.ok) return fail(res);
  return (await res.json().catch(() => ({}))) as T;
}

export async function getMe(token?: string): Promise<Me> {
  const profile = await api<Me | { user: User }>("/users/me", {
    headers: token ? { authorization: `Bearer ${token}` } : undefined,
  });
  const user = "user" in profile ? profile.user : profile;
  return { student: null, teacher: null, ...user, roles: user.roles ?? [] };
}

// For authorised files (proof uploads, CSV exports): the token has to travel in a header, so links cannot point at them
export async function apiBlob(path: string): Promise<Blob> {
  const res = await request(path, {});
  if (!res.ok) return fail(res);
  return res.blob();
}
