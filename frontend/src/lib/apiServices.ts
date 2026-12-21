import axios from "axios";
import api from "./api";

import { mockAuthEnabled } from "../features/auth/mockAuth";
import {
  mockAuditService,
  mockInvitationService,
  mockDocumentService,
  mockSubmissionService,
  mockTenantService,
  mockWorkflowService,
} from "./mockApiServices";

import type {
  TenantMembershipListResponse,
  TenantContext,
  TenantMember,
  MembershipMutationResponse,
  ChangeMemberRoleRequest,
  DeactivateMemberRequest,
  SubmissionCreateRequest,
  SubmissionResponse,
  SubmissionListResponse,
  DocumentUploadRequest,
  DocumentUploadResponse,
  DocumentResponse,
  DocumentDownloadResponse,
  SubmissionTransitionRequest,
  SubmissionTransitionResponse,
  AuditEventListResponse,
  PaginatedRequest,
  DocumentListResponse,
  TenantAuditEventListResponse,
  InvitationCreateRequest,
  InvitationCreateResponse,
  InvitationListResponse,
  InvitationMutationResponse,
  AcceptInvitationRequest,
  InvitationAcceptanceResponse,
} from "../types/api";

const tenantPath = (tenantId: string) =>
  `/tenants/${encodeURIComponent(tenantId)}`;

const submissionPath = (tenantId: string, submissionId: string) =>
  `${tenantPath(tenantId)}/submissions/${encodeURIComponent(submissionId)}`;

export const tenantService = {
  async listTenants(): Promise<TenantMembershipListResponse> {
    if (mockAuthEnabled) return mockTenantService.listTenants();

    const response = await api.get<TenantMembershipListResponse>("/tenants");
    return response.data;
  },

  async getContext(tenantId: string): Promise<TenantContext> {
    if (mockAuthEnabled) return mockTenantService.getContext(tenantId);

    const response = await api.get<TenantContext>(
      `${tenantPath(tenantId)}/context`,
    );
    return response.data;
  },

  async listMembers(tenantId: string): Promise<TenantMember[]> {
    if (mockAuthEnabled) return mockTenantService.listMembers(tenantId);

    const response = await api.get<TenantMember[]>(
      `${tenantPath(tenantId)}/members`,
    );
    return response.data;
  },

  async changeMemberRole(
    tenantId: string,
    userId: string,
    request: ChangeMemberRoleRequest,
  ): Promise<MembershipMutationResponse> {
    if (mockAuthEnabled) {
      return mockTenantService.changeMemberRole(tenantId, userId, request);
    }

    const response = await api.patch<MembershipMutationResponse>(
      `${tenantPath(tenantId)}/members/${encodeURIComponent(userId)}/role`,
      request,
    );
    return response.data;
  },

  async deactivateMember(
    tenantId: string,
    userId: string,
    request: DeactivateMemberRequest,
  ): Promise<MembershipMutationResponse> {
    if (mockAuthEnabled) {
      return mockTenantService.deactivateMember(tenantId, userId, request);
    }

    const response = await api.post<MembershipMutationResponse>(
      `${tenantPath(tenantId)}/members/${encodeURIComponent(userId)}/deactivate`,
      request,
    );
    return response.data;
  },
};

export const submissionService = {
  async list(
    tenantId: string,
    options: PaginatedRequest = {},
  ): Promise<SubmissionListResponse> {
    if (mockAuthEnabled) return mockSubmissionService.list(tenantId, options);

    const response = await api.get<SubmissionListResponse>(
      `${tenantPath(tenantId)}/submissions`,
      {
        params: {
          limit: options.limit ?? 20,
          ...(options.cursor ? { cursor: options.cursor } : {}),
        },
      },
    );
    return response.data;
  },

  async get(
    tenantId: string,
    submissionId: string,
  ): Promise<SubmissionResponse> {
    if (mockAuthEnabled) {
      return mockSubmissionService.get(tenantId, submissionId);
    }

    const response = await api.get<SubmissionResponse>(
      submissionPath(tenantId, submissionId),
    );
    return response.data;
  },

  async create(
    tenantId: string,
    request: SubmissionCreateRequest,
  ): Promise<SubmissionResponse> {
    if (mockAuthEnabled) return mockSubmissionService.create(tenantId, request);

    const response = await api.post<SubmissionResponse>(
      `${tenantPath(tenantId)}/submissions`,
      request,
    );
    return response.data;
  },
};

export const documentService = {
  async list(
    tenantId: string,
    submissionId: string,
    options: PaginatedRequest = {},
  ): Promise<DocumentListResponse> {
    if (mockAuthEnabled) {
      return mockDocumentService.list(tenantId, submissionId, options);
    }

    const response = await api.get<DocumentListResponse>(
      `${submissionPath(tenantId, submissionId)}/documents`,
      {
        params: {
          limit: options.limit ?? 20,
          ...(options.cursor ? { cursor: options.cursor } : {}),
        },
      },
    );
    return response.data;
  },

  async requestUpload(
    tenantId: string,
    submissionId: string,
    request: DocumentUploadRequest,
  ): Promise<DocumentUploadResponse> {
    if (mockAuthEnabled) {
      return mockDocumentService.requestUpload(tenantId, submissionId, request);
    }

    const response = await api.post<DocumentUploadResponse>(
      `${submissionPath(tenantId, submissionId)}/documents`,
      request,
    );
    return response.data;
  },

  async uploadToS3(upload: DocumentUploadResponse, file: File): Promise<void> {
    if (mockAuthEnabled) {
      return mockDocumentService.uploadToS3(upload, file);
    }

    const formData = new FormData();

    for (const [key, value] of Object.entries(upload.upload_fields)) {
      formData.append(key, value);
    }

    formData.append("file", file);

    // This is a direct presigned S3 POST.
    // Do not attach the Cognito API bearer token here.
    await axios.post(upload.upload_url, formData, {
      timeout: 60000,
    });
  },

  async completeUpload(
    tenantId: string,
    submissionId: string,
    documentId: string,
  ): Promise<DocumentResponse> {
    if (mockAuthEnabled) {
      return mockDocumentService.completeUpload(
        tenantId,
        submissionId,
        documentId,
      );
    }

    const response = await api.post<DocumentResponse>(
      `${submissionPath(tenantId, submissionId)}/documents/${encodeURIComponent(documentId)}/complete`,
    );
    return response.data;
  },

  async getDownloadUrl(
    tenantId: string,
    submissionId: string,
    documentId: string,
  ): Promise<DocumentDownloadResponse> {
    if (mockAuthEnabled) {
      return mockDocumentService.getDownloadUrl(
        tenantId,
        submissionId,
        documentId,
      );
    }

    const response = await api.get<DocumentDownloadResponse>(
      `${submissionPath(tenantId, submissionId)}/documents/${encodeURIComponent(documentId)}/download`,
    );
    return response.data;
  },

  async listTenantDocuments(
    tenantId: string,
    options: { limit?: number; cursor?: string | null } = {},
  ): Promise<DocumentListResponse> {
    if (mockAuthEnabled) {
      return mockDocumentService.listTenantDocuments(tenantId, options);
    }

    const response = await api.get<DocumentListResponse>(
      `/tenants/${encodeURIComponent(tenantId)}/documents`,
      {
        params: {
          limit: options.limit ?? 20,
          ...(options.cursor ? { cursor: options.cursor } : {}),
        },
      },
    );

    return response.data;
  },
};

export const workflowService = {
  async transition(
    tenantId: string,
    submissionId: string,
    request: SubmissionTransitionRequest,
  ): Promise<SubmissionTransitionResponse> {
    if (mockAuthEnabled) {
      return mockWorkflowService.transition(tenantId, submissionId, request);
    }

    const response = await api.post<SubmissionTransitionResponse>(
      `${submissionPath(tenantId, submissionId)}/transitions`,
      request,
    );
    return response.data;
  },
};

export const auditService = {
  async listSubmissionEvents(
    tenantId: string,
    submissionId: string,
    options: PaginatedRequest = {},
  ): Promise<AuditEventListResponse> {
    if (mockAuthEnabled) {
      return mockAuditService.listSubmissionEvents(
        tenantId,
        submissionId,
        options,
      );
    }

    const response = await api.get<AuditEventListResponse>(
      `${submissionPath(tenantId, submissionId)}/audit-events`,
      {
        params: {
          limit: options.limit ?? 20,
          ...(options.cursor ? { cursor: options.cursor } : {}),
        },
      },
    );
    return response.data;
  },

  async listTenantEvents(
    tenantId: string,
    options: PaginatedRequest = {},
  ): Promise<TenantAuditEventListResponse> {
    if (mockAuthEnabled) {
      return mockAuditService.listTenantEvents(tenantId, options);
    }

    const response = await api.get<TenantAuditEventListResponse>(
      `${tenantPath(tenantId)}/audit-events`,
      {
        params: {
          limit: options.limit ?? 20,
          ...(options.cursor ? { cursor: options.cursor } : {}),
        },
      },
    );
    return response.data;
  },
};


export const invitationService = {
  async create(
    tenantId: string,
    request: InvitationCreateRequest,
  ): Promise<InvitationCreateResponse> {
    if (mockAuthEnabled) {
      return mockInvitationService.create(tenantId, request);
    }

    const response = await api.post<InvitationCreateResponse>(
      `${tenantPath(tenantId)}/invitations`,
      request,
    );
    return response.data;
  },

  async list(
    tenantId: string,
    options: PaginatedRequest = {},
  ): Promise<InvitationListResponse> {
    if (mockAuthEnabled) {
      return mockInvitationService.list(tenantId, options);
    }

    const response = await api.get<InvitationListResponse>(
      `${tenantPath(tenantId)}/invitations`,
      {
        params: {
          limit: options.limit ?? 20,
          ...(options.cursor ? { cursor: options.cursor } : {}),
        },
      },
    );
    return response.data;
  },

  async revoke(
    tenantId: string,
    invitationId: string,
  ): Promise<InvitationMutationResponse> {
    if (mockAuthEnabled) {
      return mockInvitationService.revoke(tenantId, invitationId);
    }

    const response = await api.post<InvitationMutationResponse>(
      `${tenantPath(tenantId)}/invitations/${encodeURIComponent(invitationId)}/revoke`,
    );
    return response.data;
  },

  async accept(
    request: AcceptInvitationRequest,
  ): Promise<InvitationAcceptanceResponse> {
    if (mockAuthEnabled) {
      return mockInvitationService.accept(request);
    }

    const response = await api.post<InvitationAcceptanceResponse>(
      "/invitations/accept",
      request,
    );
    return response.data;
  },
};
