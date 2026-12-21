import { useInfiniteQuery } from "@tanstack/react-query";
import {
  ArrowLeft,
  FileText,
  RefreshCw,
  FolderOpen,
  AlertCircle,
  ChevronRight,
  ShieldCheck,
} from "lucide-react";
import { useNavigate } from "react-router-dom";
import { useTenant } from "../features/tenants/useTenant";
import { useAuth } from "../features/auth/useAuth";
import { documentService } from "../lib/apiServices";

const PAGE_SIZE = 20;

function formatDate(value: string): string {
  const date = new Date(value);
  return Number.isNaN(date.getTime())
    ? value
    : date.toLocaleString();
}

function formatBytes(value: number): string {
  if (value < 1024) return `${value} B`;
  if (value < 1024 * 1024) return `${(value / 1024).toFixed(1)} KB`;
  return `${(value / (1024 * 1024)).toFixed(1)} MB`;
}

function statusStyle(status: string): string {
  return status === "UPLOADED"
    ? "bg-emerald-50 text-emerald-700 ring-emerald-600/20"
    : "bg-amber-50 text-amber-700 ring-amber-600/20";
}

function showDocumentIds(): boolean {
  try {
    return localStorage.getItem("cloudsecure.settings.showDocumentIds") === "true";
  } catch {
    return false;
  }
}

export default function DocumentsPage() {
  const navigate = useNavigate();
  const { user } = useAuth();
  const { activeTenant, tenantContext, loading: tenantLoading } = useTenant();

  const tenantId = activeTenant?.tenant_id;
  const role = tenantContext?.role ?? activeTenant?.role;
  const canViewDocuments = role === "SUBMITTER" || role === "REVIEWER";

  const documentsQuery = useInfiniteQuery({
    queryKey: ["tenant-documents", tenantId, user?.userId],
    queryFn: ({ pageParam }) =>
      documentService.listTenantDocuments(tenantId!, {
        limit: PAGE_SIZE,
        cursor: pageParam,
      }),
    initialPageParam: null as string | null,
    getNextPageParam: (lastPage) => lastPage.next_cursor ?? undefined,
    enabled: Boolean(tenantId && canViewDocuments),
  });

  const documents = documentsQuery.data?.pages.flatMap(
    (page) => page.items,
  ) ?? [];

  const displayIds = showDocumentIds();

  if (tenantLoading) {
    return (
      <main className="min-h-screen bg-slate-50 p-8">
        <p className="text-sm text-slate-500">Loading workspace...</p>
      </main>
    );
  }

  if (!activeTenant) {
    return (
      <main className="min-h-screen bg-slate-50 p-8">
        <p className="text-sm text-slate-600">No active workspace selected.</p>
        <button
          onClick={() => navigate("/")}
          className="mt-4 text-sm font-semibold text-indigo-600"
        >
          Return to dashboard
        </button>
      </main>
    );
  }

  if (!canViewDocuments) {
    return (
      <main className="min-h-screen bg-slate-50 p-8">
        <button
          onClick={() => navigate("/")}
          className="mb-6 flex items-center gap-2 text-sm text-slate-600"
        >
          <ArrowLeft size={16} /> Dashboard
        </button>
        <div className="rounded-xl border border-amber-200 bg-white p-8">
          <ShieldCheck className="mb-3 text-amber-600" size={28} />
          <h1 className="text-xl font-semibold text-slate-900">
            Document access unavailable
          </h1>
          <p className="mt-2 text-sm text-slate-600">
            Your current workspace role does not have permission to access
            the global document library.
          </p>
        </div>
      </main>
    );
  }

  return (
    <main className="min-h-screen bg-slate-50">
      <div className="mx-auto max-w-7xl px-5 py-8 sm:px-8">
        <button
          onClick={() => navigate("/")}
          className="mb-6 flex items-center gap-2 text-sm font-medium text-slate-500 transition hover:text-slate-900"
        >
          <ArrowLeft size={16} />
          Back to workspace
        </button>

        <header className="mb-8 flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
          <div>
            <div className="mb-2 flex items-center gap-2 text-indigo-600">
              <FolderOpen size={19} />
              <span className="text-xs font-bold uppercase tracking-wider">
                Workspace library
              </span>
            </div>
            <h1 className="text-3xl font-bold tracking-tight text-slate-900">
              Documents
            </h1>
            <p className="mt-2 text-sm text-slate-500">
              Documents associated with submissions in this workspace.
            </p>
          </div>

          <div className="rounded-lg border border-slate-200 bg-white px-4 py-3">
            <p className="text-xs text-slate-400">Your workspace role</p>
            <p className="mt-1 text-sm font-semibold text-slate-800">
              {role?.replace("_", " ")}
            </p>
          </div>
        </header>

        {documentsQuery.isError && (
          <div className="mb-5 flex items-start gap-3 rounded-lg border border-red-200 bg-red-50 p-4">
            <AlertCircle className="mt-0.5 text-red-600" size={18} />
            <div className="min-w-0 flex-1">
              <p className="text-sm font-semibold text-red-800">
                Unable to load documents
              </p>
              <p className="mt-1 text-sm text-red-700">
                {documentsQuery.error instanceof Error
                  ? documentsQuery.error.message
                  : "An unexpected error occurred."}
              </p>
              <button
                onClick={() => documentsQuery.refetch()}
                className="mt-3 text-sm font-semibold text-red-800 underline"
              >
                Retry
              </button>
            </div>
          </div>
        )}

        <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
          <div className="flex items-center justify-between border-b border-slate-100 px-5 py-4">
            <div>
              <h2 className="font-semibold text-slate-900">
                All accessible documents
              </h2>
              <p className="mt-1 text-xs text-slate-500">
                {documents.length} document{documents.length === 1 ? "" : "s"} loaded
              </p>
            </div>
            <button
              onClick={() => documentsQuery.refetch()}
              disabled={documentsQuery.isFetching}
              aria-label="Refresh documents"
              className="rounded-lg border border-slate-200 p-2 text-slate-500 hover:bg-slate-50 disabled:opacity-50"
            >
              <RefreshCw
                size={16}
                className={documentsQuery.isFetching ? "animate-spin" : ""}
              />
            </button>
          </div>

          {documentsQuery.isPending ? (
            <div className="p-12 text-center text-sm text-slate-500">
              Loading documents...
            </div>
          ) : documents.length === 0 && !documentsQuery.isError ? (
            <div className="p-12 text-center">
              <FileText className="mx-auto mb-3 text-slate-300" size={36} />
              <h3 className="font-semibold text-slate-800">
                No documents found
              </h3>
              <p className="mt-2 text-sm text-slate-500">
                Documents will appear here when they are associated with
                submissions you can access.
              </p>
            </div>
          ) : (
            <div className="divide-y divide-slate-100">
              {documents.map((document) => (
                <article
                  key={document.document_id}
                  className="flex flex-col gap-3 px-5 py-4 transition hover:bg-slate-50 sm:flex-row sm:items-center"
                >
                  <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-indigo-50 text-indigo-600">
                    <FileText size={19} />
                  </div>

                  <div className="min-w-0 flex-1">
                    <h3 className="truncate text-sm font-semibold text-slate-900">
                      {document.filename}
                    </h3>
                    <p className="mt-1 text-xs text-slate-500">
                      {formatBytes(document.size_bytes)} · {document.content_type}
                    </p>
                    {displayIds && (
                      <p className="mt-1 break-all font-mono text-xs text-slate-400">
                        {document.document_id}
                      </p>
                    )}
                  </div>

                  <div className="flex flex-wrap items-center gap-3">
                    <span
                      className={`rounded-full px-2.5 py-1 text-xs font-semibold ring-1 ring-inset ${statusStyle(document.status)}`}
                    >
                      {document.status.replace("_", " ")}
                    </span>
                    <span className="text-xs text-slate-400">
                      {formatDate(document.created_at)}
                    </span>
                    <button
                      onClick={() =>
                        navigate(`/submissions/${encodeURIComponent(document.submission_id)}`)
                      }
                      className="flex items-center gap-1 rounded-lg border border-slate-200 px-3 py-2 text-xs font-semibold text-slate-700 hover:border-indigo-300 hover:text-indigo-700"
                    >
                      Submission <ChevronRight size={14} />
                    </button>
                  </div>
                </article>
              ))}
            </div>
          )}

          {documentsQuery.hasNextPage && (
            <div className="border-t border-slate-100 p-4 text-center">
              <button
                onClick={() => documentsQuery.fetchNextPage()}
                disabled={documentsQuery.isFetchingNextPage}
                className="rounded-lg bg-slate-900 px-5 py-2.5 text-sm font-semibold text-white hover:bg-slate-700 disabled:opacity-50"
              >
                {documentsQuery.isFetchingNextPage
                  ? "Loading..."
                  : "Load more documents"}
              </button>
            </div>
          )}
        </section>
      </div>
    </main>
  );
}
