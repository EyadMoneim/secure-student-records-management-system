import type {
  MyRoleRequestItem,
  SubmitRoleRequestPayload,
  SubmitRoleRequestResponse,
} from "../types/domain";
import { apiRequest } from "./client";

export async function getMyRoleRequests(
  signal?: AbortSignal
): Promise<MyRoleRequestItem[]> {
  return apiRequest<MyRoleRequestItem[]>("/api/role-requests/me", {
    method: "GET",
    signal,
  });
}

export async function submitRoleRequest(
  payload: SubmitRoleRequestPayload,
  csrfToken: string
): Promise<SubmitRoleRequestResponse> {
  return apiRequest<SubmitRoleRequestResponse>("/api/role-requests", {
    method: "POST",
    body: payload,
    csrfToken,
  });
}
