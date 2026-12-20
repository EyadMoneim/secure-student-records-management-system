import type { PublicCourseItem } from "../types/domain";
import { apiRequest } from "./client";

/**
 * Fetch Unclassified public courses from GET /api/public/courses (rpt.vw_CoursePublic).
 * Accessible to all five authenticated roles.
 */
export async function getPublicCourses(
  signal?: AbortSignal
): Promise<PublicCourseItem[]> {
  return apiRequest<PublicCourseItem[]>("/api/public/courses", {
    method: "GET",
    signal,
  });
}
