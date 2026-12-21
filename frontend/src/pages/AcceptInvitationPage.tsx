import { useEffect, useRef } from "react";
import { Link, useLocation, useNavigate, useSearchParams } from "react-router-dom";
import { useMutation } from "@tanstack/react-query";
import { CheckCircle2, Link2, ShieldCheck } from "lucide-react";

import { useAuth } from "../features/auth/useAuth";
import { invitationService } from "../lib/apiServices";

export default function AcceptInvitationPage() {
  const [params] = useSearchParams();
  const location = useLocation();
  const navigate = useNavigate();
  const { status } = useAuth();
  const token = params.get("token") ?? "";
  const attempted = useRef(false);

  const acceptMutation = useMutation({
    mutationFn: () => invitationService.accept({ token }),
    onSuccess: () => navigate("/", { replace: true }),
  });

  useEffect(() => {
    if (
      status === "authenticated" &&
      token &&
      !attempted.current &&
      !acceptMutation.isSuccess &&
      !acceptMutation.isPending
    ) {
      attempted.current = true;
      acceptMutation.mutate();
    }
  }, [status, token, acceptMutation]);

  const returnTo = `${location.pathname}${location.search}`;

  if (!token) {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-950 px-5">
        <section className="max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8 text-center">
          <Link2 className="mx-auto text-amber-400" size={32} />
          <h1 className="mt-4 text-xl font-semibold text-white">Invalid invitation link</h1>
          <p className="mt-2 text-sm text-slate-400">This link does not contain an invitation token. Ask the workspace administrator for a new link.</p>
          <Link to="/login" className="mt-6 inline-block text-sm text-blue-400">Return to sign in</Link>
        </section>
      </main>
    );
  }

  if (status === "loading") {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-950">
        <p className="text-slate-400">Checking your secure session...</p>
      </main>
    );
  }

  if (status === "unauthenticated") {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-950 px-5">
        <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
          <ShieldCheck className="text-blue-400" size={32} />
          <h1 className="mt-4 text-2xl font-semibold text-white">Accept workspace invitation</h1>
          <p className="mt-2 text-sm leading-6 text-slate-400">
            Sign in or create an account using the email address to which this invitation was issued.
            The invitation will be checked against your verified Cognito email.
          </p>
          <Link
            to="/login"
            state={{ from: returnTo }}
            className="mt-6 block rounded-lg bg-blue-600 px-4 py-3 text-center text-sm font-semibold text-white hover:bg-blue-500"
          >
            Sign in to accept
          </Link>
          <Link
            to={`/signup?returnTo=${encodeURIComponent(returnTo)}`}
            className="mt-4 block text-center text-sm text-blue-400 hover:text-blue-300"
          >
            Create an account
          </Link>
        </section>
      </main>
    );
  }

  if (acceptMutation.isError) {
    const error = acceptMutation.error;
    const detail =
      error instanceof Error ? error.message : "The invitation could not be accepted.";
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-950 px-5">
        <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
          <h1 className="text-xl font-semibold text-white">Invitation not accepted</h1>
          <p role="alert" className="mt-3 text-sm leading-6 text-red-300">{detail}</p>
          <p className="mt-3 text-xs leading-5 text-slate-400">
            Confirm that you are signed in with the invited email address. If the link expired or was revoked, ask the administrator for a new invitation.
          </p>
          <button
            type="button"
            onClick={() => {
              attempted.current = true;
              acceptMutation.reset();
              acceptMutation.mutate();
            }}
            className="mt-6 w-full rounded-lg bg-blue-600 px-4 py-3 text-sm font-semibold text-white hover:bg-blue-500"
          >
            Try again
          </button>
          <Link to="/" className="mt-4 inline-block text-sm text-blue-400">Return to workspace</Link>
        </section>
      </main>
    );
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950">
      <section className="text-center">
        <CheckCircle2 className="mx-auto text-emerald-400" size={36} />
        <h1 className="mt-4 text-xl font-semibold text-white">Accepting invitation</h1>
        <p className="mt-2 text-sm text-slate-400">
          Verifying your identity and activating workspace membership...
        </p>
      </section>
    </main>
  );
}
