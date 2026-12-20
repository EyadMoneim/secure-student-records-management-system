export interface PublicCourseItem {
  courseId: number;
  courseName: string;
  code: string;
  title: string;
  publicInfo: string;
}

export interface StudentProfile {
  studentId: number;
  studentNumber: string;
  fullName: string;
  email: string;
  phone: string;
  dob: string | null;
  department: string;
  clearanceLevel: number;
  clearanceLabel: string;
}

export interface StudentGradeItem {
  gradeId: number;
  courseId: number;
  courseName: string;
  courseCode: string;
  gradeValue: number;
  dateEntered: string | null;
  isPublished: boolean;
  publishedAt: string | null;
}

export interface StudentAttendanceItem {
  attendanceId: number;
  courseId: number;
  courseName: string;
  courseCode: string;
  status: boolean;
  dateRecorded: string | null;
}

export interface AttendanceByCourseItem {
  courseId: number;
  courseCode: string;
  courseName: string;
  presentCount: number;
  totalCount: number;
  attendanceRate: number;
}

export interface StudentSessionCounts {
  present: number;
  absent: number;
  total: number;
}

export interface StudentOverviewMetrics {
  coursesCount: number;
  attendanceRate: number;
  presentSessions: number;
  totalSessions: number;
  publishedGradesCount: number;
  publishedAverage: number | null;
}

export interface StudentOverviewResponse {
  profile: StudentProfile;
  metrics: StudentOverviewMetrics;
  attendanceByCourse: AttendanceByCourseItem[];
  sessionCounts: StudentSessionCounts;
  publishedGrades: StudentGradeItem[];
  attendance: StudentAttendanceItem[];
}

export type RequestableRole = "TA" | "Instructor";

export interface SubmitRoleRequestPayload {
  requestedRole: RequestableRole;
  reason: string;
  comments?: string | null;
}

export interface SubmitRoleRequestResponse {
  submitted: boolean;
  status: "Pending";
  requestedRole: string;
}

export interface MyRoleRequestItem {
  requestId: number;
  currentRole: string;
  requestedRole: string;
  reason: string;
  comments: string | null;
  status: string;
  dateSubmitted: string | null;
  reviewedBy: string | null;
  reviewedAt: string | null;
}

export interface CourseItem {
  courseId: number;
  courseName: string;
  code: string;
  title: string;
  description: string;
}

export interface StudentRosterItem {
  studentId: number;
  fullName: string;
  email: string;
  department: string;
}

export interface GradeRow {
  studentId: number;
  studentName: string;
  value: number | null;
  dateEntered: string | null;
}

export interface GradeEntryInput {
  studentId: number;
  gradeValue: number;
}

export interface GradeSavePayload {
  entries: GradeEntryInput[];
}

export interface GradeSaveResponse {
  savedCount: number;
  published: boolean;
  note: string;
}

export interface GradeStatsItem {
  courseId: number;
  gradeCount: number;
  studentCount: number;
  avgGrade: number;
  minGrade: number;
  maxGrade: number;
}

export interface AttendanceStatsItem {
  courseId: number;
  totalRecords: number;
  studentCount: number;
  presentCount: number;
  absentCount: number;
}

export interface AttendanceRow {
  studentId: number;
  studentName: string;
  present: boolean | null;
}

export interface AttendanceSaveRow {
  studentId: number;
  present: boolean;
}

export interface AttendanceSavePayload {
  date: string;
  rows: AttendanceSaveRow[];
}

export interface AttendanceSaveResponse {
  savedCount: number;
  date: string;
}

export interface AttendanceTrendPoint {
  date: string;
  label: string;
  presentCount: number;
  recordedCount: number;
  attendanceRate: number;
}

export interface AttendanceStatusBreakdown {
  present: number;
  absent: number;
  total: number;
}

export interface GradeBucketItem {
  label: string;
  count: number;
}

export interface ActivityItem {
  title: string;
  detail: string;
  timestamp: string | null;
}

export interface InstructorOverviewMetrics {
  assignedCoursesCount: number;
  studentsCount: number;
  classAverage: number | null;
  attendanceRate: number;
  sessionsCount: number;
  recordedToday: boolean;
}

export interface InstructorOverviewResponse {
  courses: CourseItem[];
  metrics: InstructorOverviewMetrics;
  gradeStats: GradeStatsItem[];
  attendanceStats: AttendanceStatsItem[];
  gradeDistribution: GradeBucketItem[];
  attendanceTrend: AttendanceTrendPoint[];
  recentActivity: ActivityItem[];
}

export interface TAOverviewMetrics {
  assignedCoursesCount: number;
  studentsCount: number;
  attendanceRate: number;
  presentCount: number;
  absentCount: number;
  sessionsCount: number;
}

export interface TAOverviewResponse {
  courses: CourseItem[];
  metrics: TAOverviewMetrics;
  attendanceStats: AttendanceStatsItem[];
  attendanceTrend: AttendanceTrendPoint[];
  statusBreakdown: AttendanceStatusBreakdown;
  rosterPreview: StudentRosterItem[];
  recentActivity: ActivityItem[];
}

export type DirectTargetRole = "Instructor" | "TA" | "Student";

export interface AdminUserItem {
  username: string;
  role: string;
  clearanceLevel: number;
  clearanceLabel: string;
  isActive: boolean;
  createdAt: string | null;
}

export interface CreateUserPayload {
  username: string;
  password: string;
  role: "Admin" | "Instructor" | "TA" | "Student" | "Guest";
  clearanceLevel: number;
}

export interface CreateUserResponse {
  created: boolean;
  username: string;
  role: string;
  clearanceLevel: number;
  clearanceLabel: string;
  dbaProvisioningRequired: boolean;
  notice: string;
}

export interface UpdateUserRolePayload {
  newRole: DirectTargetRole;
}

export interface UpdateUserRoleResponse {
  username: string;
  newRole: DirectTargetRole;
  warning: string | null;
}

export interface DeleteUserResponse {
  deleted: boolean;
  username: string;
  notice: string;
}

export interface PendingRoleRequestItem {
  requestId: number;
  username: string;
  currentRole: string;
  requestedRole: string;
  reason: string;
  comments: string | null;
  status: string;
  dateSubmitted: string | null;
  reviewedBy: string | null;
  reviewedAt: string | null;
}

export interface ReviewRoleRequestPayload {
  decision: "Approved" | "Denied";
  comments?: string | null;
}

export interface ReviewRoleRequestResponse {
  requestId: number;
  decision: "Approved" | "Denied";
  comments: string | null;
}

export interface RoleCountItem {
  role: string;
  count: number;
}

export interface CourseEnrollmentItem {
  courseId: number;
  courseCode: string;
  courseName: string;
  studentCount: number;
}

export interface WeeklyRequestPoint {
  day: string;
  count: number;
}

export interface AdminOverviewMetrics {
  totalUsers: number;
  rolesRepresented: number;
  studentsEnrolled: number;
  totalCourses: number;
  publicCoursesCount: number;
  pendingRequestsCount: number;
  oldestPendingDate: string | null;
}

export interface AdminOverviewResponse {
  metrics: AdminOverviewMetrics;
  usersByRole: RoleCountItem[];
  enrollmentByCourse: CourseEnrollmentItem[];
  requestsThisWeek: WeeklyRequestPoint[];
  recentActivity: ActivityItem[];
}
