import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { render, screen, waitFor } from "@testing-library/react";
import { MemoryRouter, Route, Routes } from "react-router-dom";
import { beforeEach, describe, expect, it, vi } from "vitest";

import AcceptInvitationPage from "../AcceptInvitationPage";
import { useAuth } from "../../features/auth/useAuth";
import { invitationService } from "../../lib/apiServices";

vi.mock("../../features/auth/useAuth", () => ({
  useAuth: vi.fn(),
}));

vi.mock("../../lib/apiServices", () => ({
  invitationService: {
    create: vi.fn(),
    list: vi.fn(),
    revoke: vi.fn(),
    accept: vi.fn(),
  },
}));

const mockUseAuth = vi.mocked(useAuth);

function renderPage(path = "/invitations/accept?token=test-token") {
  const queryClient = new QueryClient({
    defaultOptions: {
      queries: { retry: false, gcTime: 0 },
      mutations: { retry: false },
    },
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <MemoryRouter initialEntries={[path]}>
        <Routes>
          <Route
            path="/invitations/accept"
            element={<AcceptInvitationPage />}
          />
          <Route path="/" element={<h1>Workspace dashboard</h1>} />
          <Route path="/login" element={<h1>Login destination</h1>} />
          <Route path="/signup" element={<h1>Signup destination</h1>} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );
}

function setAuthStatus(status: "loading" | "authenticated" | "unauthenticated") {
  mockUseAuth.mockReturnValue({
    status,
    user: status === "authenticated"
      ? { userId: "user-123", username: "user-123" } as NonNullable<ReturnType<typeof useAuth>["user"]>
      : null,
    error: null,
    refreshSession: vi.fn(),
    logout: vi.fn(),
    isMockMode: false,
    mockRole: null,
    switchMockRole: vi.fn(),
  });
}

beforeEach(() => {
  vi.clearAllMocks();
  setAuthStatus("unauthenticated");

  vi.mocked(invitationService.accept).mockResolvedValue({
    tenant_id: "tenant-123",
    role: "SUBMITTER",
    status: "ACTIVE",
    accepted_at: "2026-12-02T10:00:00Z",
  });
});

describe("AcceptInvitationPage", () => {
  it("shows an invalid-link message when the token is missing", () => {
    renderPage("/invitations/accept");

    expect(
      screen.getByRole("heading", { name: "Invalid invitation link" }),
    ).toBeInTheDocument();

    expect(invitationService.accept).not.toHaveBeenCalled();
  });

  it("asks unauthenticated users to sign in or create an account", () => {
    renderPage();

    expect(
      screen.getByRole("heading", { name: "Accept workspace invitation" }),
    ).toBeInTheDocument();

    expect(screen.getByRole("link", { name: "Sign in to accept" })).toHaveAttribute(
      "href",
      "/login",
    );

    expect(screen.getByRole("link", { name: "Create an account" })).toHaveAttribute(
      "href",
      expect.stringContaining("/signup?returnTo="),
    );

    expect(invitationService.accept).not.toHaveBeenCalled();
  });

  it("shows a session-checking state while authentication is loading", () => {
    setAuthStatus("loading");

    renderPage();

    expect(
      screen.getByText("Checking your secure session..."),
    ).toBeInTheDocument();

    expect(invitationService.accept).not.toHaveBeenCalled();
  });

  it("accepts the invitation when the user is authenticated", async () => {
    setAuthStatus("authenticated");

    renderPage();

    expect(
      await screen.findByRole("heading", { name: "Workspace dashboard" }),
    ).toBeInTheDocument();

    expect(invitationService.accept).toHaveBeenCalledWith({
      token: "test-token",
    });
  });

  it("displays the backend error when acceptance fails", async () => {
    setAuthStatus("authenticated");

    vi.mocked(invitationService.accept).mockRejectedValue(
      new Error("The invitation has expired."),
    );

    renderPage();

    expect(
      await screen.findByRole("heading", { name: "Invitation not accepted" }),
    ).toBeInTheDocument();

    expect(screen.getByRole("alert")).toHaveTextContent(
      "The invitation has expired.",
    );

    expect(screen.getByRole("button", { name: "Try again" })).toBeInTheDocument();
  });

  it("allows the recipient to retry after a failed acceptance request", async () => {
    setAuthStatus("authenticated");

    vi.mocked(invitationService.accept)
      .mockRejectedValueOnce(new Error("Temporary network error"))
      .mockResolvedValueOnce({
        tenant_id: "tenant-123",
        role: "SUBMITTER",
        status: "ACTIVE",
        accepted_at: "2026-12-02T10:00:00Z",
      });

    renderPage();

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Temporary network error",
    );

    screen.getByRole("button", { name: "Try again" }).click();

    await waitFor(() => {
      expect(invitationService.accept).toHaveBeenCalledTimes(2);
    });

    expect(
      await screen.findByRole("heading", { name: "Workspace dashboard" }),
    ).toBeInTheDocument();
  });
});
