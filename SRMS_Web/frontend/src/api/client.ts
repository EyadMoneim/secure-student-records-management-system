import { ApiError } from "../types/api";

export interface HealthResponse {
  status: string;
}

export interface HealthCheckResult {
  connected: boolean;
  httpStatus: number | null;
  payload: HealthResponse | null;
  errorMessage: string | null;
}

interface ApiRequestOptions {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE";
  body?: unknown;
  csrfToken?: string | null;
  signal?: AbortSignal;
}

type UnauthorizedHandler = () => void;

let unauthorizedHandler: UnauthorizedHandler | null = null;

/**
 * Register a callback invoked when any authenticated /api/* call receives HTTP 401
 * (e.g., session expired or invalidated), so AuthContext clears stale UI state.
 */
export function setUnauthorizedHandler(
  handler: UnauthorizedHandler | null
): void {
  unauthorizedHandler = handler;
}

function extractErrorDetail(data: unknown, status: number): string {
  if (typeof data === "object" && data !== null && "detail" in data) {
    const rawDetail = (data as { detail?: unknown }).detail;
    if (typeof rawDetail === "string" && rawDetail.trim()) {
      return rawDetail;
    }
    if (Array.isArray(rawDetail) && rawDetail.length > 0) {
      const first = rawDetail[0];
      if (
        typeof first === "object" &&
        first !== null &&
        "msg" in first &&
        typeof (first as { msg?: unknown }).msg === "string"
      ) {
        return (first as { msg: string }).msg.replace(/^Value error,\s*/i, "");
      }
    }
  }
  return `Request failed with HTTP ${status}.`;
}

const API_BASE_URL = (import.meta.env.VITE_API_BASE_URL ?? "")
  .trim()
  .replace(/\/+$/, "");

/**
 * Resolve an API path against VITE_API_BASE_URL when configured (e.g., Vercel
 * production), or preserve the relative /api/* path for the local Vite proxy.
 */
export function buildApiUrl(path: string): string {
  const normalizedPath = path.startsWith("/") ? path : `/${path}`;
  return API_BASE_URL ? `${API_BASE_URL}${normalizedPath}` : normalizedPath;
}

/**
 * Shared fetch wrapper for /api/* calls (relative via Vite proxy locally, or
 * direct to VITE_API_BASE_URL in production). Never stores SQL credentials.
 */
export async function apiRequest<T>(
  path: string,
  options: ApiRequestOptions = {}
): Promise<T> {
  const { method = "GET", body, csrfToken, signal } = options;
  const url = buildApiUrl(path);
  const headers: Record<string, string> = {
    Accept: "application/json",
  };

  if (body !== undefined) {
    headers["Content-Type"] = "application/json";
  }

  if (csrfToken && method !== "GET") {
    headers["X-CSRF-Token"] = csrfToken;
  }

  let response: Response;
  try {
    response = await fetch(url, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
      credentials: "include",
      cache: "no-store",
      signal,
    });
  } catch (error: unknown) {
    if (error instanceof DOMException && error.name === "AbortError") {
      throw error;
    }
    throw new ApiError(
      "Unable to reach the server. Verify that the FastAPI backend is running.",
      0,
      true
    );
  }

  let data: unknown = null;
  const contentType = response.headers.get("content-type") ?? "";
  if (contentType.includes("application/json")) {
    try {
      data = await response.json();
    } catch {
      data = null;
    }
  }

  if (!response.ok) {
    if (
      response.status === 401 &&
      path !== "/api/auth/login" &&
      path !== "/api/auth/me" &&
      unauthorizedHandler
    ) {
      unauthorizedHandler();
    }
    throw new ApiError(extractErrorDetail(data, response.status), response.status);
  }

  return data as T;
}

/**
 * Calls the FastAPI health endpoint (relative via Vite proxy locally, or
 * direct to VITE_API_BASE_URL in production).
 */
export async function fetchHealth(signal?: AbortSignal): Promise<HealthCheckResult> {
  try {
    const response = await fetch(buildApiUrl("/api/health"), {
      method: "GET",
      headers: {
        Accept: "application/json",
      },
      cache: "no-store",
      signal,
    });

    const httpStatus = response.status;

    if (!response.ok) {
      return {
        connected: false,
        httpStatus,
        payload: null,
        errorMessage: `Unexpected HTTP status ${httpStatus} from /api/health.`,
      };
    }

    const data = (await response.json()) as Partial<HealthResponse>;
    if (data && data.status === "ok") {
      return {
        connected: true,
        httpStatus,
        payload: { status: data.status },
        errorMessage: null,
      };
    }

    return {
      connected: false,
      httpStatus,
      payload: null,
      errorMessage: "Backend responded without expected status 'ok'.",
    };
  } catch (error: unknown) {
    if (error instanceof DOMException && error.name === "AbortError") {
      throw error;
    }

    return {
      connected: false,
      httpStatus: null,
      payload: null,
      errorMessage:
        "Unable to reach /api/health. Verify that the FastAPI server is running on 127.0.0.1:8000.",
    };
  }
}
