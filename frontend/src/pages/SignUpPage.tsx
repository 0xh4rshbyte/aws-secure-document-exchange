import { useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { signUp } from "aws-amplify/auth";
import { amplifyConfigured } from "../lib/amplify";
import { getSafeReturnPath } from "../features/auth/returnTo";

export default function SignUpPage() {
  const navigate = useNavigate();
  const [params] = useSearchParams();
  const returnTo = getSafeReturnPath(params.get("returnTo"));
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function handleSubmit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);

    if (!amplifyConfigured) {
      setError("Cognito is not configured. Check frontend environment variables.");
      return;
    }

    try {
      setLoading(true);
      const result = await signUp({
        username: email.trim().toLowerCase(),
        password,
        options: {
          userAttributes: { email: email.trim().toLowerCase() },
        },
      });

      if (result.nextStep.signUpStep === "CONFIRM_SIGN_UP") {
        const query = new URLSearchParams({
          email: email.trim().toLowerCase(),
        });
        if (returnTo) query.set("returnTo", returnTo);
        navigate(`/verify-email?${query.toString()}`);
      } else {
        navigate("/login", { replace: true, state: returnTo ? { from: returnTo } : undefined });
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Unable to create your account.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4 py-10">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
        <h1 className="text-2xl font-semibold text-white">Create your account</h1>
        <p className="mt-2 text-sm text-slate-400">Register with your email address.</p>
        <form onSubmit={handleSubmit} className="mt-6 space-y-4">
          <label className="block text-sm text-slate-300">
            Email
            <input required type="email" autoComplete="email" value={email}
              onChange={e => setEmail(e.target.value)}
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
          </label>
          <label className="block text-sm text-slate-300">
            Password
            <input required type="password" minLength={12} autoComplete="new-password"
              value={password} onChange={e => setPassword(e.target.value)}
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
            <span className="mt-1 block text-xs text-slate-500">
              At least 12 characters; include uppercase, lowercase, number and symbol.
            </span>
          </label>
          {error && <p role="alert" className="text-sm text-red-400">{error}</p>}
          <button disabled={loading || !amplifyConfigured}
            className="w-full rounded-lg bg-blue-600 px-4 py-3 font-medium text-white disabled:opacity-50">
            {loading ? "Creating account..." : "Create account"}
          </button>
        </form>
        <p className="mt-6 text-center text-sm text-slate-400">
          Already registered? <Link to="/login" className="text-blue-400">Sign in</Link>
        </p>
      </section>
    </main>
  );
}
