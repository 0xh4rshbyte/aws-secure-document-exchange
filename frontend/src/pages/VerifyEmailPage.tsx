import { useState } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { confirmSignUp, resendSignUpCode } from "aws-amplify/auth";
import { amplifyConfigured } from "../lib/amplify";
import { getSafeReturnPath } from "../features/auth/returnTo";

export default function VerifyEmailPage() {
  const [params] = useSearchParams();
  const navigate = useNavigate();
  const returnTo = getSafeReturnPath(params.get("returnTo"));
  const [email, setEmail] = useState(params.get("email") ?? "");
  const [code, setCode] = useState("");
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  async function handleConfirm(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    setMessage(null);
    try {
      setLoading(true);
      const result = await confirmSignUp({
        username: email.trim().toLowerCase(),
        confirmationCode: code.trim(),
      });
      if (result.isSignUpComplete) {
        navigate("/login", { replace: true, state: returnTo ? { from: returnTo } : undefined });
      } else {
        setMessage("Follow the next verification step to complete registration.");
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Email verification failed.");
    } finally {
      setLoading(false);
    }
  }

  async function handleResend() {
    setError(null);
    setMessage(null);
    try {
      await resendSignUpCode({ username: email.trim().toLowerCase() });
      setMessage("A new confirmation code has been requested.");
    } catch (err) {
      setError(err instanceof Error ? err.message : "Unable to resend the code.");
    }
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
        <h1 className="text-2xl font-semibold text-white">Verify your email</h1>
        <p className="mt-2 text-sm text-slate-400">Enter the confirmation code sent by Cognito.</p>
        <form onSubmit={handleConfirm} className="mt-6 space-y-4">
          <label className="block text-sm text-slate-300">Email
            <input required type="email" value={email} onChange={e => setEmail(e.target.value)}
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
          </label>
          <label className="block text-sm text-slate-300">Confirmation code
            <input required autoComplete="one-time-code" value={code}
              onChange={e => setCode(e.target.value)}
              className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
          </label>
          {error && <p role="alert" className="text-sm text-red-400">{error}</p>}
          {message && <p role="status" className="text-sm text-emerald-400">{message}</p>}
          <button disabled={loading || !amplifyConfigured}
            className="w-full rounded-lg bg-blue-600 px-4 py-3 text-white disabled:opacity-50">
            {loading ? "Verifying..." : "Verify email"}
          </button>
        </form>
        <button type="button" onClick={handleResend} disabled={!email.trim() || loading}
          className="mt-4 w-full text-sm text-blue-400 hover:text-blue-300">
          Resend confirmation code
        </button>
        <p className="mt-6 text-center text-sm text-slate-400">
          <Link to="/login" className="text-blue-400">Return to sign in</Link>
        </p>
      </section>
    </main>
  );
}
