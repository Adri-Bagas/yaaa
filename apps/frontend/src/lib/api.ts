import { isTauri } from "./runtime";
import { session, type Session } from "./session.svelte";
import { errorCodes, errorMessage, statusMessage } from "./errors";
import { HttpTransport, TauriTransport, type Reply, type Transport } from "./transport";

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

export class ApiError extends Error {
  constructor(
    public status: number,
    message: string,
    public codes: string[] = [],
  ) {
    super(message);
    this.name = "ApiError";
  }
}

const ok = (status: number) => status >= 200 && status < 300;

// One door to the backend. The transport decides how requests travel; the client handles errors and the session
export class ApiClient {
  constructor(
    private transport: Transport,
    private session: Session,
  ) {}

  #fail({ status, body }: Reply, path = ""): never {
    // A wrong current password also answers 401; it must not sign the user out
    if (status === 401 && !path.endsWith("/password")) this.session.clear();
    if (status === 0) throw new ApiError(0, errorMessage({ error: "network_error" }), ["network_error"]);
    throw new ApiError(status, errorMessage(body, statusMessage(status)), errorCodes(body));
  }

  async request<T>(path: string, init: RequestInit = {}, token = this.session.token): Promise<T> {
    const reply = await this.transport.send(path, init, token);
    if (!ok(reply.status)) this.#fail(reply, path);
    return reply.body as T;
  }

  // For authorised files (proof uploads, CSV exports): the token has to travel in a header, so links cannot point at them
  async download(path: string): Promise<Blob> {
    const reply = await this.transport.download(path, this.session.token);
    if (!ok(reply.status) || !reply.file) this.#fail(reply);
    return reply.file!;
  }

  async me(token = this.session.token): Promise<Me> {
    const profile = await this.request<Me | { user: User }>("/users/me", {}, token);
    const user = "user" in profile ? profile.user : profile;
    return { student: null, teacher: null, ...user, roles: user.roles ?? [] };
  }

  async login(email: string, password: string): Promise<Me> {
    const reply = await this.transport.login(email, password);
    if (!ok(reply.status)) this.#fail(reply);
    const token = (reply.body as { token?: string }).token ?? null;
    const user = await this.me(token);
    this.session.save(user, token);
    return user;
  }

  async logout() {
    await this.transport.logout();
    this.session.clear();
  }
}

export { session };

export const client = new ApiClient(
  isTauri ? new TauriTransport() : new HttpTransport(import.meta.env.VITE_API_URL ?? "http://localhost:3000/api"),
  session,
);

export const api = <T>(path: string, init?: RequestInit) => client.request<T>(path, init);
export const apiBlob = (path: string) => client.download(path);
export const getMe = () => client.me();
