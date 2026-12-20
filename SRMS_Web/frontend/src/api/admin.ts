import type {
  AdminOverviewResponse,
  AdminUserItem,
  CreateUserPayload,
  CreateUserResponse,
  DeleteUserResponse,
  PendingRoleRequestItem,
  ReviewRoleRequestPayload,
  ReviewRoleRequestResponse,
  UpdateUserRolePayload,
  UpdateUserRoleResponse,
} from "../types/domain";
import { apiRequest } from "./client";

export async function getAdminOverview(
  signal?: AbortSignal
): Promise<AdminOverviewResponse> {
  return apiRequest<AdminOverviewResponse>("/api/admin/overview", {
    method: "GET",
    signal,
  });
}

export async function getAdminUsers(
  params?: { search?: string; role?: string },
  signal?: AbortSignal
): Promise<AdminUserItem[]> {
  const qs = new URLSearchParams();
  if (params?.search?.trim()) {
    qs.set("search", params.search.trim());
  }
  if (params?.role && params.role !== "All") {
    qs.set("role", params.role);
  }
  const suffix = qs.toString() ? `?${qs.toString()}` : "";
  return apiRequest<AdminUserItem[]>(`/api/admin/users${suffix}`, {
    method: "GET",
    signal,
  });
}

export async function createAdminUser(
  payload: CreateUserPayload,
  csrfToken: string
): Promise<CreateUserResponse> {
  return apiRequest<CreateUserResponse>("/api/admin/users", {
    method: "POST",
    body: payload,
    csrfToken,
  });
}

export async function updateAdminUserRole(
  username: string,
  payload: UpdateUserRolePayload,
  csrfToken: string
): Promise<UpdateUserRoleResponse> {
  return apiRequest<UpdateUserRoleResponse>(
    `/api/admin/users/${encodeURIComponent(username)}/role`,
    {
      method: "PATCH",
      body: payload,
      csrfToken,
    }
  );
}

export async function deleteAdminUser(
  username: string,
  csrfToken: string
): Promise<DeleteUserResponse> {
  return apiRequest<DeleteUserResponse>(
    `/api/admin/users/${encodeURIComponent(username)}`,
    {
      method: "DELETE",
      csrfToken,
    }
  );
}

export async function getPendingRoleRequests(
  signal?: AbortSignal
): Promise<PendingRoleRequestItem[]> {
  return apiRequest<PendingRoleRequestItem[]>(
    "/api/admin/role-requests/pending",
    {
      method: "GET",
      signal,
    }
  );
}

export async function reviewRoleRequest(
  requestId: number,
  payload: ReviewRoleRequestPayload,
  csrfToken: string
): Promise<ReviewRoleRequestResponse> {
  return apiRequest<ReviewRoleRequestResponse>(
    `/api/admin/role-requests/${encodeURIComponent(requestId)}/review`,
    {
      method: "POST",
      body: payload,
      csrfToken,
    }
  );
}
