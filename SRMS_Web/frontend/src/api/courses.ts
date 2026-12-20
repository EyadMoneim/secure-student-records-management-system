import type {
  AttendanceRow,
  AttendanceSavePayload,
  AttendanceSaveResponse,
  AttendanceStatsItem,
  CourseItem,
  GradeRow,
  GradeSavePayload,
  GradeSaveResponse,
  GradeStatsItem,
  InstructorOverviewResponse,
  StudentRosterItem,
  TAOverviewResponse,
} from "../types/domain";
import { apiRequest } from "./client";

export async function getAssignedCourses(
  signal?: AbortSignal
): Promise<CourseItem[]> {
  return apiRequest<CourseItem[]>("/api/courses", {
    method: "GET",
    signal,
  });
}

export async function getCourseStudents(
  courseId: number,
  signal?: AbortSignal
): Promise<StudentRosterItem[]> {
  return apiRequest<StudentRosterItem[]>(
    `/api/courses/${encodeURIComponent(courseId)}/students`,
    {
      method: "GET",
      signal,
    }
  );
}

export async function getCourseGrades(
  courseId: number,
  signal?: AbortSignal
): Promise<GradeRow[]> {
  return apiRequest<GradeRow[]>(
    `/api/courses/${encodeURIComponent(courseId)}/grades`,
    {
      method: "GET",
      signal,
    }
  );
}

export async function saveCourseGrades(
  courseId: number,
  payload: GradeSavePayload,
  csrfToken: string
): Promise<GradeSaveResponse> {
  return apiRequest<GradeSaveResponse>(
    `/api/courses/${encodeURIComponent(courseId)}/grades`,
    {
      method: "PUT",
      body: payload,
      csrfToken,
    }
  );
}

export async function getGradeStats(
  courseId?: number,
  signal?: AbortSignal
): Promise<GradeStatsItem[]> {
  const query =
    courseId !== undefined ? `?courseId=${encodeURIComponent(courseId)}` : "";
  return apiRequest<GradeStatsItem[]>(`/api/courses/stats/grades${query}`, {
    method: "GET",
    signal,
  });
}

export async function getAttendanceStats(
  courseId?: number,
  signal?: AbortSignal
): Promise<AttendanceStatsItem[]> {
  const query =
    courseId !== undefined ? `?courseId=${encodeURIComponent(courseId)}` : "";
  return apiRequest<AttendanceStatsItem[]>(
    `/api/courses/stats/attendance${query}`,
    {
      method: "GET",
      signal,
    }
  );
}

export async function getCourseAttendance(
  courseId: number,
  date: string,
  signal?: AbortSignal
): Promise<AttendanceRow[]> {
  return apiRequest<AttendanceRow[]>(
    `/api/courses/${encodeURIComponent(courseId)}/attendance?date=${encodeURIComponent(date)}`,
    {
      method: "GET",
      signal,
    }
  );
}

export async function saveCourseAttendance(
  courseId: number,
  payload: AttendanceSavePayload,
  csrfToken: string
): Promise<AttendanceSaveResponse> {
  return apiRequest<AttendanceSaveResponse>(
    `/api/courses/${encodeURIComponent(courseId)}/attendance`,
    {
      method: "PUT",
      body: payload,
      csrfToken,
    }
  );
}

export async function getInstructorOverview(
  windowDays = 30,
  signal?: AbortSignal
): Promise<InstructorOverviewResponse> {
  return apiRequest<InstructorOverviewResponse>(
    `/api/instructor/overview?windowDays=${encodeURIComponent(windowDays)}`,
    {
      method: "GET",
      signal,
    }
  );
}

export async function getTAOverview(
  windowDays = 30,
  signal?: AbortSignal
): Promise<TAOverviewResponse> {
  return apiRequest<TAOverviewResponse>(
    `/api/ta/overview?windowDays=${encodeURIComponent(windowDays)}`,
    {
      method: "GET",
      signal,
    }
  );
}
