import SettingsPage from "./pages/SettingsPage";
import DocumentsPage from "./pages/DocumentsPage";
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom'
import { AuthProvider } from './features/auth/AuthProvider'
import ProtectedRoute from './app/ProtectedRoute'
import TenantProtectedLayout from './app/TenantProtectedLayout'
import LoginPage from './pages/LoginPage'
import SignUpPage from "./pages/SignUpPage"
import VerifyEmailPage from "./pages/VerifyEmailPage"
import ForgotPasswordPage from "./pages/ForgotPasswordPage"
import AuthCallbackPage from './pages/AuthCallbackPage'
import AcceptInvitationPage from "./pages/AcceptInvitationPage"
import DashboardPage from './pages/DashboardPage'
import SubmissionDocumentsPage from './pages/SubmissionDocumentsPage'
import SubmissionDetailPage from './pages/SubmissionDetailPage'

export default function App() {
  return (
    <AuthProvider>
      <BrowserRouter>
        <Routes>
          <Route path="/login" element={<LoginPage />} />
         <Route path="/signup" element={<SignUpPage />} />
         <Route path="/verify-email" element={<VerifyEmailPage />} />
         <Route path="/forgot-password" element={<ForgotPasswordPage />} />
          <Route path="/auth/callback" element={<AuthCallbackPage />} />
          <Route path="/invitations/accept" element={<AcceptInvitationPage />} />

          <Route element={<ProtectedRoute />}>
            <Route element={<TenantProtectedLayout />}>
              <Route path="/" element={<DashboardPage />} />
    <Route path="/documents" element={<DocumentsPage />} />
    <Route path="/settings" element={<SettingsPage />} />
              <Route path="/submissions/:submissionId" element={<SubmissionDetailPage />} />
              <Route path="/submissions/:submissionId/documents" element={<SubmissionDocumentsPage />} />
            </Route>
          </Route>

          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </AuthProvider>
  )
}
