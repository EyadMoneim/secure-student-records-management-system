/**
 * Maps SRMS courses to their preserved semantic category accent classes:
 * - Database Security (CS101) -> green
 * - Applied Cryptography (CS102) -> purple
 * - Discrete Mathematics (MA101) -> orange/amber
 */
export function getCourseCategoryClass(
  codeOrName: string,
  fallbackIndex = 0
): string {
  const normalized = codeOrName.trim().toLowerCase();

  if (
    normalized.includes("crypt") ||
    normalized.startsWith("cs102")
  ) {
    return "course-bento-card course-bento-card--lavender";
  }

  if (
    normalized.includes("math") ||
    normalized.includes("discrete") ||
    normalized.startsWith("ma101")
  ) {
    return "course-bento-card course-bento-card--cream";
  }

  if (
    normalized.includes("database") ||
    normalized.includes("security") ||
    normalized.startsWith("cs101")
  ) {
    return "course-bento-card";
  }

  const cycle = fallbackIndex % 3;
  if (cycle === 1) return "course-bento-card course-bento-card--lavender";
  if (cycle === 2) return "course-bento-card course-bento-card--cream";
  return "course-bento-card";
}
