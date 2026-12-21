import { beforeEach, describe, expect, it, vi } from "vitest";

const mockState = vi.hoisted(() => ({
  role: "SUBMITTER" as "SUBMITTER" | "REVIEWER" | "TENANT_ADMIN",
}));

vi.mock("../../features/auth/mockAuth", () => ({
  getStoredMockRole: () => mockState.role,
  getMockUser: (role: string) => ({
    username: `local.${role.toLowerCase()}`,
    userId:
      role === "SUBMITTER"
        ? "local-user-submitter"
        : role === "REVIEWER"
          ? "local-user-reviewer"
          : "local-user-admin",
    signInDetails: undefined,
  }),
}));

const TENANT = "tenant-demo";

async function loadServices() {
  return import("../mockApiServices");
}

function expectHttpError(
  error: unknown,
  status: number,
): void {
  expect(error).toMatchObject({
    isAxiosError: true,
    response: {
      status,
    },
  });
}

describe("Local mock API services", () => {
  beforeEach(() => {
    vi.resetModules();
    mockState.role = "SUBMITTER";
  });

  describe("tenant and membership authorization", () => {
    it("returns the selected user's tenant context", async () => {
      const { mockTenantService } = await loadServices();

      await expect(mockTenantService.getContext(TENANT)).resolves.toMatchObject({
        tenant_id: TENANT,
        user_id: "local-user-submitter",
        role: "SUBMITTER",
      });
    });

    it("rejects access to another tenant", async () => {
      const { mockSubmissionService } = await loadServices();

      await expect(
        mockSubmissionService.list("another-tenant"),
      ).rejects.toThrow("The requested workspace does not exist.");
    });

    it("prevents non-admin users from listing workspace members", async () => {
      const { mockTenantService } = await loadServices();

      await expect(
        mockTenantService.listMembers(TENANT),
      ).rejects.toThrow("Administrator access is required");
    });

    it("prevents non-admin users from listing tenant audit events", async () => {
      const { mockAuditService } = await loadServices();

      await expect(
        mockAuditService.listTenantEvents(TENANT),
      ).rejects.toThrow("Administrator access is required");
    });

    it("rejects workspace access after the current member is deactivated", async () => {
      mockState.role = "TENANT_ADMIN";

      const { mockTenantService } = await loadServices();

      await mockTenantService.deactivateMember(
        TENANT,
        "local-user-submitter",
        { expected_role: "SUBMITTER" },
      );

      mockState.role = "SUBMITTER";

      try {
        await mockTenantService.listTenants();
        throw new Error("Expected inactive membership to be rejected.");
      } catch (error) {
        expectHttpError(error, 403);
      }
    });
  });

  describe("submission service", () => {
    it("limits submitters to their own submissions", async () => {
      const { mockSubmissionService } = await loadServices();

      const result = await mockSubmissionService.list(TENANT);

      expect(result.items.length).toBeGreaterThan(0);
      expect(result.items).toHaveLength(7);
      expect(result.items.every((item) => item.tenant_id === TENANT)).toBe(true);
    });

    it("allows reviewers to see workspace submissions", async () => {
      mockState.role = "REVIEWER";

      const { mockSubmissionService } = await loadServices();

      const result = await mockSubmissionService.list(TENANT);

      expect(result.items).toHaveLength(7);
      expect(result.items.map((item) => item.status)).toEqual(
        expect.arrayContaining([
          "DRAFT",
          "SUBMITTED",
          "IN_REVIEW",
          "NEEDS_CHANGES",
          "APPROVED",
          "REJECTED",
          "CLOSED",
        ]),
      );
    });

    it("creates a draft submission for a submitter", async () => {
      const { mockSubmissionService } = await loadServices();

      const result = await mockSubmissionService.create(TENANT, {
        title: "  New Security Assessment  ",
        description: "  Test description  ",
      });

      expect(result).toMatchObject({
        tenant_id: TENANT,
        title: "New Security Assessment",
        description: "Test description",
        status: "DRAFT",
        version: 1,
      });
    });

    it("rejects submission creation by a reviewer", async () => {
      mockState.role = "REVIEWER";

      const { mockSubmissionService } = await loadServices();

      await expect(
        mockSubmissionService.create(TENANT, {
          title: "Unauthorized submission",
        }),
      ).rejects.toThrow("Only submitters can create submissions.");
    });

    it("rejects an empty submission title", async () => {
      const { mockSubmissionService } = await loadServices();

      await expect(
        mockSubmissionService.create(TENANT, { title: "   " }),
      ).rejects.toThrow("A submission title is required.");
    });

    it("paginates submission results", async () => {
      const { mockSubmissionService } = await loadServices();

      const firstPage = await mockSubmissionService.list(TENANT, {
        limit: 2,
      });

      expect(firstPage.items).toHaveLength(2);
      expect(firstPage.next_cursor).not.toBeNull();

      const secondPage = await mockSubmissionService.list(TENANT, {
        limit: 2,
        cursor: firstPage.next_cursor,
      });

      expect(secondPage.items).toHaveLength(2);
      expect(secondPage.items[0].submission_id).not.toBe(
        firstPage.items[0].submission_id,
      );
    });
  });

  describe("workflow service", () => {
    it("allows a submitter to submit a draft", async () => {
      const { mockWorkflowService, mockSubmissionService } =
        await loadServices();

      const result = await mockWorkflowService.transition(
        TENANT,
        "submission-draft-001",
        {
          target_status: "SUBMITTED",
          expected_version: 1,
        },
      );

      expect(result).toMatchObject({
        previous_status: "DRAFT",
        status: "SUBMITTED",
        version: 2,
      });

      await expect(
        mockSubmissionService.get(TENANT, "submission-draft-001"),
      ).resolves.toMatchObject({
        status: "SUBMITTED",
        version: 2,
      });
    });

    it("allows a reviewer to approve an in-review submission", async () => {
      mockState.role = "REVIEWER";

      const { mockWorkflowService } = await loadServices();

      const result = await mockWorkflowService.transition(
        TENANT,
        "submission-review-003",
        {
          target_status: "APPROVED",
          expected_version: 3,
        },
      );

      expect(result).toMatchObject({
        previous_status: "IN_REVIEW",
        status: "APPROVED",
        version: 4,
      });
    });

    it("requires a reason for rejection", async () => {
      mockState.role = "REVIEWER";

      const { mockWorkflowService } = await loadServices();

      await expect(
        mockWorkflowService.transition(
          TENANT,
          "submission-review-003",
          {
            target_status: "REJECTED",
            expected_version: 3,
          },
        ),
      ).rejects.toThrow("A reason is required");
    });

    it("requires a reason for requesting changes", async () => {
      mockState.role = "REVIEWER";

      const { mockWorkflowService } = await loadServices();

      await expect(
        mockWorkflowService.transition(
          TENANT,
          "submission-review-003",
          {
            target_status: "NEEDS_CHANGES",
            expected_version: 3,
            reason: "   ",
          },
        ),
      ).rejects.toThrow("A reason is required");
    });

    it("rejects stale submission versions with HTTP 409", async () => {
      const { mockWorkflowService } = await loadServices();

      try {
        await mockWorkflowService.transition(
          TENANT,
          "submission-draft-001",
          {
            target_status: "SUBMITTED",
            expected_version: 99,
          },
        );
        throw new Error("Expected a version conflict.");
      } catch (error) {
        expectHttpError(error, 409);
      }
    });

    it("rejects workflow transitions not permitted for the role", async () => {
      const { mockWorkflowService } = await loadServices();

      try {
        await mockWorkflowService.transition(
          TENANT,
          "submission-draft-001",
          {
            target_status: "APPROVED",
            expected_version: 1,
          },
        );
        throw new Error("Expected the transition to be rejected.");
      } catch (error) {
        expectHttpError(error, 403);
      }
    });

    it("records workflow audit events", async () => {
      const { mockWorkflowService, mockAuditService } =
        await loadServices();

      await mockWorkflowService.transition(
        TENANT,
        "submission-draft-001",
        {
          target_status: "SUBMITTED",
          expected_version: 1,
        },
      );

      const result = await mockAuditService.listSubmissionEvents(
        TENANT,
        "submission-draft-001",
      );

      expect(result.items).toHaveLength(1);
      expect(result.items[0]).toMatchObject({
        event_type: "SUBMISSION_STATUS_CHANGED",
        previous_status: "DRAFT",
        new_status: "SUBMITTED",
        previous_version: 1,
        new_version: 2,
        actor_role: "SUBMITTER",
      });
    });
  });

  describe("document service", () => {
    it("rejects unsupported document MIME types", async () => {
      const { mockDocumentService } = await loadServices();

      await expect(
        mockDocumentService.requestUpload(
          TENANT,
          "submission-draft-001",
          {
            filename: "payload.exe",
            content_type: "application/x-msdownload" as never,
            size_bytes: 100,
          },
        ),
      ).rejects.toThrow("Only PDF, JPEG, and PNG files are supported.");
    });

    it("rejects zero-byte and oversized upload requests", async () => {
      const { mockDocumentService } = await loadServices();

      await expect(
        mockDocumentService.requestUpload(
          TENANT,
          "submission-draft-001",
          {
            filename: "empty.pdf",
            content_type: "application/pdf",
            size_bytes: 0,
          },
        ),
      ).rejects.toThrow("between 1 byte and 10 MiB");

      await expect(
        mockDocumentService.requestUpload(
          TENANT,
          "submission-draft-001",
          {
            filename: "large.pdf",
            content_type: "application/pdf",
            size_bytes: 10 * 1024 * 1024 + 1,
          },
        ),
      ).rejects.toThrow("between 1 byte and 10 MiB");
    });

    it("requires an uploaded file to match pending metadata", async () => {
      const { mockDocumentService } = await loadServices();

      const upload = await mockDocumentService.requestUpload(
        TENANT,
        "submission-draft-001",
        {
          filename: "evidence.pdf",
          content_type: "application/pdf",
          size_bytes: 4,
        },
      );

      const wrongName = new File(["test"], "wrong.pdf", {
        type: "application/pdf",
      });

      await expect(
        mockDocumentService.uploadToS3(upload, wrongName),
      ).rejects.toThrow("does not match the pending upload");

      const wrongType = new File(["test"], "evidence.pdf", {
        type: "image/png",
      });

      await expect(
        mockDocumentService.uploadToS3(upload, wrongType),
      ).rejects.toThrow("does not match the pending upload");

      const wrongSize = new File(["bad"], "evidence.pdf", {
        type: "application/pdf",
      });

      await expect(
        mockDocumentService.uploadToS3(upload, wrongSize),
      ).rejects.toThrow("does not match the pending upload");
    });

    it("completes a valid local upload and updates document counts", async () => {
      const { mockDocumentService, mockSubmissionService } =
        await loadServices();

      const upload = await mockDocumentService.requestUpload(
        TENANT,
        "submission-draft-001",
        {
          filename: "evidence.pdf",
          content_type: "application/pdf",
          size_bytes: 4,
        },
      );

      const file = new File(["test"], "evidence.pdf", {
        type: "application/pdf",
      });

      await mockDocumentService.uploadToS3(upload, file);

      const completed = await mockDocumentService.completeUpload(
        TENANT,
        "submission-draft-001",
        upload.document_id,
      );

      expect(completed).toMatchObject({
        document_id: upload.document_id,
        filename: "evidence.pdf",
        status: "UPLOADED",
        size_bytes: 4,
      });

      await expect(
        mockSubmissionService.get(TENANT, "submission-draft-001"),
      ).resolves.toMatchObject({
        pending_document_count: 0,
        uploaded_document_count: 2,
      });
    });

    it("does not complete an upload until the local file is uploaded", async () => {
      const { mockDocumentService } = await loadServices();

      const upload = await mockDocumentService.requestUpload(
        TENANT,
        "submission-draft-001",
        {
          filename: "pending.pdf",
          content_type: "application/pdf",
          size_bytes: 4,
        },
      );

      await expect(
        mockDocumentService.completeUpload(
          TENANT,
          "submission-draft-001",
          upload.document_id,
        ),
      ).rejects.toThrow("local file upload has not completed");
    });

    it("rejects document uploads by reviewers", async () => {
      mockState.role = "REVIEWER";

      const { mockDocumentService } = await loadServices();

      try {
        await mockDocumentService.requestUpload(
          TENANT,
          "submission-draft-001",
          {
            filename: "evidence.pdf",
            content_type: "application/pdf",
            size_bytes: 4,
          },
        );
        throw new Error("Expected upload authorization to fail.");
      } catch (error) {
        expectHttpError(error, 403);
      }
    });

    it("rejects uploads to submissions that are not drafts", async () => {
      const { mockDocumentService } = await loadServices();

      try {
        await mockDocumentService.requestUpload(
          TENANT,
          "submission-submitted-002",
          {
            filename: "evidence.pdf",
            content_type: "application/pdf",
            size_bytes: 4,
          },
        );
        throw new Error("Expected upload authorization to fail.");
      } catch (error) {
        expectHttpError(error, 403);
      }
    });

    it("generates a local download URL for an existing uploaded document", async () => {
      const createObjectURL = vi.fn(() => "blob:mock-document-preview");
      const originalCreateObjectURL = Object.getOwnPropertyDescriptor(
        URL,
        "createObjectURL",
      );

      Object.defineProperty(URL, "createObjectURL", {
        configurable: true,
        writable: true,
        value: createObjectURL,
      });

      try {
        const { mockDocumentService } = await loadServices();

        const result = await mockDocumentService.getDownloadUrl(
          TENANT,
          "submission-draft-001",
          "document-draft-001",
        );

        expect(result).toMatchObject({
          document_id: "document-draft-001",
          download_url: "blob:mock-document-preview",
          expires_in: 300,
        });

        expect(createObjectURL).toHaveBeenCalledOnce();
      } finally {
        if (originalCreateObjectURL) {
          Object.defineProperty(URL, "createObjectURL", originalCreateObjectURL);
        } else {
          Reflect.deleteProperty(URL, "createObjectURL");
        }
      }
    });
  });

  describe("membership management and audit", () => {
    beforeEach(() => {
      mockState.role = "TENANT_ADMIN";
    });

    it("allows an administrator to change an active member's role", async () => {
      const { mockTenantService } = await loadServices();

      const result = await mockTenantService.changeMemberRole(
        TENANT,
        "local-user-submitter",
        {
          expected_role: "SUBMITTER",
          new_role: "REVIEWER",
        },
      );

      expect(result).toMatchObject({
        user_id: "local-user-submitter",
        role: "REVIEWER",
        status: "ACTIVE",
      });
    });

    it("records membership role changes in tenant audit", async () => {
      const { mockTenantService, mockAuditService } =
        await loadServices();

      await mockTenantService.changeMemberRole(
        TENANT,
        "local-user-submitter",
        {
          expected_role: "SUBMITTER",
          new_role: "REVIEWER",
        },
      );

      const result = await mockAuditService.listTenantEvents(TENANT);

      expect(result.items[0]).toMatchObject({
        event_type: "MEMBERSHIP_ROLE_CHANGED",
        target_user_id: "local-user-submitter",
        previous_role: "SUBMITTER",
        new_role: "REVIEWER",
      });
    });

    it("rejects stale expected roles with HTTP 409", async () => {
      const { mockTenantService } = await loadServices();

      try {
        await mockTenantService.changeMemberRole(
          TENANT,
          "local-user-submitter",
          {
            expected_role: "REVIEWER",
            new_role: "SUBMITTER",
          },
        );
        throw new Error("Expected a role conflict.");
      } catch (error) {
        expectHttpError(error, 409);
      }
    });

    it("prevents changing the administrator role", async () => {
      const { mockTenantService } = await loadServices();

      try {
        await mockTenantService.changeMemberRole(
          TENANT,
          "local-user-admin",
          {
            expected_role: "TENANT_ADMIN" as never,
            new_role: "REVIEWER",
          },
        );
        throw new Error("Expected administrator protection.");
      } catch (error) {
        expectHttpError(error, 403);
      }
    });

    it("prevents administrators from deactivating themselves", async () => {
      const { mockTenantService } = await loadServices();

      try {
        await mockTenantService.deactivateMember(
          TENANT,
          "local-user-admin",
          { expected_role: "TENANT_ADMIN" as never },
        );
        throw new Error("Expected self-deactivation protection.");
      } catch (error) {
        expectHttpError(error, 403);
      }
    });

    it("deactivates a member and records an audit event", async () => {
      const { mockTenantService, mockAuditService } =
        await loadServices();

      const result = await mockTenantService.deactivateMember(
        TENANT,
        "local-user-reviewer",
        { expected_role: "REVIEWER" },
      );

      expect(result).toMatchObject({
        user_id: "local-user-reviewer",
        status: "INACTIVE",
      });

      const events = await mockAuditService.listTenantEvents(TENANT);

      expect(events.items[0]).toMatchObject({
        event_type: "MEMBERSHIP_DEACTIVATED",
        target_user_id: "local-user-reviewer",
        previous_status: "ACTIVE",
        new_status: "INACTIVE",
      });
    });
  });
});
