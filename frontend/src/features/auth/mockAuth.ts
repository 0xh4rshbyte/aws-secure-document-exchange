import type { GetCurrentUserOutput } from "aws-amplify/auth";

export type MockRole = "SUBMITTER" | "REVIEWER" | "TENANT_ADMIN";

const MOCK_ROLE_STORAGE_KEY = "cloudsecure.localMockRole";

export const mockAuthEnabled =
  import.meta.env.DEV &&
  import.meta.env.MODE !== "test" &&
  import.meta.env.VITE_ENABLE_MOCK_AUTH === "true";

const mockUsers: Record<MockRole, GetCurrentUserOutput> = {
  SUBMITTER: {
    username: "alex.submitter",
    userId: "local-user-submitter",
    signInDetails: undefined,
  },
  REVIEWER: {
    username: "riley.reviewer",
    userId: "local-user-reviewer",
    signInDetails: undefined,
  },
  TENANT_ADMIN: {
    username: "taylor.admin",
    userId: "local-user-admin",
    signInDetails: undefined,
  },
};

export const mockRoles: MockRole[] = [
  "SUBMITTER",
  "REVIEWER",
  "TENANT_ADMIN",
];

export function getStoredMockRole(): MockRole | null {
  try {
    const role = sessionStorage.getItem(MOCK_ROLE_STORAGE_KEY);
    return role && mockRoles.includes(role as MockRole)
      ? (role as MockRole)
      : null;
  } catch {
    return null;
  }
}

export function storeMockRole(role: MockRole | null): void {
  try {
    if (role) {
      sessionStorage.setItem(MOCK_ROLE_STORAGE_KEY, role);
    } else {
      sessionStorage.removeItem(MOCK_ROLE_STORAGE_KEY);
    }
  } catch {
    // Mock authentication remains usable for the current page session.
  }
}

export function getMockUser(role: MockRole): GetCurrentUserOutput {
  return mockUsers[role];
}
