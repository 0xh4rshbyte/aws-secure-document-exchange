import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { isAxiosError } from "axios";
import { Copy, Mail, RefreshCw, ShieldCheck, UserPlus } from "lucide-react";

import { invitationService } from "../../lib/apiServices";
import type { InvitationRole } from "../../types/api";

interface Props {
  tenantId: string;
}

function messageFor(error: unknown): string {
  if (isAxiosError<{ detail?: string }>(error)) {
    return error.response?.data?.detail ?? "The invitation request failed.";
  }
  return error instanceof Error ? error.message : "The invitation request failed.";
}

function dateLabel(value: string): string {
  const date = new Date(value);
  return Number.isNaN(date.getTime())
    ? "Unknown"
    : new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" }).format(date);
}

export default function InvitationsPanel({ tenantId }: Props) {
  const queryClient = useQueryClient();
  const queryKey = ["tenant-invitations", tenantId];

  const [email, setEmail] = useState("");
  const [role, setRole] = useState<InvitationRole>("SUBMITTER");
  const [expiry, setExpiry] = useState(168);
  const [error, setError] = useState<string | null>(null);
  const [createdLink, setCreatedLink] = useState<string | null>(null);
  const [copyMessage, setCopyMessage] = useState<string | null>(null);

  const invitationsQuery = useQuery({
    queryKey,
    queryFn: () => invitationService.list(tenantId),
    enabled: Boolean(tenantId),
    staleTime: 10_000,
  });

  const createMutation = useMutation({
    mutationFn: () =>
      invitationService.create(tenantId, {
        email: email.trim().toLowerCase(),
        role,
        expires_in_hours: expiry,
      }),
    onSuccess: async (result) => {
      setError(null);
      setEmail("");
      setCreatedLink(
        `${window.location.origin}/invitations/accept?token=${encodeURIComponent(result.token)}`,
      );
      setCopyMessage(null);
      await queryClient.invalidateQueries({ queryKey });
    },
    onError: (cause) => setError(messageFor(cause)),
  });

  const revokeMutation = useMutation({
    mutationFn: (invitationId: string) =>
      invitationService.revoke(tenantId, invitationId),
    onSuccess: async () => {
      setError(null);
      await queryClient.invalidateQueries({ queryKey });
    },
    onError: (cause) => setError(messageFor(cause)),
  });

  async function copyLink() {
    if (!createdLink) return;
    try {
      await navigator.clipboard.writeText(createdLink);
      setCopyMessage("Invitation link copied.");
    } catch {
      setCopyMessage("Clipboard access failed. Select and copy the link manually.");
    }
  }

  return (
    <section className="mt-6 overflow-hidden rounded-xl border border-slate-200 bg-white">
      <div className="border-b border-slate-100 px-5 py-4">
        <div className="flex items-center gap-2">
          <Mail size={18} className="text-blue-600" />
          <h3 className="font-semibold text-slate-900">Workspace invitations</h3>
        </div>
        <p className="mt-1 text-xs leading-5 text-slate-500">
          Invite people as submitters or reviewers. The system does not send email;
          share the generated link directly with the intended recipient.
        </p>
      </div>

      <form
        className="grid gap-3 p-5 md:grid-cols-[minmax(0,1fr)_150px_130px_auto]"
        onSubmit={(event) => {
          event.preventDefault();
          setError(null);
          setCreatedLink(null);
          createMutation.mutate();
        }}
      >
        <label className="text-xs font-medium text-slate-600">
          Invitee email
          <input
            required
            type="email"
            autoComplete="email"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            className="mt-1.5 w-full rounded-lg border border-slate-200 px-3 py-2.5 text-sm text-slate-800 outline-none focus:border-blue-500"
          />
        </label>
        <label className="text-xs font-medium text-slate-600">
          Role
          <select
            value={role}
            onChange={(event) => setRole(event.target.value as InvitationRole)}
            className="mt-1.5 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 text-sm text-slate-800"
          >
            <option value="SUBMITTER">Submitter</option>
            <option value="REVIEWER">Reviewer</option>
          </select>
        </label>
        <label className="text-xs font-medium text-slate-600">
          Expires in
          <select
            value={expiry}
            onChange={(event) => setExpiry(Number(event.target.value))}
            className="mt-1.5 w-full rounded-lg border border-slate-200 bg-white px-3 py-2.5 text-sm text-slate-800"
          >
            <option value={24}>24 hours</option>
            <option value={72}>3 days</option>
            <option value={168}>7 days</option>
          </select>
        </label>
        <div className="flex items-end">
          <button
            type="submit"
            disabled={createMutation.isPending}
            className="inline-flex w-full items-center justify-center gap-2 rounded-lg bg-blue-600 px-4 py-2.5 text-sm font-medium text-white hover:bg-blue-700 disabled:opacity-50"
          >
            <UserPlus size={15} />
            {createMutation.isPending ? "Creating..." : "Create invite"}
          </button>
        </div>
      </form>

      {createdLink && (
        <div className="mx-5 mb-5 rounded-lg border border-emerald-200 bg-emerald-50 p-4">
          <p className="text-sm font-semibold text-emerald-800">
            Invitation created
          </p>
          <p className="mt-1 text-xs text-emerald-700">
            This link contains the one-time invitation token. Share it only with
            the intended recipient. It will not be shown again after leaving this page.
          </p>
          <div className="mt-3 flex flex-col gap-2 sm:flex-row">
            <input
              aria-label="Generated invitation link"
              readOnly
              value={createdLink}
              className="min-w-0 flex-1 rounded-md border border-emerald-200 bg-white px-3 py-2 text-xs text-slate-700"
            />
            <button
              type="button"
              onClick={() => void copyLink()}
              className="inline-flex items-center justify-center gap-2 rounded-md bg-emerald-700 px-3 py-2 text-xs font-semibold text-white"
            >
              <Copy size={14} /> Copy link
            </button>
          </div>
          {copyMessage && <p role="status" className="mt-2 text-xs text-emerald-800">{copyMessage}</p>}
        </div>
      )}

      {error && <p role="alert" className="mx-5 mb-4 text-sm text-red-600">{error}</p>}

      <div className="border-t border-slate-100">
        <div className="flex items-center justify-between px-5 py-3">
          <h4 className="text-sm font-semibold text-slate-800">Invitation history</h4>
          <button
            type="button"
            onClick={() => void invitationsQuery.refetch()}
            aria-label="Refresh invitations"
            className="rounded-md p-2 text-slate-500 hover:bg-slate-100"
          >
            <RefreshCw size={15} />
          </button>
        </div>

        {invitationsQuery.isPending ? (
          <p className="px-5 py-6 text-sm text-slate-500">Loading invitations...</p>
        ) : invitationsQuery.isError ? (
          <div className="px-5 py-5">
            <p role="alert" className="text-sm text-red-600">{messageFor(invitationsQuery.error)}</p>
            <button type="button" onClick={() => void invitationsQuery.refetch()} className="mt-2 text-sm text-blue-600">Try again</button>
          </div>
        ) : invitationsQuery.data.items.length === 0 ? (
          <p className="px-5 pb-5 text-sm text-slate-500">No invitations have been created.</p>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full min-w-[680px] text-left">
              <thead className="bg-slate-50 text-xs uppercase text-slate-500">
                <tr>
                  <th className="px-5 py-3">Recipient</th>
                  <th className="px-5 py-3">Role</th>
                  <th className="px-5 py-3">Status</th>
                  <th className="px-5 py-3">Expires</th>
                  <th className="px-5 py-3 text-right">Action</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {invitationsQuery.data.items.map((item) => {
                  const pending = item.status === "PENDING";
                  return (
                    <tr key={item.invitation_id}>
                      <td className="px-5 py-3 text-sm text-slate-800">{item.email}</td>
                      <td className="px-5 py-3 text-sm text-slate-600">{item.role}</td>
                      <td className="px-5 py-3 text-xs">
                        <span className={`rounded-full px-2.5 py-1 font-medium ${
                          item.status === "ACCEPTED" ? "bg-emerald-50 text-emerald-700" :
                          item.status === "REVOKED" ? "bg-slate-100 text-slate-600" :
                          "bg-blue-50 text-blue-700"
                        }`}>
                          {item.status}
                        </span>
                      </td>
                      <td className="px-5 py-3 text-xs text-slate-500">{dateLabel(item.expires_at)}</td>
                      <td className="px-5 py-3 text-right">
                        {pending ? (
                          <button
                            type="button"
                            disabled={revokeMutation.isPending}
                            onClick={() => {
                              if (window.confirm(`Revoke the invitation for ${item.email}?`)) {
                                revokeMutation.mutate(item.invitation_id);
                              }
                            }}
                            className="rounded-md border border-red-200 px-3 py-1.5 text-xs font-medium text-red-600 hover:bg-red-50 disabled:opacity-50"
                          >
                            Revoke
                          </button>
                        ) : <span className="text-xs text-slate-400">—</span>}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="border-t border-slate-100 px-5 py-3">
        <p className="flex items-start gap-2 text-xs leading-5 text-slate-400">
          <ShieldCheck size={14} className="mt-0.5 shrink-0" />
          The backend enforces administrator permissions, invitation expiry,
          revocation and verified-email matching during acceptance.
        </p>
      </div>
    </section>
  );
}
