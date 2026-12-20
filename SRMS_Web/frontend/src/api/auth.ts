import type { LoginCredentials, UserSession } from "../types/auth";
import { apiRequest } from "./client";

/**
 * Authenticate via POST /api/auth/login.
 * Pre-authentication request: does not send a session CSRF token (protected by Origin).
 */
export async function loginRequest(
  credentials: LoginCredentials
): Promise<UserSession> {
  return apiRequest<UserSession>("/api/auth/login", {
    method: "POST",
    body: credentials,
  });
}

/**
 * Bootstrap or refresh live role/clearance from SQL Server via GET /api/auth/me.
 */
export async function getMeRequest(signal?: AbortSignal): Promise<UserSession> {
  return apiRequest<UserSession>("/api/auth/me", {
    method: "GET",
    signal,
  });
}

/**
 * End the server-side session via POST /api/auth/logout with session CSRF token.
 */
export async function logoutRequest(csrfToken: string): Promise<{ ok: boolean }> {
  return apiRequest<{ ok: boolean }>("/api/auth/logout", {
    method: "POST",
    csrfToken,
  });
}
