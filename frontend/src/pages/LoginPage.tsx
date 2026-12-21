import { useEffect, useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { signInWithRedirect } from "aws-amplify/auth";
import { ShieldCheck } from "lucide-react";

import { useAuth } from "../features/auth/useAuth";
import {
  mockRoles,
  type MockRole,
} from "../features/auth/mockAuth";
import { saveReturnTo, getSafeReturnPath } from "../features/auth/returnTo";
import { amplifyConfigured } from "../lib/amplify";

export default function LoginPage() {
  const { status, isMockMode, switchMockRole } = useAuth();
  const location = useLocation();
  const navigate = useNavigate();

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [selectedRole, setSelectedRole] = useState<MockRole>("SUBMITTER");

  const locationState = location.state as { from?: unknown } | null;
  const returnPath = getSafeReturnPath(locationState?.from) ?? "/";

  useEffect(() => {
    if (status === "authenticated") {
      navigate(returnPath, { replace: true });
    }
  }, [status, returnPath, navigate]);

  const handleMockLogin = async () => {
    try {
      setLoading(true);
      setError(null);
      await switchMockRole(selectedRole);
    } catch {
      setLoading(false);
      setError("Unable to start the local test session. Please try again.");
    }
  };

  const handleLogin = async () => {
    if (!amplifyConfigured) {
      setError(
        "Cognito configuration is missing. Configure frontend/.env.local.",
      );
      return;
    }

    try {
      setLoading(true);
      setError(null);

      saveReturnTo(locationState?.from);

      await signInWithRedirect();
    } catch {
      setLoading(false);
      setError("Unable to start sign-in. Check the Cognito configuration.");
    }
  };

  if (status === "loading") {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-950">
        <p className="text-slate-400">Restoring secure session...</p>
      </main>
    );
  }

  if (status === "authenticated") {
    return (
      <main className="flex min-h-screen items-center justify-center bg-slate-950">
        <p className="text-slate-400">Redirecting to your workspace...</p>
      </main>
    );
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8 shadow-2xl">
        <div className="mb-8 flex items-center gap-3">
          <div className="rounded-xl bg-blue-600 p-3 text-white">
            <ShieldCheck size={28} />
          </div>
          <div>
            <h1 className="text-xl font-semibold text-white">CloudSecure</h1>
            <p className="text-sm text-slate-400">
              Secure document workflow
            </p>
          </div>
        </div>

        <h2 className="mb-2 text-2xl font-semibold text-white">
          Welcome back
        </h2>
        <p className="mb-8 text-sm text-slate-400">
          Sign in securely to access your organization's workspace.
        </p>

        {import.meta.env.DEV && isMockMode ? (
          <div className="space-y-5">
            <div className="rounded-lg border border-amber-500/30 bg-amber-500/10 p-3">
              <p className="text-sm font-semibold text-amber-300">
                LOCAL MOCK MODE
              </p>
              <p className="mt-1 text-xs leading-5 text-amber-200/80">
                Simulated identities and data only. No Cognito authentication,
                JWT, or AWS session is created.
              </p>
            </div>

            <div>
              <label
                htmlFor="mock-role"
                className="mb-2 block text-sm font-medium text-slate-300"
              >
                Choose a test role
              </label>
              <select
                id="mock-role"
                value={selectedRole}
                onChange={(event) =>
                  setSelectedRole(event.target.value as MockRole)
                }
                className="w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-sm text-white outline-none transition focus:border-blue-500 focus:ring-2 focus:ring-blue-500/20"
              >
                {mockRoles.map((role) => (
                  <option key={role} value={role}>
                    {role.replace("_", " ")}
                  </option>
                ))}
              </select>
            </div>

            <button
              type="button"
              onClick={handleMockLogin}
              disabled={loading}
              className="w-full rounded-lg bg-amber-600 px-4 py-3 font-medium text-white transition hover:bg-amber-500 disabled:cursor-not-allowed disabled:opacity-50"
            >
              {loading ? "Starting local session..." : "Enter local test workspace"}
            </button>
          </div>
        ) : (
          <>
            <button
              type="button"
              onClick={handleLogin}
              disabled={loading || !amplifyConfigured}
              className="w-full rounded-lg bg-blue-600 px-4 py-3 font-medium text-white transition hover:bg-blue-500 disabled:cursor-not-allowed disabled:opacity-50"
            >
              {loading ? "Redirecting to sign in..." : "Continue with Cognito"}
            </button>

            {!amplifyConfigured && (
              <p className="mt-4 text-sm text-amber-400">
                Cognito environment variables are not configured.
              </p>
            )}
          </>
        )}

        {error && (
          <p role="alert" className="mt-4 text-sm text-red-400">
            {error}
          </p>
        )}

        {!isMockMode && (
         <div className="mt-6 flex flex-col items-center gap-3 text-sm">
           <a href="/signup" className="text-blue-400 hover:text-blue-300">
             Create an account
           </a>
           <a href="/forgot-password" className="text-slate-400 hover:text-white">
             Forgot your password?
           </a>
         </div>
       )}

       <p className="mt-8 text-center text-xs text-slate-500">
          {isMockMode
            ? "Local-only simulated identity. No Cognito or AWS session is created."
            : "Authentication secured by Amazon Cognito"}
        </p>
      </section>
    </main>
  );
}
