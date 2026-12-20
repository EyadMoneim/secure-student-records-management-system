import type {
  StudentAttendanceItem,
  StudentGradeItem,
  StudentOverviewResponse,
  StudentProfile,
} from "../types/domain";
import { apiRequest } from "./client";

export async function getStudentOverview(
  signal?: AbortSignal
): Promise<StudentOverviewResponse> {
  return apiRequest<StudentOverviewResponse>("/api/student/overview", {
    method: "GET",
    signal,
  });
}

export async function getStudentProfile(
  signal?: AbortSignal
): Promise<StudentProfile> {
  return apiRequest<StudentProfile>("/api/student/profile", {
    method: "GET",
    signal,
  });
}

export async function getStudentGrades(
  courseId?: number,
  signal?: AbortSignal
): Promise<StudentGradeItem[]> {
  const query = courseId !== undefined ? `?courseId=${encodeURIComponent(courseId)}` : "";
  return apiRequest<StudentGradeItem[]>(`/api/student/grades${query}`, {
    method: "GET",
    signal,
  });
}

export async function getStudentAttendance(
  courseId?: number,
  signal?: AbortSignal
): Promise<StudentAttendanceItem[]> {
  const query = courseId !== undefined ? `?courseId=${encodeURIComponent(courseId)}` : "";
  return apiRequest<StudentAttendanceItem[]>(`/api/student/attendance${query}`, {
    method: "GET",
    signal,
  });
}
