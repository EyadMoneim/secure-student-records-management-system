export type UserRole = "Admin" | "Instructor" | "TA" | "Student" | "Guest";

export interface UserSession {
  username: string;
  role: UserRole;
  clearance: number;
  clearanceLabel: string;
  csrfToken: string;
}

export interface LoginCredentials {
  username: string;
  password: string;
}

export const ROLE_HOME_PATHS: Record<UserRole, string> = {
  Admin: "/admin",
  Instructor: "/instructor",
  TA: "/ta",
  Student: "/student",
  Guest: "/public/courses",
};
