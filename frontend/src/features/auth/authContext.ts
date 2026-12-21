import { createContext } from "react";
import type { GetCurrentUserOutput } from "aws-amplify/auth";
import type { MockRole } from "./mockAuth";

export type AuthStatus =
  | "loading"
  | "authenticated"
  | "unauthenticated"
  | "error";

export interface AuthContextValue {
  status: AuthStatus;
  user: GetCurrentUserOutput | null;
  error: string | null;
  isMockMode: boolean;
  mockRole: MockRole | null;
  refreshSession: () => Promise<void>;
  logout: () => Promise<void>;
  switchMockRole: (role: MockRole) => Promise<void>;
}

export const AuthContext = createContext<AuthContextValue | undefined>(
  undefined,
);
