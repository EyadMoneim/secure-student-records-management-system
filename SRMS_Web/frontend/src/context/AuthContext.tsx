import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import { getMeRequest, loginRequest, logoutRequest } from "../api/auth";
import { setUnauthorizedHandler } from "../api/client";
import { ApiError } from "../types/api";
import type { LoginCredentials, UserSession } from "../types/auth";

export type AuthStatus = "loading" | "authenticated" | "unauthenticated";

interface AuthContextValue {
  status: AuthStatus;
  user: UserSession | null;
  csrfToken: string | null;
  login: (credentials: LoginCredentials) => Promise<UserSession>;
  logout: () => Promise<void>;
  refreshSession: () => Promise<UserSession | null>;
}

const AuthContext = createContext<AuthContextValue | undefined>(undefined);

/**
 * Holds authenticated user metadata and CSRF token strictly in React memory.
 * Never persists credentials or tokens to localStorage or sessionStorage.
 */
export function AuthProvider({ children }: { children: ReactNode }) {
  const [status, setStatus] = useState<AuthStatus>("loading");
  const [user, setUser] = useState<UserSession | null>(null);

  const refreshSession = useCallback(
    async (signal?: AbortSignal): Promise<UserSession | null> => {
      try {
        const session = await getMeRequest(signal);
        if (signal?.aborted) {
          return null;
        }
        setUser(session);
        setStatus("authenticated");
        return session;
      } catch (error: unknown) {
        if (error instanceof DOMException && error.name === "AbortError") {
          return null;
        }
        if (error instanceof ApiError && error.status === 401) {
          setUser(null);
          setStatus("unauthenticated");
          return null;
        }
        setUser(null);
        setStatus("unauthenticated");
        return null;
      }
    },
    []
  );

  useEffect(() => {
    setUnauthorizedHandler(() => {
      setUser(null);
      setStatus("unauthenticated");
    });
    return () => setUnauthorizedHandler(null);
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void refreshSession(controller.signal);
    return () => controller.abort();
  }, [refreshSession]);

  const login = useCallback(
    async (credentials: LoginCredentials): Promise<UserSession> => {
      const session = await loginRequest(credentials);
      setUser(session);
      setStatus("authenticated");
      return session;
    },
    []
  );

  const logout = useCallback(async (): Promise<void> => {
    const token = user?.csrfToken ?? null;
    try {
      if (token) {
        await logoutRequest(token);
      }
    } finally {
      setUser(null);
      setStatus("unauthenticated");
    }
  }, [user]);

  const value = useMemo<AuthContextValue>(
    () => ({
      status,
      user,
      csrfToken: user?.csrfToken ?? null,
      login,
      logout,
      refreshSession: () => refreshSession(),
    }),
    [status, user, login, logout, refreshSession]
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthContextValue {
  const ctx = useContext(AuthContext);
  if (!ctx) {
    throw new Error("useAuth must be used inside AuthProvider.");
  }
  return ctx;
}
