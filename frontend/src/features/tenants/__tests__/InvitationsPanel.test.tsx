import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";

import type { InvitationListItem } from "../../../types/api";
import { invitationService } from "../../../lib/apiServices";
import InvitationsPanel from "../InvitationsPanel";

vi.mock("../../../lib/apiServices", () => ({
  invitationService: {
    list: vi.fn(),
    create: vi.fn(),
    revoke: vi.fn(),
    accept: vi.fn(),
  },
}));

const TENANT_ID = "tenant-test";

const invitation: InvitationListItem = {
  invitation_id: "invite-123",
  tenant_id: TENANT_ID,
  email: "reviewer@example.com",
  role: "REVIEWER",
  status: "PENDING",
  created_by: "admin-123",
  created_at: "2026-12-01T10:00:00Z",
  expires_at: "2026-12-08T10:00:00Z",
  accepted_at: null,
  revoked_at: null,
};

function renderPanel() {
  const queryClient = new QueryClient({
    defaultOptions: {
      queries: { retry: false, gcTime: 0 },
      mutations: { retry: false },
    },
  });

  return render(
    <QueryClientProvider client={queryClient}>
      <InvitationsPanel tenantId={TENANT_ID} />
    </QueryClientProvider>,
  );
}

beforeEach(() => {
  vi.clearAllMocks();

  vi.mocked(invitationService.list).mockResolvedValue({
    items: [invitation],
    next_cursor: null,
  });

  vi.mocked(invitationService.create).mockResolvedValue({
    invitation_id: "invite-new",
    tenant_id: TENANT_ID,
    email: "new@example.com",
    role: "SUBMITTER",
    status: "PENDING",
    created_at: "2026-12-02T10:00:00Z",
    expires_at: "2026-12-09T10:00:00Z",
    token: "one-time-secret-token",
  });

  vi.mocked(invitationService.revoke).mockResolvedValue({
    invitation_id: "invite-123",
    tenant_id: TENANT_ID,
    status: "REVOKED",
    updated_at: "2026-12-02T10:00:00Z",
  });
});

describe("InvitationsPanel", () => {
  it("loads and displays invitation history", async () => {
    renderPanel();

    expect(await screen.findByText("reviewer@example.com")).toBeInTheDocument();
    expect(screen.getByText("REVIEWER")).toBeInTheDocument();
    expect(screen.getByText("PENDING")).toBeInTheDocument();

    expect(invitationService.list).toHaveBeenCalledWith(TENANT_ID);
  });

  it("displays an empty state when there are no invitations", async () => {
    vi.mocked(invitationService.list).mockResolvedValue({
      items: [],
      next_cursor: null,
    });

    renderPanel();

    expect(
      await screen.findByText("No invitations have been created."),
    ).toBeInTheDocument();
  });

  it("creates an invitation and displays its one-time share link", async () => {
    const user = userEvent.setup();
    renderPanel();

    await user.type(
      screen.getByLabelText("Invitee email"),
      "  New@Example.com  ",
    );

    await user.selectOptions(screen.getByLabelText("Role"), "SUBMITTER");
    await user.selectOptions(screen.getByLabelText("Expires in"), "72");

    await user.click(screen.getByRole("button", { name: "Create invite" }));

    await waitFor(() => {
      expect(invitationService.create).toHaveBeenCalledWith(TENANT_ID, {
        email: "new@example.com",
        role: "SUBMITTER",
        expires_in_hours: 72,
      });
    });

    const linkInput = await screen.findByLabelText("Generated invitation link");

    expect(linkInput).toHaveValue(
      `${window.location.origin}/invitations/accept?token=one-time-secret-token`,
    );

    expect(
      screen.getByText("This link contains the one-time invitation token. Share it only with the intended recipient. It will not be shown again after leaving this page."),
    ).toBeInTheDocument();
  });

  it("copies the generated invitation link", async () => {
    const user = userEvent.setup();

    const writeText = vi.fn().mockResolvedValue(undefined);
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: { writeText },
    });

    renderPanel();

    await user.type(
      screen.getByLabelText("Invitee email"),
      "new@example.com",
    );
    await user.click(screen.getByRole("button", { name: "Create invite" }));

    const linkInput = await screen.findByLabelText("Generated invitation link");
    await user.click(screen.getByRole("button", { name: "Copy link" }));

    await waitFor(() => {
      expect(writeText).toHaveBeenCalledWith(linkInput.getAttribute("value"));
    });

    expect(await screen.findByRole("status")).toHaveTextContent(
      "Invitation link copied.",
    );
  });

  it("shows a manual-copy message when clipboard access fails", async () => {
    const user = userEvent.setup();

    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: {
        writeText: vi.fn().mockRejectedValue(new Error("Clipboard unavailable")),
      },
    });

    renderPanel();

    await user.type(
      screen.getByLabelText("Invitee email"),
      "new@example.com",
    );
    await user.click(screen.getByRole("button", { name: "Create invite" }));
    await screen.findByLabelText("Generated invitation link");

    await user.click(screen.getByRole("button", { name: "Copy link" }));

    expect(await screen.findByRole("status")).toHaveTextContent(
      "Clipboard access failed. Select and copy the link manually.",
    );
  });

  it("revokes a pending invitation after confirmation", async () => {
    const user = userEvent.setup();
    const confirmSpy = vi.spyOn(window, "confirm").mockReturnValue(true);

    renderPanel();

    await screen.findByText("reviewer@example.com");
    await user.click(screen.getByRole("button", { name: "Revoke" }));

    expect(confirmSpy).toHaveBeenCalledWith(
      "Revoke the invitation for reviewer@example.com?",
    );

    await waitFor(() => {
      expect(invitationService.revoke).toHaveBeenCalledWith(
        TENANT_ID,
        "invite-123",
      );
    });
  });

  it("does not revoke when confirmation is cancelled", async () => {
    const user = userEvent.setup();
    vi.spyOn(window, "confirm").mockReturnValue(false);

    renderPanel();

    await screen.findByText("reviewer@example.com");
    await user.click(screen.getByRole("button", { name: "Revoke" }));

    expect(invitationService.revoke).not.toHaveBeenCalled();
  });

  it("displays an error when invitation creation fails", async () => {
    const user = userEvent.setup();

    vi.mocked(invitationService.create).mockRejectedValue(
      new Error("Invitation creation failed"),
    );

    renderPanel();

    await user.type(
      screen.getByLabelText("Invitee email"),
      "new@example.com",
    );
    await user.click(screen.getByRole("button", { name: "Create invite" }));

    expect(await screen.findByRole("alert")).toHaveTextContent(
      "Invitation creation failed",
    );
  });
});
