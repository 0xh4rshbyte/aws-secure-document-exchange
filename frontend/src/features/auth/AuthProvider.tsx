import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";
import {
  fetchAuthSession,
  getCurrentUser,
  signOut,
  type GetCurrentUserOutput,
} from "aws-amplify/auth";
import { Hub } from "aws-amplify/utils";
import { amplifyConfigured } from "../../lib/amplify";
import { AuthContext, type AuthStatus } from "./authContext";
import { queryClient } from "../../lib/queryClient";
import {
  getMockUser,
  getStoredMockRole,
  mockAuthEnabled,
  storeMockRole,
  type MockRole,
} from "./mockAuth";

export function AuthProvider({ children }: { children: ReactNode }) {
  const [mockRole, setMockRole] = useState<MockRole | null>(
    () => (mockAuthEnabled ? getStoredMockRole() : null),
  );
  const [status, setStatus] = useState<AuthStatus>(() =>
    mockAuthEnabled
      ? mockRole
        ? "authenticated"
        : "unauthenticated"
      : "loading",
  );
  const [user, setUser] = useState<GetCurrentUserOutput | null>(() =>
    mockAuthEnabled && mockRole ? getMockUser(mockRole) : null,
  );
  const [error, setError] = useState<string | null>(null);
  const authenticatedUserIdRef = useRef<string | null>(
    mockAuthEnabled && mockRole ? getMockUser(mockRole).userId : null,
  );
  const authOperationRef = useRef(0);

  const refreshSession = useCallback(async () => {
    const operation = ++authOperationRef.current;

    if (mockAuthEnabled) {
      const role = getStoredMockRole();
      queryClient.clear();
      authenticatedUserIdRef.current = role ? getMockUser(role).userId : null;
      setMockRole(role);
      setUser(role ? getMockUser(role) : null);
      setError(null);
      setStatus(role ? "authenticated" : "unauthenticated");
      return;
    }

    if (!amplifyConfigured) {
      queryClient.clear();
      authenticatedUserIdRef.current = null;
      setUser(null);
      setError(null);
      setStatus("unauthenticated");
      return;
    }

    try {
      const session = await fetchAuthSession();
      if (operation !== authOperationRef.current) return;
      const accessToken = session.tokens?.accessToken;

      if (!accessToken) {
        queryClient.clear();
        authenticatedUserIdRef.current = null;
        setUser(null);
        setError(null);
        setStatus("unauthenticated");
        return;
      }

      const scopeClaim = accessToken.payload.scope;
      const scopes =
        typeof scopeClaim === "string" ? scopeClaim.split(" ") : [];

      if (!scopes.includes("cloudsec-api/access")) {
        queryClient.clear();
        authenticatedUserIdRef.current = null;
        setUser(null);
        setStatus("error");
        setError(
          "Your Cognito access token is missing the required cloudsec-api/access scope.",
        );
        return;
      }

      const currentUser = await getCurrentUser();
      if (operation !== authOperationRef.current) return;

      if (
        authenticatedUserIdRef.current !== null &&
        authenticatedUserIdRef.current !== currentUser.userId
      ) {
        queryClient.clear();
      }

      authenticatedUserIdRef.current = currentUser.userId;

      setUser(currentUser);
      setError(null);
      setStatus("authenticated");
    } catch {
      if (operation !== authOperationRef.current) return;

      queryClient.clear();
      authenticatedUserIdRef.current = null;
      setUser(null);
      setError(null);
      setStatus("unauthenticated");
    }
  }, []);

  const switchMockRole = useCallback(async (role: MockRole) => {
    if (!mockAuthEnabled) {
      throw new Error("Local mock authentication is not enabled.");
    }

    authOperationRef.current += 1;
    storeMockRole(role);
    queryClient.clear();
    const mockUser = getMockUser(role);
    authenticatedUserIdRef.current = mockUser.userId;
    setMockRole(role);
    setUser(mockUser);
    setError(null);
    setStatus("authenticated");
  }, []);

  const logout = useCallback(async () => {
    const operation = ++authOperationRef.current;

    if (mockAuthEnabled) {
      storeMockRole(null);
      queryClient.clear();
      authenticatedUserIdRef.current = null;
      setMockRole(null);
      setUser(null);
      setError(null);
      setStatus("unauthenticated");
      return;
    }

    try {
      await signOut();

      if (operation !== authOperationRef.current) return;

      authenticatedUserIdRef.current = null;
      queryClient.clear();
      setUser(null);
      setError(null);
      setStatus("unauthenticated");
    } catch {
      if (operation === authOperationRef.current) {
        setError("Unable to sign out. Please try again.");
      }

      throw new Error("Sign-out failed");
    }
  }, []);

  useEffect(() => {
    if (mockAuthEnabled) {
      return;
    }

    const stopListening = Hub.listen("auth", ({ payload }) => {
      const event = payload.event;

      if (
        event === "signedIn" ||
        event === "signInWithRedirect" ||
        event === "tokenRefresh"
      ) {
        void refreshSession();
      }

      if (event === "signedOut") {
        authOperationRef.current += 1;
        authenticatedUserIdRef.current = null;
        queryClient.clear();
        setUser(null);
        setError(null);
        setStatus("unauthenticated");
      }

      if (event === "signInWithRedirect_failure") {
        authOperationRef.current += 1;
        authenticatedUserIdRef.current = null;
        queryClient.clear();
        setUser(null);
        setError("Cognito sign-in failed. Please try again.");
        setStatus("unauthenticated");
      }
    });

    const initialRefreshTimeout = window.setTimeout(() => {
      void refreshSession();
    }, 0);

    return () => {
      window.clearTimeout(initialRefreshTimeout);
      stopListening();
    };
  }, [refreshSession]);

  const value = useMemo(
    () => ({
      status,
      user,
      error,
      isMockMode: mockAuthEnabled,
      mockRole,
      refreshSession,
      logout,
      switchMockRole,
    }),
    [
      status,
      user,
      error,
      mockRole,
      refreshSession,
      logout,
      switchMockRole,
    ],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}
