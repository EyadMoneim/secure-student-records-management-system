import { useCallback, useEffect, useMemo, useState } from "react";
import { useSearchParams } from "react-router-dom";
import {
  getAssignedCourses,
  getCourseGrades,
  saveCourseGrades,
} from "../../api/courses";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { SecretBanner } from "../../components/common/SecretBanner";
import { StatusBadge } from "../../components/common/StatusBadge";
import { Toast } from "../../components/common/Toast";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type {
  CourseItem,
  GradeEntryInput,
  GradeRow,
} from "../../types/domain";

function formatDateTime(iso: string | null): string {
  if (!iso) {
    return "—";
  }
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) {
    return iso;
  }
  return d.toLocaleString(undefined, {
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
}

function renderGradeIndicator(raw: string) {
  const trimmed = raw.trim();
  if (!trimmed) {
    return <StatusBadge label="Unscored" variant="neutral" />;
  }
  const num = Number(trimmed.replace(",", "."));
  if (!Number.isFinite(num) || num < 0 || num > 100) {
    return <StatusBadge label="Invalid (0–100)" variant="danger" />;
  }
  if (num >= 75) {
    return <StatusBadge label="High" variant="success" />;
  }
  if (num >= 60) {
    return <StatusBadge label="Passing" variant="warning" />;
  }
  return <StatusBadge label="Needs Review" variant="danger" />;
}

export function GradebookPage() {
  const { user, csrfToken } = useAuth();
  const [searchParams, setSearchParams] = useSearchParams();

  const [courses, setCourses] = useState<CourseItem[]>([]);
  const [selectedCourseId, setSelectedCourseId] = useState<number | null>(null);
  const [rows, setRows] = useState<GradeRow[]>([]);
  const [drafts, setDrafts] = useState<Record<number, string>>({});
  const [search, setSearch] = useState("");

  const [loadingCourses, setLoadingCourses] = useState(true);
  const [loadingGrades, setLoadingGrades] = useState(false);
  const [saving, setSaving] = useState(false);
  const [confirmOpen, setConfirmOpen] = useState(false);

  const [coursesError, setCoursesError] = useState<string | null>(null);
  const [gradesError, setGradesError] = useState<string | null>(null);
  const [validationError, setValidationError] = useState<string | null>(null);
  const [pendingEntries, setPendingEntries] = useState<
    Array<GradeEntryInput & { studentName: string; overwritesExisting: boolean }>
  >([]);
  const [toast, setToast] = useState<{
    message: string;
    tone: "success" | "error";
  } | null>(null);

  const loadCourses = useCallback(
    async (signal?: AbortSignal) => {
      setLoadingCourses(true);
      setCoursesError(null);
      try {
        const data = await getAssignedCourses(signal);
        if (!signal?.aborted) {
          setCourses(data);
          const paramId = Number(searchParams.get("courseId"));
          const matched = data.find((c) => c.courseId === paramId);
          setSelectedCourseId(
            matched ? matched.courseId : (data[0]?.courseId ?? null)
          );
        }
      } catch (err: unknown) {
        if (err instanceof DOMException && err.name === "AbortError") {
          return;
        }
        setCoursesError(
          err instanceof ApiError
            ? err.detail
            : "Unable to load your assigned courses."
        );
      } finally {
        if (!signal?.aborted) {
          setLoadingCourses(false);
        }
      }
    },
    [searchParams]
  );

  useEffect(() => {
    const controller = new AbortController();
    void loadCourses(controller.signal);
    return () => controller.abort();
  }, [loadCourses]);

  const loadGrades = useCallback(
    async (courseId: number, signal?: AbortSignal) => {
      setLoadingGrades(true);
      setGradesError(null);
      setValidationError(null);
      try {
        const data = await getCourseGrades(courseId, signal);
        if (!signal?.aborted) {
          setRows(data);
          const initialDrafts: Record<number, string> = {};
          for (const row of data) {
            initialDrafts[row.studentId] =
              row.value !== null ? String(row.value) : "";
          }
          setDrafts(initialDrafts);
        }
      } catch (err: unknown) {
        if (err instanceof DOMException && err.name === "AbortError") {
          return;
        }
        setRows([]);
        setDrafts({});
        setGradesError(
          err instanceof ApiError
            ? err.detail
            : "Unable to load the grade sheet for this course."
        );
      } finally {
        if (!signal?.aborted) {
          setLoadingGrades(false);
        }
      }
    },
    []
  );

  useEffect(() => {
    if (selectedCourseId === null) {
      setRows([]);
      setDrafts({});
      return;
    }
    const controller = new AbortController();
    void loadGrades(selectedCourseId, controller.signal);
    return () => controller.abort();
  }, [selectedCourseId, loadGrades]);

  const filteredRows = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) {
      return rows;
    }
    return rows.filter(
      (r) =>
        String(r.studentId).includes(q) ||
        r.studentName.toLowerCase().includes(q)
    );
  }, [rows, search]);

  const handleSelectCourse = (courseId: number) => {
    setSelectedCourseId(courseId);
    setSearchParams({ courseId: String(courseId) }, { replace: true });
    setToast(null);
  };

  const prepareSave = () => {
    setValidationError(null);
    setToast(null);

    const changed: Array<
      GradeEntryInput & { studentName: string; overwritesExisting: boolean }
    > = [];

    for (const row of rows) {
      const original = row.value !== null ? String(row.value) : "";
      const raw = (drafts[row.studentId] ?? "").trim();
      if (raw === original || raw === "") {
        continue;
      }

      const parsed = Number(raw.replace(",", "."));
      if (!Number.isFinite(parsed) || parsed < 0 || parsed > 100) {
        setValidationError(
          `Invalid grade for ${row.studentName} (ID ${row.studentId}). Enter a number between 0 and 100.`
        );
        return;
      }

      changed.push({
        studentId: row.studentId,
        gradeValue: Math.round(parsed * 100) / 100,
        studentName: row.studentName,
        overwritesExisting: row.value !== null,
      });
    }

    if (changed.length === 0) {
      setValidationError("No grade changes to save.");
      return;
    }

    setPendingEntries(changed);
    setConfirmOpen(true);
  };

  const executeSave = async () => {
    if (
      selectedCourseId === null ||
      !csrfToken ||
      pendingEntries.length === 0
    ) {
      setConfirmOpen(false);
      return;
    }

    setSaving(true);
    setValidationError(null);
    try {
      const response = await saveCourseGrades(
        selectedCourseId,
        {
          entries: pendingEntries.map((e) => ({
            studentId: e.studentId,
            gradeValue: e.gradeValue,
          })),
        },
        csrfToken
      );
      setConfirmOpen(false);
      setPendingEntries([]);
      setToast({
        message: `${response.savedCount} grade(s) saved as unpublished. ${response.note}`,
        tone: "success",
      });
      await loadGrades(selectedCourseId);
    } catch (err: unknown) {
      setConfirmOpen(false);
      const message =
        err instanceof ApiError
          ? err.detail
          : "Unable to save grades right now.";
      setValidationError(message);
      setToast({ message, tone: "error" });
    } finally {
      setSaving(false);
    }
  };

  const selectedCourse =
    courses.find((c) => c.courseId === selectedCourseId) ?? null;
  const overwriteCount = pendingEntries.filter(
    (e) => e.overwritesExisting
  ).length;

  return (
    <div className="shell-content">
      <HeroBanner
        title="Course Gradebook"
        subtitle="Enter or update student grades (0–100) via sec.usp_AddGrade. Saved grades remain unpublished."
        chip={
          user ? `SECRET · ${user.role} (${user.clearanceLabel})` : "SECRET"
        }
      />

      {toast && (
        <Toast
          message={toast.message}
          tone={toast.tone}
          onDismiss={() => setToast(null)}
        />
      )}

      <p className="info-note" role="note">
        <strong>Unpublished Grade Policy:</strong> Grades saved here are stored
        with <code>IsPublished = 0</code> and are{" "}
        <strong>not visible to students</strong>. Overwriting an existing
        published grade via <code>sec.usp_AddGrade</code> withdraws it from
        student view until published in SQL Server. Grade publishing is not part
        of the web workflow, and multi-student saves are executed per student
        (not atomic across the batch).
      </p>

      {coursesError && (
        <ErrorBanner
          message={coursesError}
          onRetry={() => void loadCourses()}
        />
      )}

      {loadingCourses ? (
        <LoadingState variant="table" message="Loading your courses..." />
      ) : courses.length === 0 ? (
        <section className="status-card">
          <div className="empty-state-box">
            <p className="empty-state-text">
              No courses are currently assigned to your account.
            </p>
          </div>
        </section>
      ) : (
        <>
          <section className="status-card controls-card">
            <div className="controls-row">
              <div className="control-group">
                <label htmlFor="gradebook-course" className="form-label">
                  Course
                </label>
                <select
                  id="gradebook-course"
                  className="form-input"
                  value={selectedCourseId ?? ""}
                  onChange={(e) => handleSelectCourse(Number(e.target.value))}
                  disabled={saving}
                >
                  {courses.map((c) => (
                    <option key={c.courseId} value={c.courseId}>
                      {c.courseName}
                    </option>
                  ))}
                </select>
              </div>

              <div className="control-group">
                <label htmlFor="gradebook-search" className="form-label">
                  Filter Students
                </label>
                <input
                  id="gradebook-search"
                  type="search"
                  className="form-input"
                  placeholder="Search by ID or name..."
                  value={search}
                  onChange={(e) => setSearch(e.target.value)}
                />
              </div>
            </div>
          </section>

          <section className="status-card">
            <div className="section-header-row">
              <div>
                <h2 className="section-heading">
                  {selectedCourse?.courseName ?? "Grade Sheet"}
                </h2>
                <p className="card-description" style={{ marginBottom: 0 }}>
                  {rows.length} student{rows.length === 1 ? "" : "s"} on roster.
                </p>
              </div>
            </div>

            <SecretBanner message="SECRET — course grades are classified. Copying and export are disabled in the UI." />

            {gradesError && selectedCourseId !== null && (
              <ErrorBanner
                message={gradesError}
                onRetry={() => void loadGrades(selectedCourseId)}
              />
            )}

            {loadingGrades ? (
              <LoadingState variant="table" message="Loading course grades..." />
            ) : !gradesError ? (
              <>
                {filteredRows.length === 0 ? (
                  <div className="empty-state-box">
                    <p className="empty-state-text">
                      No matching students found in this course.
                    </p>
                  </div>
                ) : (
                  <div
                    className="table-wrap table-wrap--secret"
                    onCopy={(e) => e.preventDefault()}
                    onCut={(e) => e.preventDefault()}
                  >
                    <table className="data-table">
                      <thead>
                        <tr>
                          <th>Student ID</th>
                          <th>Full Name</th>
                          <th>Grade (0–100)</th>
                          <th>Standing</th>
                          <th className="text-right">Last Entered</th>
                        </tr>
                      </thead>
                      <tbody>
                        {filteredRows.map((row) => {
                          const currentVal = drafts[row.studentId] ?? "";
                          return (
                            <tr key={row.studentId}>
                              <td>
                                <code>{row.studentId}</code>
                              </td>
                              <td>
                                <strong>{row.studentName}</strong>
                              </td>
                              <td>
                                <input
                                  type="number"
                                  min={0}
                                  max={100}
                                  step="0.01"
                                  className="form-input grade-input"
                                  aria-label={`Grade for ${row.studentName}`}
                                  value={currentVal}
                                  onChange={(e) =>
                                    setDrafts((prev) => ({
                                      ...prev,
                                      [row.studentId]: e.target.value,
                                    }))
                                  }
                                  disabled={saving}
                                />
                              </td>
                              <td>{renderGradeIndicator(currentVal)}</td>
                              <td className="text-right">
                                {formatDateTime(row.dateEntered)}
                              </td>
                            </tr>
                          );
                        })}
                      </tbody>
                    </table>
                  </div>
                )}

                {validationError && (
                  <p
                    className="error-note"
                    role="alert"
                    style={{ marginTop: 16 }}
                  >
                    {validationError}
                  </p>
                )}

                <div className="card-actions" style={{ marginTop: 18 }}>
                  <p className="scope-note">
                    Saved marks remain unpublished (no Publish/Unpublish
                    workflow).
                  </p>
                  <button
                    type="button"
                    className="primary-button"
                    onClick={prepareSave}
                    disabled={saving || rows.length === 0}
                  >
                    {saving ? "Saving..." : "Save Grade Changes"}
                  </button>
                </div>
              </>
            ) : null}
          </section>
        </>
      )}

      {confirmOpen && (
        <div
          className="modal-backdrop"
          role="dialog"
          aria-modal="true"
          aria-labelledby="confirm-grade-save-title"
          onClick={(e) => {
            if (e.target === e.currentTarget && !saving) setConfirmOpen(false);
          }}
        >
          <div className="modal-card">
            <h3 id="confirm-grade-save-title" className="section-heading">
              Confirm Unpublished Grade Save
            </h3>
            <p className="card-description">
              You are about to save{" "}
              <strong>{pendingEntries.length}</strong> grade change
              {pendingEntries.length === 1 ? "" : "s"} for{" "}
              <strong>{selectedCourse?.courseName}</strong>.
            </p>
            {overwriteCount > 0 && (
              <p className="error-note">
                Warning: {overwriteCount} change
                {overwriteCount === 1 ? "" : "s"} will overwrite an existing
                grade. Saving via <code>sec.usp_AddGrade</code> sets{" "}
                <code>IsPublished = 0</code> and withdraws any previously
                published mark from student view until published in SQL Server.
              </p>
            )}
            <p className="scope-note">
              Multi-student saves execute <code>sec.usp_AddGrade</code> per
              student and are not atomic across all students.
            </p>
            <div className="modal-actions">
              <button
                type="button"
                className="secondary-button"
                onClick={() => setConfirmOpen(false)}
                disabled={saving}
              >
                Cancel
              </button>
              <button
                type="button"
                className="primary-button"
                onClick={() => void executeSave()}
                disabled={saving}
              >
                {saving ? "Saving..." : "Confirm & Save"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
