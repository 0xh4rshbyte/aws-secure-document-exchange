import type {
  AuditEvent,
  AuditEventListResponse,
  ChangeMemberRoleRequest,
  DeactivateMemberRequest,
  DocumentDownloadResponse,
  DocumentListResponse,
  DocumentResponse,
  DocumentUploadRequest,
  DocumentUploadResponse,
  MembershipMutationResponse,
  PaginatedRequest,
  SubmissionCreateRequest,
  SubmissionListItem,
  SubmissionListResponse,
  SubmissionResponse,
  SubmissionTransitionRequest,
  SubmissionTransitionResponse,
  TenantAuditEvent,
  TenantAuditEventListResponse,
  TenantContext,
  TenantMember,
  TenantMembershipListResponse,
  InvitationCreateRequest,
  InvitationCreateResponse,
  InvitationListItem,
  InvitationListResponse,
  InvitationMutationResponse,
  AcceptInvitationRequest,
  InvitationAcceptanceResponse,
} from "../types/api";

import {
  getMockUser,
  getStoredMockRole,
  type MockRole,
} from "../features/auth/mockAuth";

import type { MemberRole, SubmissionStatus } from "../types/api";

const TENANT_ID = "tenant-demo";
const PAGE_SIZE = 20;

interface StoredSubmission extends SubmissionResponse {
  owner_user_id: string;
}

interface StoredDocument extends DocumentResponse {
  tenant_id: string;
}

interface PendingUpload {
  tenant_id: string;
  submission_id: string;
  document_id: string;
  file: File | null;
}

const now = () => new Date().toISOString();

const makeId = (prefix: string) =>
  `${prefix}-${globalThis.crypto?.randomUUID?.() ?? `${Date.now()}-${Math.random().toString(36).slice(2)}`}`;

function currentRole(): MockRole {
  const role = getStoredMockRole();

  if (!role) {
    throw new Error("Select a local mock identity before using the workspace.");
  }

  return role;
}

function currentUserId(): string {
  return getMockUser(currentRole()).userId;
}

function assertTenant(tenantId: string): void {
  const role = currentRole();

  if (tenantId !== TENANT_ID) {
    throw new Error("The requested workspace does not exist.");
  }

  const member = members.find(
    (item) => item.user_id === getMockUser(role).userId,
  );

  if (!member || member.status !== "ACTIVE") {
    makeForbidden("Your workspace membership is inactive.");
  }
}

function assertAdmin(): void {
  if (currentRole() !== "TENANT_ADMIN") {
    throw new Error("Administrator access is required for this operation.");
  }
}

function makeConflict(message: string): never {
  const error = new Error(message) as Error & {
    isAxiosError: boolean;
    response: {
      status: number;
      data: { detail: string };
    };
  };

  error.isAxiosError = true;
  error.response = {
    status: 409,
    data: { detail: message },
  };

  throw error;
}

function makeForbidden(message: string): never {
  const error = new Error(message) as Error & {
    isAxiosError: boolean;
    response: {
      status: number;
      data: { detail: string };
    };
  };

  error.isAxiosError = true;
  error.response = {
    status: 403,
    data: { detail: message },
  };

  throw error;
}

function paginate<T>(
  items: T[],
  options: PaginatedRequest = {},
): { items: T[]; next_cursor: string | null } {
  const limit = Math.min(Math.max(options.limit ?? PAGE_SIZE, 1), 100);
  const parsedCursor = options.cursor ? Number(options.cursor) : 0;
  const offset =
    Number.isSafeInteger(parsedCursor) && parsedCursor >= 0 ? parsedCursor : 0;

  const page = items.slice(offset, offset + limit);
  const nextOffset = offset + page.length;

  return {
    items: page,
    next_cursor: nextOffset < items.length ? String(nextOffset) : null,
  };
}

function sortNewest<T extends { timestamp: string }>(items: T[]): T[] {
  return [...items].sort(
    (a, b) => new Date(b.timestamp).getTime() - new Date(a.timestamp).getTime(),
  );
}

const members: TenantMember[] = [
  {
    user_id: "local-user-submitter",
    tenant_id: TENANT_ID,
    role: "SUBMITTER",
    status: "ACTIVE",
    created_at: "2026-10-01T09:00:00.000Z",
  },
  {
    user_id: "local-user-reviewer",
    tenant_id: TENANT_ID,
    role: "REVIEWER",
    status: "ACTIVE",
    created_at: "2026-10-02T09:00:00.000Z",
  },
  {
    user_id: "local-user-admin",
    tenant_id: TENANT_ID,
    role: "TENANT_ADMIN",
    status: "ACTIVE",
    created_at: "2026-10-01T08:00:00.000Z",
  },
  {
    user_id: "local-user-inactive",
    tenant_id: TENANT_ID,
    role: "SUBMITTER",
    status: "INACTIVE",
    created_at: "2026-10-03T09:00:00.000Z",
  },
];

const submissions: StoredSubmission[] = [
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-draft-001",
    title: "Q4 Vendor Security Assessment",
    description: "Security review of a new external service provider.",
    status: "DRAFT",
    created_at: "2026-11-20T09:00:00.000Z",
    updated_at: "2026-11-20T09:00:00.000Z",
    version: 1,
    pending_document_count: 0,
    uploaded_document_count: 1,
    owner_user_id: "local-user-submitter",
  },
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-submitted-002",
    title: "Cloud Infrastructure Access Review",
    description: "Review of privileged access across cloud environments.",
    status: "SUBMITTED",
    created_at: "2026-11-19T10:00:00.000Z",
    updated_at: "2026-11-21T11:00:00.000Z",
    version: 2,
    pending_document_count: 0,
    uploaded_document_count: 2,
    owner_user_id: "local-user-submitter",
  },
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-review-003",
    title: "Third-Party Risk Assessment",
    description: "Assessment of supplier security controls.",
    status: "IN_REVIEW",
    created_at: "2026-11-17T10:00:00.000Z",
    updated_at: "2026-11-22T11:00:00.000Z",
    version: 3,
    pending_document_count: 0,
    uploaded_document_count: 2,
    owner_user_id: "local-user-submitter",
  },
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-changes-004",
    title: "Data Retention Compliance Review",
    description: "Evidence required for the data retention policy.",
    status: "NEEDS_CHANGES",
    created_at: "2026-11-15T10:00:00.000Z",
    updated_at: "2026-11-23T11:00:00.000Z",
    version: 4,
    pending_document_count: 0,
    uploaded_document_count: 1,
    owner_user_id: "local-user-submitter",
  },
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-approved-005",
    title: "Annual Security Controls Review",
    description: "Annual assessment of internal security controls.",
    status: "APPROVED",
    created_at: "2026-11-12T10:00:00.000Z",
    updated_at: "2026-11-24T11:00:00.000Z",
    version: 4,
    pending_document_count: 0,
    uploaded_document_count: 3,
    owner_user_id: "local-user-submitter",
  },
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-rejected-006",
    title: "Legacy Access Exception",
    description: "Review of a legacy system access exception.",
    status: "REJECTED",
    created_at: "2026-11-10T10:00:00.000Z",
    updated_at: "2026-11-24T13:00:00.000Z",
    version: 3,
    pending_document_count: 0,
    uploaded_document_count: 1,
    owner_user_id: "local-user-submitter",
  },
  {
    tenant_id: TENANT_ID,
    submission_id: "submission-closed-007",
    title: "Archived Policy Exception",
    description: "Previously approved and closed policy exception.",
    status: "CLOSED",
    created_at: "2026-11-05T10:00:00.000Z",
    updated_at: "2026-11-25T11:00:00.000Z",
    version: 5,
    pending_document_count: 0,
    uploaded_document_count: 2,
    owner_user_id: "local-user-submitter",
  },
];

const documents: StoredDocument[] = [
  {
    tenant_id: TENANT_ID,
    document_id: "document-draft-001",
    submission_id: "submission-draft-001",
    filename: "vendor-security-overview.pdf",
    content_type: "application/pdf",
    size_bytes: 245760,
    status: "UPLOADED",
    created_at: "2026-11-20T09:30:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-submitted-001",
    submission_id: "submission-submitted-002",
    filename: "cloud-access-matrix.pdf",
    content_type: "application/pdf",
    size_bytes: 512000,
    status: "UPLOADED",
    created_at: "2026-11-19T11:00:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-submitted-002",
    submission_id: "submission-submitted-002",
    filename: "privileged-users.png",
    content_type: "image/png",
    size_bytes: 102400,
    status: "UPLOADED",
    created_at: "2026-11-19T11:10:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-review-001",
    submission_id: "submission-review-003",
    filename: "supplier-controls.pdf",
    content_type: "application/pdf",
    size_bytes: 307200,
    status: "UPLOADED",
    created_at: "2026-11-17T11:00:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-review-002",
    submission_id: "submission-review-003",
    filename: "risk-register.pdf",
    content_type: "application/pdf",
    size_bytes: 204800,
    status: "UPLOADED",
    created_at: "2026-11-17T11:10:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-changes-001",
    submission_id: "submission-changes-004",
    filename: "retention-policy.pdf",
    content_type: "application/pdf",
    size_bytes: 409600,
    status: "UPLOADED",
    created_at: "2026-11-15T11:00:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-approved-001",
    submission_id: "submission-approved-005",
    filename: "security-controls.pdf",
    content_type: "application/pdf",
    size_bytes: 614400,
    status: "UPLOADED",
    created_at: "2026-11-12T11:00:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-approved-002",
    submission_id: "submission-approved-005",
    filename: "access-review.pdf",
    content_type: "application/pdf",
    size_bytes: 204800,
    status: "UPLOADED",
    created_at: "2026-11-12T11:10:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-approved-003",
    submission_id: "submission-approved-005",
    filename: "audit-evidence.png",
    content_type: "image/png",
    size_bytes: 153600,
    status: "UPLOADED",
    created_at: "2026-11-12T11:20:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-rejected-001",
    submission_id: "submission-rejected-006",
    filename: "legacy-access.pdf",
    content_type: "application/pdf",
    size_bytes: 102400,
    status: "UPLOADED",
    created_at: "2026-11-10T11:00:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-closed-001",
    submission_id: "submission-closed-007",
    filename: "exception-record.pdf",
    content_type: "application/pdf",
    size_bytes: 204800,
    status: "UPLOADED",
    created_at: "2026-11-05T11:00:00.000Z",
  },
  {
    tenant_id: TENANT_ID,
    document_id: "document-closed-002",
    submission_id: "submission-closed-007",
    filename: "approval-evidence.png",
    content_type: "image/png",
    size_bytes: 102400,
    status: "UPLOADED",
    created_at: "2026-11-05T11:10:00.000Z",
  },
];

const pendingUploads = new Map<string, PendingUpload>();
const uploadedFiles = new Map<string, File>();

const submissionAudit = new Map<string, AuditEvent[]>();
const tenantAudit: TenantAuditEvent[] = [];

function findSubmission(
  tenantId: string,
  submissionId: string,
): StoredSubmission {
  assertTenant(tenantId);

  const submission = submissions.find(
    (item) => item.submission_id === submissionId,
  );

  if (!submission) {
    throw new Error("Submission not found.");
  }

  if (
    currentRole() === "SUBMITTER" &&
    submission.owner_user_id !== currentUserId()
  ) {
    makeForbidden("You do not have access to this submission.");
  }

  return submission;
}

function updateDocumentCounts(submission: StoredSubmission): void {
  const submissionDocuments = documents.filter(
    (document) => document.submission_id === submission.submission_id,
  );

  submission.pending_document_count = submissionDocuments.filter(
    (document) => document.status === "PENDING_UPLOAD",
  ).length;

  submission.uploaded_document_count = submissionDocuments.filter(
    (document) => document.status === "UPLOADED",
  ).length;
}

function addWorkflowAudit(
  submission: StoredSubmission,
  previousStatus: SubmissionStatus,
  newStatus: SubmissionStatus,
  previousVersion: number,
  newVersion: number,
  reason: string | null,
): void {
  const timestamp = now();
  const eventId = makeId("event");
  const requestId = makeId("request");
  const actorId = currentUserId();
  const actorRole = currentRole();

  const event: AuditEvent = {
    event_id: eventId,
    event_type: "SUBMISSION_STATUS_CHANGED",
    tenant_id: submission.tenant_id,
    submission_id: submission.submission_id,
    actor_id: actorId,
    actor_role: actorRole,
    previous_status: previousStatus,
    new_status: newStatus,
    previous_version: previousVersion,
    new_version: newVersion,
    timestamp,
    request_id: requestId,
    reason,
  };

  const events = submissionAudit.get(submission.submission_id) ?? [];
  events.unshift(event);
  submissionAudit.set(submission.submission_id, events);

  tenantAudit.unshift({
    event_id: eventId,
    event_type: "SUBMISSION_STATUS_CHANGED",
    tenant_id: submission.tenant_id,
    actor_id: actorId,
    actor_role: actorRole,
    timestamp,
    request_id: requestId,
    submission_id: submission.submission_id,
    previous_status: previousStatus,
    new_status: newStatus,
    previous_version: previousVersion,
    new_version: newVersion,
    reason,
  });
}

function addMembershipAudit(
  eventType: "MEMBERSHIP_ROLE_CHANGED" | "MEMBERSHIP_DEACTIVATED",
  targetUserId: string,
  previousValue: string,
  newValue: string,
): void {
  const base = {
    event_id: makeId("event"),
    tenant_id: TENANT_ID,
    actor_id: currentUserId(),
    actor_role: "TENANT_ADMIN",
    timestamp: now(),
    request_id: makeId("request"),
  };

  if (eventType === "MEMBERSHIP_ROLE_CHANGED") {
    tenantAudit.unshift({
      ...base,
      event_type: eventType,
      target_user_id: targetUserId,
      previous_role: previousValue,
      new_role: newValue,
    });
  } else {
    tenantAudit.unshift({
      ...base,
      event_type: eventType,
      target_user_id: targetUserId,
      previous_status: previousValue,
      new_status: newValue,
    });
  }
}

function allowedTransition(
  role: MockRole,
  current: SubmissionStatus,
  target: SubmissionStatus,
): boolean {
  if (role === "SUBMITTER") {
    return (
      (current === "DRAFT" && target === "SUBMITTED") ||
      (current === "NEEDS_CHANGES" && target === "DRAFT")
    );
  }

  if (role === "REVIEWER") {
    return (
      (current === "SUBMITTED" && target === "IN_REVIEW") ||
      (current === "IN_REVIEW" &&
        ["APPROVED", "REJECTED", "NEEDS_CHANGES"].includes(target)) ||
      (current === "APPROVED" && target === "CLOSED")
    );
  }

  return false;
}

export const mockTenantService = {
  async listTenants(): Promise<TenantMembershipListResponse> {
    assertTenant(TENANT_ID);
    const role = currentRole();

    return {
      items: [{ tenant_id: TENANT_ID, role }],
      next_cursor: null,
    };
  },

  async getContext(tenantId: string): Promise<TenantContext> {
    assertTenant(tenantId);

    return {
      tenant_id: TENANT_ID,
      user_id: currentUserId(),
      role: currentRole(),
    };
  },

  async listMembers(tenantId: string): Promise<TenantMember[]> {
    assertTenant(tenantId);
    assertAdmin();

    return members.map((member) => ({ ...member }));
  },

  async changeMemberRole(
    tenantId: string,
    userId: string,
    request: ChangeMemberRoleRequest,
  ): Promise<MembershipMutationResponse> {
    assertTenant(tenantId);
    assertAdmin();

    const member = members.find((item) => item.user_id === userId);

    if (!member) {
      throw new Error("Workspace member not found.");
    }

    if (member.role === "TENANT_ADMIN") {
      makeForbidden("The tenant administrator role cannot be changed here.");
    }

    if (member.status !== "ACTIVE") {
      makeConflict("Only active members can have their role changed.");
    }

    if (member.role !== request.expected_role) {
      makeConflict(
        "The member role changed. Refresh the member list and retry.",
      );
    }

    const previousRole = member.role;
    member.role = request.new_role;

    addMembershipAudit(
      "MEMBERSHIP_ROLE_CHANGED",
      userId,
      previousRole,
      request.new_role,
    );

    return {
      user_id: member.user_id,
      tenant_id: member.tenant_id,
      role: member.role as MemberRole,
      status: member.status,
      updated_at: now(),
    };
  },

  async deactivateMember(
    tenantId: string,
    userId: string,
    request: DeactivateMemberRequest,
  ): Promise<MembershipMutationResponse> {
    assertTenant(tenantId);
    assertAdmin();

    if (userId === currentUserId()) {
      makeForbidden("You cannot deactivate your own administrator account.");
    }

    const member = members.find((item) => item.user_id === userId);

    if (!member) {
      throw new Error("Workspace member not found.");
    }

    if (member.role === "TENANT_ADMIN") {
      makeForbidden("The tenant administrator cannot be deactivated here.");
    }

    if (member.role !== request.expected_role) {
      makeConflict(
        "The member role changed. Refresh the member list and retry.",
      );
    }

    if (member.status !== "ACTIVE") {
      makeConflict("This member is already inactive.");
    }

    member.status = "INACTIVE";

    addMembershipAudit("MEMBERSHIP_DEACTIVATED", userId, "ACTIVE", "INACTIVE");

    return {
      user_id: member.user_id,
      tenant_id: member.tenant_id,
      role: member.role as MemberRole,
      status: member.status,
      updated_at: now(),
    };
  },
};

export const mockSubmissionService = {
  async list(
    tenantId: string,
    options: PaginatedRequest = {},
  ): Promise<SubmissionListResponse> {
    assertTenant(tenantId);

    const role = currentRole();
    const visible = submissions
      .filter(
        (submission) =>
          role !== "SUBMITTER" || submission.owner_user_id === currentUserId(),
      )
      .sort(
        (a, b) =>
          new Date(b.updated_at).getTime() - new Date(a.updated_at).getTime(),
      )
      .map((submission) => ({
        tenant_id: submission.tenant_id,
        submission_id: submission.submission_id,
        title: submission.title ?? "",
        status: submission.status,
        created_at: submission.created_at,
        updated_at: submission.updated_at,
        version: submission.version,
        pending_document_count: submission.pending_document_count,
        uploaded_document_count: submission.uploaded_document_count,
      }));

    return paginate<SubmissionListItem>(visible, options);
  },

  async get(
    tenantId: string,
    submissionId: string,
  ): Promise<SubmissionResponse> {
    const submission = findSubmission(tenantId, submissionId);

    return {
      tenant_id: submission.tenant_id,
      submission_id: submission.submission_id,
      title: submission.title,
      description: submission.description,
      status: submission.status,
      created_at: submission.created_at,
      updated_at: submission.updated_at,
      version: submission.version,
      pending_document_count: submission.pending_document_count,
      uploaded_document_count: submission.uploaded_document_count,
    };
  },

  async create(
    tenantId: string,
    request: SubmissionCreateRequest,
  ): Promise<SubmissionResponse> {
    assertTenant(tenantId);

    if (currentRole() !== "SUBMITTER") {
      makeForbidden("Only submitters can create submissions.");
    }

    const title = request.title.trim();

    if (!title) {
      throw new Error("A submission title is required.");
    }

    const timestamp = now();

    const submission: StoredSubmission = {
      tenant_id: tenantId,
      submission_id: makeId("submission"),
      title,
      description: request.description?.trim() || null,
      status: "DRAFT",
      created_at: timestamp,
      updated_at: timestamp,
      version: 1,
      pending_document_count: 0,
      uploaded_document_count: 0,
      owner_user_id: currentUserId(),
    };

    submissions.unshift(submission);

    return {
      tenant_id: submission.tenant_id,
      submission_id: submission.submission_id,
      title: submission.title,
      description: submission.description,
      status: submission.status,
      created_at: submission.created_at,
      updated_at: submission.updated_at,
      version: submission.version,
      pending_document_count: submission.pending_document_count,
      uploaded_document_count: submission.uploaded_document_count,
    };
  },
};

export const mockDocumentService = {
  async list(
    tenantId: string,
    submissionId: string,
    options: PaginatedRequest = {},
  ): Promise<DocumentListResponse> {
    findSubmission(tenantId, submissionId);

    const items = documents
      .filter(
        (document) =>
          document.tenant_id === tenantId &&
          document.submission_id === submissionId,
      )
      .sort(
        (a, b) =>
          new Date(b.created_at).getTime() - new Date(a.created_at).getTime(),
      )
      .map((document) => ({
        document_id: document.document_id,
        submission_id: document.submission_id,
        filename: document.filename,
        content_type: document.content_type,
        size_bytes: document.size_bytes,
        status: document.status,
        created_at: document.created_at,
      }));

    return paginate(items, options);
  },

  async requestUpload(
    tenantId: string,
    submissionId: string,
    request: DocumentUploadRequest,
  ): Promise<DocumentUploadResponse> {
    const submission = findSubmission(tenantId, submissionId);

    if (currentRole() !== "SUBMITTER" || submission.status !== "DRAFT") {
      makeForbidden(
        "Documents can only be uploaded by the submitter while the submission is in Draft.",
      );
    }

    const allowedTypes = ["application/pdf", "image/jpeg", "image/png"];

    if (!allowedTypes.includes(request.content_type)) {
      throw new Error("Only PDF, JPEG, and PNG files are supported.");
    }

    if (
      !Number.isInteger(request.size_bytes) ||
      request.size_bytes <= 0 ||
      request.size_bytes > 10 * 1024 * 1024
    ) {
      throw new Error("The document must be between 1 byte and 10 MiB.");
    }

    const documentId = makeId("document");

    documents.unshift({
      tenant_id: tenantId,
      document_id: documentId,
      submission_id: submissionId,
      filename: request.filename,
      content_type: request.content_type,
      size_bytes: request.size_bytes,
      status: "PENDING_UPLOAD",
      created_at: now(),
    });

    pendingUploads.set(documentId, {
      tenant_id: tenantId,
      submission_id: submissionId,
      document_id: documentId,
      file: null,
    });

    updateDocumentCounts(submission);

    return {
      document_id: documentId,
      upload_url: `mock://upload/${documentId}`,
      upload_fields: {},
      expires_in: 300,
    };
  },

  async uploadToS3(upload: DocumentUploadResponse, file: File): Promise<void> {
    if (!upload.upload_url.startsWith("mock://upload/")) {
      throw new Error("Invalid local mock upload URL.");
    }

    const pending = pendingUploads.get(upload.document_id);

    if (!pending) {
      throw new Error("The pending upload was not found or has expired.");
    }

    const document = documents.find(
      (item) =>
        item.document_id === upload.document_id &&
        item.tenant_id === pending.tenant_id &&
        item.submission_id === pending.submission_id,
    );

    if (
      !document ||
      pending.document_id !== upload.document_id ||
      file.size !== document.size_bytes ||
      file.size <= 0 ||
      file.size > 10 * 1024 * 1024 ||
      file.type !== document.content_type ||
      file.name !== document.filename
    ) {
      throw new Error("The selected file does not match the pending upload.");
    }

    pending.file = file;
    uploadedFiles.set(upload.document_id, file);
  },

  async completeUpload(
    tenantId: string,
    submissionId: string,
    documentId: string,
  ): Promise<DocumentResponse> {
    const submission = findSubmission(tenantId, submissionId);
    const document = documents.find(
      (item) =>
        item.document_id === documentId &&
        item.submission_id === submissionId &&
        item.tenant_id === tenantId,
    );

    if (!document) {
      throw new Error("Document not found.");
    }

    if (document.status !== "PENDING_UPLOAD") {
      makeConflict("This document has already been completed.");
    }

    if (!uploadedFiles.has(documentId)) {
      throw new Error("The local file upload has not completed.");
    }

    document.status = "UPLOADED";
    pendingUploads.delete(documentId);
    updateDocumentCounts(submission);

    return {
      document_id: document.document_id,
      submission_id: document.submission_id,
      filename: document.filename,
      content_type: document.content_type,
      size_bytes: document.size_bytes,
      status: document.status,
      created_at: document.created_at,
    };
  },

  async getDownloadUrl(
    tenantId: string,
    submissionId: string,
    documentId: string,
  ): Promise<DocumentDownloadResponse> {
    findSubmission(tenantId, submissionId);

    const document = documents.find(
      (item) =>
        item.document_id === documentId &&
        item.submission_id === submissionId &&
        item.tenant_id === tenantId,
    );

    if (!document || document.status !== "UPLOADED") {
      throw new Error("Only uploaded documents can be downloaded.");
    }

    const file = uploadedFiles.get(documentId);

    let downloadUrl: string;

    if (file) {
      downloadUrl = URL.createObjectURL(file);
    } else {
      const placeholder = new Blob(
        [
          `Local mock document preview\n\nFilename: ${document.filename}\nSubmission: ${submissionId}\n\nThis is demonstration content. No real S3 object exists.`,
        ],
        { type: document.content_type },
      );

      downloadUrl = URL.createObjectURL(placeholder);
    }

    return {
      document_id: documentId,
      download_url: downloadUrl,
      expires_in: 300,
    };
  },

  async listTenantDocuments(
    tenantId: string,
    options: { limit?: number; cursor?: string | null } = {},
  ): Promise<DocumentListResponse> {
    assertTenant(tenantId);

    const role = currentRole();

    if (role === "TENANT_ADMIN") {
      throw makeForbidden(
        "Tenant administrators cannot access document records.",
      );
    }

    const reviewerStatuses = new Set([
      "SUBMITTED",
      "IN_REVIEW",
      "APPROVED",
      "REJECTED",
      "NEEDS_CHANGES",
      "CLOSED",
    ]);

    const visibleDocuments = documents
      .filter((document) => {
        const parent = submissions.find(
          (submission) =>
            submission.submission_id === document.submission_id &&
            submission.tenant_id === tenantId,
        );

        if (!parent) return false;

        if (role === "SUBMITTER") {
          return parent.owner_user_id === currentUserId();
        }

        if (role === "REVIEWER") {
          return reviewerStatuses.has(parent.status);
        }

        return false;
      })
      .sort((a, b) => b.created_at.localeCompare(a.created_at))
      .map((document) => ({
        document_id: document.document_id,
        submission_id: document.submission_id,
        filename: document.filename,
        content_type: document.content_type,
        size_bytes: document.size_bytes,
        status: document.status,
        created_at: document.created_at,
      }));

    return paginate(visibleDocuments, options);
  },
};

export const mockWorkflowService = {
  async transition(
    tenantId: string,
    submissionId: string,
    request: SubmissionTransitionRequest,
  ): Promise<SubmissionTransitionResponse> {
    const submission = findSubmission(tenantId, submissionId);
    const role = currentRole();

    if (submission.version !== request.expected_version) {
      makeConflict(
        "The submission changed. Its latest state has been refreshed.",
      );
    }

    if (!allowedTransition(role, submission.status, request.target_status)) {
      makeForbidden("This workflow transition is not permitted for your role.");
    }

    if (
      (request.target_status === "REJECTED" ||
        request.target_status === "NEEDS_CHANGES") &&
      !request.reason?.trim()
    ) {
      throw new Error("A reason is required for this transition.");
    }

    const previousStatus = submission.status;
    const previousVersion = submission.version;
    const newVersion = previousVersion + 1;
    const timestamp = now();

    submission.status = request.target_status;
    submission.version = newVersion;
    submission.updated_at = timestamp;

    addWorkflowAudit(
      submission,
      previousStatus,
      request.target_status,
      previousVersion,
      newVersion,
      request.reason?.trim() || null,
    );

    return {
      tenant_id: tenantId,
      submission_id: submissionId,
      previous_status: previousStatus,
      status: submission.status,
      version: submission.version,
      updated_at: timestamp,
    };
  },
};

export const mockAuditService = {
  async listSubmissionEvents(
    tenantId: string,
    submissionId: string,
    options: PaginatedRequest = {},
  ): Promise<AuditEventListResponse> {
    findSubmission(tenantId, submissionId);

    const events = submissionAudit.get(submissionId) ?? [];
    return paginate(events, options);
  },

  async listTenantEvents(
    tenantId: string,
    options: PaginatedRequest = {},
  ): Promise<TenantAuditEventListResponse> {
    assertTenant(tenantId);
    assertAdmin();

    return paginate(sortNewest(tenantAudit), options);
  },
};


type StoredMockInvitation = InvitationListItem;

const mockInvitations: StoredMockInvitation[] = [];

export const mockInvitationService = {
  async create(
    tenantId: string,
    request: InvitationCreateRequest,
  ): Promise<InvitationCreateResponse> {
    assertTenant(tenantId);
    assertAdmin();

    const email = request.email.trim().toLowerCase();
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      throw new Error("Enter a valid email address.");
    }
    if (
      !Number.isInteger(request.expires_in_hours) ||
      request.expires_in_hours < 1 ||
      request.expires_in_hours > 168
    ) {
      throw new Error("Invitation expiry must be between 1 and 168 hours.");
    }

    const createdAt = new Date();
    const expiresAt = new Date(
      createdAt.getTime() + request.expires_in_hours * 60 * 60 * 1000,
    );
    const invitationId = makeId("invitation");
    const token = makeId("demo-token");

    mockInvitations.unshift({
      invitation_id: invitationId,
      tenant_id: tenantId,
      email,
      role: request.role,
      status: "PENDING",
      created_by: currentUserId(),
      created_at: createdAt.toISOString(),
      expires_at: expiresAt.toISOString(),
      accepted_at: null,
      revoked_at: null,
    });

    // This demo token is returned only in the create response.
    // It is deliberately not stored in the mock invitation list.
    return {
      invitation_id: invitationId,
      tenant_id: tenantId,
      email,
      role: request.role,
      status: "PENDING",
      created_at: createdAt.toISOString(),
      expires_at: expiresAt.toISOString(),
      token,
    };
  },

  async list(
    tenantId: string,
    options: PaginatedRequest = {},
  ): Promise<InvitationListResponse> {
    assertTenant(tenantId);
    assertAdmin();

    const visible = mockInvitations.filter(
      (item) => item.tenant_id === tenantId,
    );
    const limit = Math.min(Math.max(options.limit ?? PAGE_SIZE, 1), 100);
    const offset = options.cursor ? Number(options.cursor) : 0;
    const start = Number.isInteger(offset) && offset >= 0 ? offset : 0;
    const items = visible.slice(start, start + limit);

    return {
      items: items.map((item) => ({ ...item })),
      next_cursor:
        start + limit < visible.length ? String(start + limit) : null,
    };
  },

  async revoke(
    tenantId: string,
    invitationId: string,
  ): Promise<InvitationMutationResponse> {
    assertTenant(tenantId);
    assertAdmin();

    const invitation = mockInvitations.find(
      (item) =>
        item.tenant_id === tenantId &&
        item.invitation_id === invitationId,
    );

    if (!invitation) {
      throw new Error("Invitation not found.");
    }
    if (
      invitation.status !== "PENDING" ||
      new Date(invitation.expires_at).getTime() <= Date.now()
    ) {
      makeConflict("Only pending, unexpired invitations can be revoked.");
    }

    invitation.status = "REVOKED";
    invitation.revoked_at = now();

    return {
      invitation_id: invitation.invitation_id,
      tenant_id: invitation.tenant_id,
      status: "REVOKED",
      updated_at: invitation.revoked_at,
    };
  },

  async accept(request: AcceptInvitationRequest): Promise<InvitationAcceptanceResponse> {
    void request;
    throw new Error(
      "Invitation acceptance is unavailable in local mock mode. Use Cognito authentication to verify the invited email address.",
    );
  },
};
