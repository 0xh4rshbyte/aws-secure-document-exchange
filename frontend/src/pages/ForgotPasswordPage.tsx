import { useState } from "react";
import { Link, useNavigate } from "react-router-dom";
import { resetPassword, confirmResetPassword } from "aws-amplify/auth";
import { amplifyConfigured } from "../lib/amplify";

export default function ForgotPasswordPage() {
  const navigate = useNavigate();
  const [email, setEmail] = useState("");
  const [code, setCode] = useState("");
  const [password, setPassword] = useState("");
  const [step, setStep] = useState<"REQUEST" | "CONFIRM">("REQUEST");
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  async function handleRequest(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    setMessage(null);
    try {
      setLoading(true);
      const result = await resetPassword({ username: email.trim().toLowerCase() });
      if (result.nextStep.resetPasswordStep === "CONFIRM_RESET_PASSWORD_WITH_CODE") {
        setStep("CONFIRM");
        setMessage("If the account is eligible, Cognito will send a reset code.");
      } else {
        setMessage("Cognito returned an additional password-reset step.");
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Unable to request password reset.");
    } finally {
      setLoading(false);
    }
  }

  async function handleConfirm(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError(null);
    try {
      setLoading(true);
      await confirmResetPassword({
        username: email.trim().toLowerCase(),
        confirmationCode: code.trim(),
        newPassword: password,
      });
      navigate("/login", { replace: true });
    } catch (err) {
      setError(err instanceof Error ? err.message : "Unable to reset password.");
    } finally {
      setLoading(false);
    }
  }

  return (
    <main className="flex min-h-screen items-center justify-center bg-slate-950 px-4">
      <section className="w-full max-w-md rounded-2xl border border-slate-800 bg-slate-900 p-8">
        <h1 className="text-2xl font-semibold text-white">Reset your password</h1>
        <p className="mt-2 text-sm text-slate-400">
          Request a Cognito reset code, then choose a new password.
        </p>
        {step === "REQUEST" ? (
          <form onSubmit={handleRequest} className="mt-6 space-y-4">
            <label className="block text-sm text-slate-300">Email
              <input required type="email" autoComplete="email" value={email}
                onChange={e => setEmail(e.target.value)}
                className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
            </label>
            <button disabled={loading || !amplifyConfigured}
              className="w-full rounded-lg bg-blue-600 px-4 py-3 text-white disabled:opacity-50">
              {loading ? "Requesting..." : "Send reset code"}
            </button>
          </form>
        ) : (
          <form onSubmit={handleConfirm} className="mt-6 space-y-4">
            <label className="block text-sm text-slate-300">Confirmation code
              <input required value={code} onChange={e => setCode(e.target.value)}
                className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
            </label>
            <label className="block text-sm text-slate-300">New password
              <input required type="password" minLength={12} autoComplete="new-password"
                value={password} onChange={e => setPassword(e.target.value)}
                className="mt-2 w-full rounded-lg border border-slate-700 bg-slate-950 px-4 py-3 text-white" />
            </label>
            <button disabled={loading}
              className="w-full rounded-lg bg-blue-600 px-4 py-3 text-white disabled:opacity-50">
              {loading ? "Resetting..." : "Set new password"}
            </button>
          </form>
        )}
        {error && <p role="alert" className="mt-4 text-sm text-red-400">{error}</p>}
        {message && <p role="status" className="mt-4 text-sm text-emerald-400">{message}</p>}
        <p className="mt-6 text-center text-sm text-slate-400">
          <Link to="/login" className="text-blue-400">Return to sign in</Link>
        </p>
      </section>
    </main>
  );
}
