import { useCallback, useEffect, useMemo, useState } from "react";
import { getPublicCourses } from "../../api/public";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { ApiError } from "../../types/api";
import type { PublicCourseItem } from "../../types/domain";
import { getCourseCategoryClass } from "../../utils/courseTheme";

export function PublicCatalogPage() {
  const [courses, setCourses] = useState<PublicCourseItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [search, setSearch] = useState("");

  const loadCourses = useCallback(async (signal?: AbortSignal) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getPublicCourses(signal);
      if (!signal?.aborted) {
        setCourses(data);
      }
    } catch (err: unknown) {
      if (err instanceof DOMException && err.name === "AbortError") {
        return;
      }
      setError(
        err instanceof ApiError
          ? err.detail
          : "Unable to load the public course catalog right now."
      );
    } finally {
      if (!signal?.aborted) {
        setLoading(false);
      }
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void loadCourses(controller.signal);
    return () => controller.abort();
  }, [loadCourses]);

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) {
      return courses;
    }
    return courses.filter(
      (c) =>
        c.courseName.toLowerCase().includes(q) ||
        c.code.toLowerCase().includes(q) ||
        c.title.toLowerCase().includes(q) ||
        c.publicInfo.toLowerCase().includes(q)
    );
  }, [courses, search]);

  return (
    <div className="shell-content">
      <HeroBanner
        title="Public Course Catalog"
        subtitle="Unclassified public course catalog available across all roles via rpt.vw_CoursePublic."
        chip="Unclassified · Public Information"
      />

      {error && (
        <ErrorBanner message={error} onRetry={() => void loadCourses()} />
      )}

      {loading ? (
        <LoadingState variant="cards" message="Loading public courses..." />
      ) : !error ? (
        <>
          <section className="status-card controls-card">
            <div className="toolbar-row">
              <p className="toolbar-meta">
                Showing <strong>{filtered.length}</strong> of{" "}
                <strong>{courses.length}</strong> public course
                {courses.length === 1 ? "" : "s"}
              </p>
              <input
                type="search"
                className="form-input toolbar-search"
                placeholder="Search courses by code or title..."
                aria-label="Search public courses"
                value={search}
                onChange={(e) => setSearch(e.target.value)}
              />
            </div>
          </section>

          {filtered.length === 0 ? (
            <section className="status-card">
              <div className="empty-state-box">
                <p className="empty-state-text">
                  {courses.length === 0
                    ? "No public courses are currently listed."
                    : "No public courses match your search."}
                </p>
              </div>
            </section>
          ) : (
            <div className="catalog-grid">
              {filtered.map((course, idx) => (
                <article
                  key={course.courseId}
                  className={getCourseCategoryClass(
                    `${course.code} ${course.courseName}`,
                    idx
                  )}
                >
                  <div>
                    <span className="course-code-pill">{course.code}</span>
                    <h2
                      className="course-bento-title"
                      style={{ marginTop: 14, fontSize: 18 }}
                    >
                      {course.title}
                    </h2>
                    <p
                      className="catalog-full-name"
                      style={{ marginTop: 4 }}
                    >
                      {course.courseName}
                    </p>
                  </div>
                  <p className="course-bento-meta">
                    {course.publicInfo ||
                      "No additional public description available."}
                  </p>
                </article>
              ))}
            </div>
          )}
        </>
      ) : null}
    </div>
  );
}
