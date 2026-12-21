import { useState } from "react";
import {
  ArrowLeft,
  Settings,
  UserRound,
  ShieldCheck,
  Monitor,
  LogOut,
} from "lucide-react";
import { useNavigate } from "react-router-dom";
import { useAuth } from "../features/auth/useAuth";
import { useTenant } from "../features/tenants/useTenant";

const SHOW_IDS_KEY = "cloudsecure.settings.showDocumentIds";
const CONFIRM_LOGOUT_KEY = "cloudsecure.settings.confirmLogout";

function readPreference(key: string, fallback: boolean): boolean {
  try {
    const value = localStorage.getItem(key);
    return value === null ? fallback : value === "true";
  } catch {
    return fallback;
  }
}

function savePreference(key: string, value: boolean): void {
  try {
    localStorage.setItem(key, String(value));
  } catch {
    // Settings remain usable for the current session if storage is blocked.
  }
}

export default function SettingsPage() {
  const navigate = useNavigate();
  const { user, logout } = useAuth();
  const { activeTenant, tenantContext } = useTenant();

  const [showDocumentIds, setShowDocumentIds] = useState(
    () => readPreference(SHOW_IDS_KEY, false),
  );
  const [confirmLogout, setConfirmLogout] = useState(
    () => readPreference(CONFIRM_LOGOUT_KEY, true),
  );
  const [loggingOut, setLoggingOut] = useState(false);

  function updateShowIds(value: boolean) {
    setShowDocumentIds(value);
    savePreference(SHOW_IDS_KEY, value);
  }

  function updateConfirmLogout(value: boolean) {
    setConfirmLogout(value);
    savePreference(CONFIRM_LOGOUT_KEY, value);
  }

  async function handleLogout() {
    if (
      confirmLogout &&
      !window.confirm("Are you sure you want to sign out?")
    ) {
      return;
    }

    setLoggingOut(true);
    try {
      await logout();
      navigate("/login", { replace: true });
    } finally {
      setLoggingOut(false);
    }
  }

  const role = tenantContext?.role ?? activeTenant?.role;

  return (
    <main className="min-h-screen bg-slate-50">
      <div className="mx-auto max-w-4xl px-5 py-8 sm:px-8">
        <button
          onClick={() => navigate("/")}
          className="mb-6 flex items-center gap-2 text-sm font-medium text-slate-500 transition hover:text-slate-900"
        >
          <ArrowLeft size={16} />
          Back to workspace
        </button>

        <header className="mb-8">
          <div className="mb-2 flex items-center gap-2 text-indigo-600">
            <Settings size={19} />
            <span className="text-xs font-bold uppercase tracking-wider">
              Preferences
            </span>
          </div>
          <h1 className="text-3xl font-bold tracking-tight text-slate-900">
            Settings
          </h1>
          <p className="mt-2 text-sm text-slate-500">
            Manage your account information and local application preferences.
          </p>
        </header>

        <div className="space-y-6">
          <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
            <div className="flex items-center gap-3 border-b border-slate-100 px-5 py-4">
              <UserRound className="text-indigo-600" size={19} />
              <div>
                <h2 className="font-semibold text-slate-900">
                  Account information
                </h2>
                <p className="text-xs text-slate-500">
                  Identity information from your authenticated session.
                </p>
              </div>
            </div>

            <dl className="divide-y divide-slate-100 px-5">
              <div className="grid gap-1 py-4 sm:grid-cols-2">
                <dt className="text-sm text-slate-500">Username</dt>
                <dd className="break-all text-sm font-medium text-slate-900">
                  {user?.username ?? "Unavailable"}
                </dd>
              </div>
              <div className="grid gap-1 py-4 sm:grid-cols-2">
                <dt className="text-sm text-slate-500">User ID</dt>
                <dd className="break-all font-mono text-xs text-slate-700">
                  {user?.userId ?? "Unavailable"}
                </dd>
              </div>
              <div className="grid gap-1 py-4 sm:grid-cols-2">
                <dt className="text-sm text-slate-500">Active workspace</dt>
                <dd className="break-all text-sm font-medium text-slate-900">
                  {activeTenant?.tenant_id ?? "Unavailable"}
                </dd>
              </div>
            </dl>
          </section>

          <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
            <div className="flex items-center gap-3 border-b border-slate-100 px-5 py-4">
              <ShieldCheck className="text-indigo-600" size={19} />
              <div>
                <h2 className="font-semibold text-slate-900">
                  Workspace access
                </h2>
                <p className="text-xs text-slate-500">
                  Your current membership information is read-only.
                </p>
              </div>
            </div>

            <div className="grid gap-1 px-5 py-4 sm:grid-cols-2">
              <p className="text-sm text-slate-500">Assigned role</p>
              <p className="text-sm font-semibold text-slate-900">
                {role?.replace("_", " ") ?? "Unavailable"}
              </p>
            </div>
          </section>

          <section className="overflow-hidden rounded-xl border border-slate-200 bg-white shadow-sm">
            <div className="flex items-center gap-3 border-b border-slate-100 px-5 py-4">
              <Monitor className="text-indigo-600" size={19} />
              <div>
                <h2 className="font-semibold text-slate-900">
                  Application preferences
                </h2>
                <p className="text-xs text-slate-500">
                  These preferences are stored in this browser.
                </p>
              </div>
            </div>

            <div className="divide-y divide-slate-100 px-5">
              <label className="flex cursor-pointer items-center justify-between gap-5 py-4">
                <span>
                  <span className="block text-sm font-medium text-slate-900">
                    Show document IDs
                  </span>
                  <span className="mt-1 block text-xs text-slate-500">
                    Display technical document identifiers in the Documents library.
                  </span>
                </span>
                <input
                  type="checkbox"
                  checked={showDocumentIds}
                  onChange={(event) => updateShowIds(event.target.checked)}
                  className="h-4 w-4 accent-indigo-600"
                />
              </label>

              <label className="flex cursor-pointer items-center justify-between gap-5 py-4">
                <span>
                  <span className="block text-sm font-medium text-slate-900">
                    Confirm before signing out
                  </span>
                  <span className="mt-1 block text-xs text-slate-500">
                    Ask for confirmation before ending your session.
                  </span>
                </span>
                <input
                  type="checkbox"
                  checked={confirmLogout}
                  onChange={(event) => updateConfirmLogout(event.target.checked)}
                  className="h-4 w-4 accent-indigo-600"
                />
              </label>
            </div>
          </section>

          <section className="flex flex-col justify-between gap-4 rounded-xl border border-red-200 bg-white p-5 sm:flex-row sm:items-center">
            <div>
              <h2 className="font-semibold text-slate-900">
                Sign out
              </h2>
              <p className="mt-1 text-sm text-slate-500">
                End your current authenticated session.
              </p>
            </div>
            <button
              onClick={handleLogout}
              disabled={loggingOut}
              className="flex items-center justify-center gap-2 rounded-lg bg-red-600 px-4 py-2.5 text-sm font-semibold text-white transition hover:bg-red-700 disabled:opacity-50"
            >
              <LogOut size={16} />
              {loggingOut ? "Signing out..." : "Sign out"}
            </button>
          </section>
        </div>
      </div>
    </main>
  );
}
