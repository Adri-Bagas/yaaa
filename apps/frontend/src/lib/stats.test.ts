/// <reference types="bun" />
import { expect, test } from "bun:test";
import type { Attendance, ClassSummary } from "./api";
import { bySemester, monthly, semesterOf, totals } from "./stats";

const row = (date: string, status: Attendance["status"], schedule_id = 1): Attendance => ({
  id: 0,
  schedule_id,
  status,
  attendance_date: date,
  check_in_time: null,
});
const cls = { id: 1, start_time: "07:00", end_time: "08:30" } as ClassSummary;

test("totals count late as attended and sum class hours", () => {
  const t = totals([row("2026-11-02", "present"), row("2026-11-03", "late"), row("2026-11-04", "sick"), row("2026-11-05", "absent")], [cls]);
  expect(t).toEqual({ attended: 2, excused: 1, percent: 50, hours: 3 });
  expect(totals([], [cls]).percent).toBeNull();
});

test("monthly covers the last six months, empty months are null", () => {
  const m = monthly([row("2026-11-02", "present"), row("2026-11-03", "absent")], new Date(2026, 10, 24));
  expect(m.map((x) => x.label)).toEqual(["Jun", "Jul", "Agu", "Sep", "Okt", "Nov"]);
  expect(m[5].percent).toBe(50);
  expect(m[0].percent).toBeNull();
});

test("semesters split at July", () => {
  expect(semesterOf("2026-07-01").label).toBe("Ganjil 2026/27");
  expect(semesterOf("2026-06-30").label).toBe("Genap 2025/26");
  const groups = bySemester([row("2026-03-01", "present"), row("2026-09-01", "present")]);
  expect(groups.map((g) => g.label)).toEqual(["Ganjil 2026/27", "Genap 2025/26"]);
});
