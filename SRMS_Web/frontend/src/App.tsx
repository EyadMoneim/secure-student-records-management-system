import { BrowserRouter, Navigate, Route, Routes } from "react-router-dom";
import { AppShell } from "./components/layout/AppShell";
import { ProtectedRoute } from "./components/layout/ProtectedRoute";
import { AuthProvider, useAuth } from "./context/AuthContext";
import { ForbiddenPage } from "./pages/ForbiddenPage";
import { LoginPage } from "./pages/LoginPage";
import { AdminOverviewPage } from "./pages/admin/AdminOverviewPage";
import { AdminRoleRequestsPage } from "./pages/admin/AdminRoleRequestsPage";
import { AdminUsersPage } from "./pages/admin/AdminUsersPage";
import { GradebookPage } from "./pages/instructor/GradebookPage";
import { InstructorOverviewPage } from "./pages/instructor/InstructorOverviewPage";
import { AttendancePage } from "./pages/shared/AttendancePage";
import { CoursesPage } from "./pages/shared/CoursesPage";
import { DevelopersPage } from "./pages/shared/DevelopersPage";
import { PublicCatalogPage } from "./pages/shared/PublicCatalogPage";
import { RoleUpgradePage } from "./pages/shared/RoleUpgradePage";
import { StudentOverviewPage } from "./pages/student/StudentOverviewPage";
import { StudentProfilePage } from "./pages/student/StudentProfilePage";
import { TAOverviewPage } from "./pages/ta/TAOverviewPage";
import { ROLE_HOME_PATHS } from "./types/auth";

function RoleHomeRedirect() {
  const { user } = useAuth();
  if (!user) {
    return <Navigate to="/login" replace />;
  }
  return <Navigate to={ROLE_HOME_PATHS[user.role]} replace />;
}

export function App() {
  return (
    <BrowserRouter>
      <AuthProvider>
        <Routes>
          <Route path="/login" element={<LoginPage />} />

          <Route element={<ProtectedRoute />}>
            <Route element={<AppShell />}>
              <Route path="/" element={<RoleHomeRedirect />} />

              <Route element={<ProtectedRoute allowedRoles={["Admin"]} />}>
                <Route path="/admin" element={<AdminOverviewPage />} />
                <Route path="/admin/users" element={<AdminUsersPage />} />
                <Route
                  path="/admin/requests"
                  element={<AdminRoleRequestsPage />}
                />
              </Route>

              <Route element={<ProtectedRoute allowedRoles={["Instructor"]} />}>
                <Route
                  path="/instructor"
                  element={<InstructorOverviewPage />}
                />
              </Route>

              <Route element={<ProtectedRoute allowedRoles={["TA"]} />}>
                <Route path="/ta" element={<TAOverviewPage />} />
              </Route>

              <Route
                element={
                  <ProtectedRoute allowedRoles={["Admin", "Instructor", "TA"]} />
                }
              >
                <Route path="/courses" element={<CoursesPage />} />
                <Route path="/attendance" element={<AttendancePage />} />
              </Route>

              <Route
                element={
                  <ProtectedRoute allowedRoles={["Admin", "Instructor"]} />
                }
              >
                <Route path="/grades" element={<GradebookPage />} />
              </Route>

              <Route element={<ProtectedRoute allowedRoles={["Student"]} />}>
                <Route path="/student" element={<StudentOverviewPage />} />
                <Route path="/student/profile" element={<StudentProfilePage />} />
              </Route>

              <Route element={<ProtectedRoute allowedRoles={["Student", "TA"]} />}>
                <Route path="/role-upgrade" element={<RoleUpgradePage />} />
              </Route>

              <Route
                element={
                  <ProtectedRoute
                    allowedRoles={["Admin", "Instructor", "TA", "Student", "Guest"]}
                  />
                }
              >
                <Route path="/public/courses" element={<PublicCatalogPage />} />
                <Route path="/developers" element={<DevelopersPage />} />
              </Route>

              <Route path="/forbidden" element={<ForbiddenPage />} />
            </Route>
          </Route>

          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </AuthProvider>
    </BrowserRouter>
  );
}

export default App;
