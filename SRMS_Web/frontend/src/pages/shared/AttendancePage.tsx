import { useCallback, useEffect, useMemo, useState } from "react";
import { useSearchParams } from "react-router-dom";
import {
  getAssignedCourses,
  getCourseAttendance,
  saveCourseAttendance,
} from "../../api/courses";
import { ErrorBanner } from "../../components/common/ErrorBanner";
import { HeroBanner } from "../../components/common/HeroBanner";
import { LoadingState } from "../../components/common/LoadingState";
import { SecretBanner } from "../../components/common/SecretBanner";
import { StatCard } from "../../components/common/StatCard";
import { StatusBadge } from "../../components/common/StatusBadge";
import { Toast } from "../../components/common/Toast";
import { useAuth } from "../../context/AuthContext";
import { ApiError } from "../../types/api";
import type { AttendanceRow, CourseItem } from "../../types/domain";

type AttendanceChoice = "unmarked" | "present" | "absent";

function getLocalTodayIso(): string {
  const now = new Date();
  const year = now.getFullYear();
  const month = String(now.getMonth() + 1).padStart(2, "0");
  const day = String(now.getDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

export function AttendancePage() {
  const { user, csrfToken } = useAuth();
  const [searchParams, setSearchParams] = useSearchParams();
  const todayIso = useMemo(() => getLocalTodayIso(), []);

  const [courses, setCourses] = useState<CourseItem[]>([]);
  const [selectedCourseId, setSelectedCourseId] = useState<number | null>(null);
  const [selectedDate, setSelectedDate] = useState<string>(todayIso);
  const [roster, setRoster] = useState<AttendanceRow[]>([]);
  const [choices, setChoices] = useState<Record<number, AttendanceChoice>>({});

  const [loadingCourses, setLoadingCourses] = useState(true);
  const [loadingRoster, setLoadingRoster] = useState(false);
  const [saving, setSaving] = useState(false);
  const [confirmOpen, setConfirmOpen] = useState(false);

  const [coursesError, setCoursesError] = useState<string | null>(null);
  const [rosterError, setRosterError] = useState<string | null>(null);
  const [validationError, setValidationError] = useState<string | null>(null);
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

  const loadRoster = useCallback(
    async (courseId: number, dateStr: string, signal?: AbortSignal) => {
      if (!dateStr || dateStr > todayIso) {
        setRosterError("Future attendance dates are not allowed.");
        setRoster([]);
        setChoices({});
        return;
      }

      setLoadingRoster(true);
      setRosterError(null);
      setValidationError(null);
      try {
        const data = await getCourseAttendance(courseId, dateStr, signal);
        if (!signal?.aborted) {
          setRoster(data);
          const nextChoices: Record<number, AttendanceChoice> = {};
          for (const row of data) {
            nextChoices[row.studentId] =
              row.present === null
                ? "unmarked"
                : row.present
                  ? "present"
                  : "absent";
          }
          setChoices(nextChoices);
        }
      } catch (err: unknown) {
        if (err instanceof DOMException && err.name === "AbortError") {
          return;
        }
        setRoster([]);
        setChoices({});
        setRosterError(
          err instanceof ApiError
            ? err.detail
            : "Unable to load the attendance roster for this date."
        );
      } finally {
        if (!signal?.aborted) {
          setLoadingRoster(false);
        }
      }
    },
    [todayIso]
  );

  useEffect(() => {
    if (selectedCourseId === null) {
      setRoster([]);
      setChoices({});
      return;
    }
    const controller = new AbortController();
    void loadRoster(selectedCourseId, selectedDate, controller.signal);
    return () => controller.abort();
  }, [selectedCourseId, selectedDate, loadRoster]);

  const counts = useMemo(() => {
    let present = 0;
    let absent = 0;
    let unmarked = 0;
    for (const row of roster) {
      const state = choices[row.studentId] ?? "unmarked";
      if (state === "present") present += 1;
      else if (state === "absent") absent += 1;
      else unmarked += 1;
    }
    return { present, absent, unmarked };
  }, [roster, choices]);

  const handleSelectCourse = (courseId: number) => {
    setSelectedCourseId(courseId);
    setSearchParams({ courseId: String(courseId) }, { replace: true });
    setToast(null);
  };

  const handleDateChange = (nextDate: string) => {
    setValidationError(null);
    setToast(null);
    if (!nextDate) {
      return;
    }
    if (nextDate > todayIso) {
      setValidationError("Future attendance dates are not allowed.");
      return;
    }
    setSelectedDate(nextDate);
  };

  const prepareSave = () => {
    setValidationError(null);
    setToast(null);

    if (!selectedDate || selectedDate > todayIso) {
      setValidationError("Select today or a past date before saving.");
      return;
    }

    if (counts.present + counts.absent === 0) {
      setValidationError(
        "Mark at least one student as Present or Absent before saving."
      );
      return;
    }

    setConfirmOpen(true);
  };

  const executeSave = async () => {
    if (selectedCourseId === null || !csrfToken) {
      setConfirmOpen(false);
      return;
    }

    const payloadRows = roster
      .map((row) => {
        const state = choices[row.studentId] ?? "unmarked";
        if (state === "unmarked") {
          return null;
        }
        return {
          studentId: row.studentId,
          present: state === "present",
        };
      })
      .filter(
        (item): item is { studentId: number; present: boolean } => item !== null
      );

    if (payloadRows.length === 0) {
      setConfirmOpen(false);
      return;
    }

    setSaving(true);
    setValidationError(null);
    try {
      const response = await saveCourseAttendance(
        selectedCourseId,
        {
          date: selectedDate,
          rows: payloadRows,
        },
        csrfToken
      );
      setConfirmOpen(false);
      setToast({
        message: `Attendance saved atomically for ${response.savedCount} student(s) on ${response.date}.`,
        tone: "success",
      });
      await loadRoster(selectedCourseId, selectedDate);
    } catch (err: unknown) {
      setConfirmOpen(false);
      const message =
        err instanceof ApiError
          ? err.detail
          : "Unable to save attendance right now.";
      setValidationError(message);
      setToast({ message, tone: "error" });
    } finally {
      setSaving(false);
    }
  };

  const selectedCourse =
    courses.find((c) => c.courseId === selectedCourseId) ?? null;

  return (
    <div className="shell-content">
      <HeroBanner
        title="Attendance Management"
        subtitle="Review and record daily student attendance atomically via sec.usp_SaveAttendanceRoster."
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

      {coursesError && (
        <ErrorBanner
          message={coursesError}
          onRetry={() => void loadCourses()}
        />
      )}

      {loadingCourses ? (
        <LoadingState
          variant="table"
          message="Loading your assigned courses..."
        />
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
                <label htmlFor="attendance-course" className="form-label">
                  Course
                </label>
                <select
                  id="attendance-course"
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
                <label htmlFor="attendance-date" className="form-label">
                  Attendance Date (today or past)
                </label>
                <input
                  id="attendance-date"
                  type="date"
                  className="form-input"
                  max={todayIso}
                  value={selectedDate}
                  onChange={(e) => handleDateChange(e.target.value)}
                  disabled={saving}
                />
              </div>
            </div>
          </section>

          <div className="three-col-grid">
            <StatCard
              label="Present"
              value={String(counts.present)}
              note="marked present"
              surface="mint"
            />
            <StatCard
              label="Absent"
              value={String(counts.absent)}
              note="marked absent"
              surface="cream"
            />
            <StatCard
              label="Not Recorded"
              value={String(counts.unmarked)}
              note="still unmarked"
              surface="lavender"
            />
          </div>

          <section className="status-card">
            <div className="section-header-row">
              <div>
                <h2 className="section-heading">
                  {selectedCourse?.courseName ?? "Attendance Roster"} &mdash;{" "}
                  {selectedDate}
                </h2>
                <p className="card-description" style={{ marginBottom: 0 }}>
                  {roster.length} student{roster.length === 1 ? "" : "s"} on
                  roster.
                </p>
              </div>
            </div>

            <SecretBanner message="SECRET — attendance records are classified. Copying and export are disabled in the UI." />

            {rosterError && selectedCourseId !== null && (
              <ErrorBanner
                message={rosterError}
                onRetry={() => void loadRoster(selectedCourseId, selectedDate)}
              />
            )}

            {loadingRoster ? (
              <LoadingState
                variant="table"
                message="Loading attendance roster..."
              />
            ) : !rosterError ? (
              <>
                {roster.length === 0 ? (
                  <div className="empty-state-box">
                    <p className="empty-state-text">
                      No students found in this course roster.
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
                          <th>Attendance Marking</th>
                          <th className="text-right">Status</th>
                        </tr>
                      </thead>
                      <tbody>
                        {roster.map((row) => {
                          const choice = choices[row.studentId] ?? "unmarked";
                          const setChoice = (next: AttendanceChoice) =>
                            setChoices((prev) => ({
                              ...prev,
                              [row.studentId]: next,
                            }));

                          return (
                            <tr key={row.studentId}>
                              <td>
                                <code>{row.studentId}</code>
                              </td>
                              <td>
                                <strong>{row.studentName}</strong>
                              </td>
                              <td>
                                <div
                                  className="attendance-segmented"
                                  role="group"
                                  aria-label={`Attendance for ${row.studentName}`}
                                >
                                  <button
                                    type="button"
                                    className={
                                      choice === "present"
                                        ? "attendance-choice-btn attendance-choice-btn--present"
                                        : "attendance-choice-btn"
                                    }
                                    aria-pressed={choice === "present"}
                                    onClick={() => setChoice("present")}
                                    disabled={saving}
                                  >
                                    Present
                                  </button>
                                  <button
                                    type="button"
                                    className={
                                      choice === "absent"
                                        ? "attendance-choice-btn attendance-choice-btn--absent"
                                        : "attendance-choice-btn"
                                    }
                                    aria-pressed={choice === "absent"}
                                    onClick={() => setChoice("absent")}
                                    disabled={saving}
                                  >
                                    Absent
                                  </button>
                                  <button
                                    type="button"
                                    className={
                                      choice === "unmarked"
                                        ? "attendance-choice-btn attendance-choice-btn--unmarked"
                                        : "attendance-choice-btn"
                                    }
                                    aria-pressed={choice === "unmarked"}
                                    onClick={() => setChoice("unmarked")}
                                    disabled={saving}
                                  >
                                    Unmarked
                                  </button>
                                </div>
                              </td>
                              <td className="text-right">
                                <StatusBadge
                                  label={
                                    choice === "present"
                                      ? "Present"
                                      : choice === "absent"
                                        ? "Absent"
                                        : "Unmarked"
                                  }
                                  variant={
                                    choice === "present"
                                      ? "success"
                                      : choice === "absent"
                                        ? "danger"
                                        : "warning"
                                  }
                                />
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
                    Only students marked Present or Absent are saved in one
                    atomic SQL transaction.
                  </p>
                  <button
                    type="button"
                    className="primary-button"
                    onClick={prepareSave}
                    disabled={saving || roster.length === 0}
                  >
                    {saving ? "Saving..." : "Save Attendance for Date"}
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
          aria-labelledby="confirm-attendance-save-title"
          onClick={(e) => {
            if (e.target === e.currentTarget && !saving) setConfirmOpen(false);
          }}
        >
          <div className="modal-card">
            <h3 id="confirm-attendance-save-title" className="section-heading">
              Confirm Attendance Save
            </h3>
            <p className="card-description">
              Save attendance for{" "}
              <strong>{selectedCourse?.courseName}</strong> on{" "}
              <strong>{selectedDate}</strong>?
            </p>
            <ul className="details-list">
              <li className="details-row">
                <span className="details-key">Present</span>
                <span className="details-value">{counts.present}</span>
              </li>
              <li className="details-row">
                <span className="details-key">Absent</span>
                <span className="details-value">{counts.absent}</span>
              </li>
              <li className="details-row">
                <span className="details-key">Unmarked (skipped)</span>
                <span className="details-value">{counts.unmarked}</span>
              </li>
            </ul>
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
