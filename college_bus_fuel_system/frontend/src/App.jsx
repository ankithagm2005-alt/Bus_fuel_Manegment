import React, { useState, useEffect } from 'react';
import { BrowserRouter, Routes, Route, Navigate, Outlet, useLocation } from 'react-router-dom';
import { AuthProvider } from './context/AuthContext';
import ProtectedRoute from './components/ProtectedRoute';
import Navbar from './components/Navbar';
import Sidebar from './components/Sidebar';

import Login from './pages/Login';
import InitialSetup from './pages/InitialSetup';
import Dashboard from './pages/Dashboard';
import FuelRequests from './pages/FuelRequests';
import FuelDetailReview from './pages/FuelDetailReview';
import DriverBills from './pages/DriverBills';
import FleetManagement from './pages/FleetManagement';
import ApprovedBunks from './pages/ApprovedBunks';
import UserManagement from './pages/UserManagement';
import AnalyticsReports from './pages/AnalyticsReports';
import AuditLogs from './pages/AuditLogs';
import DriverBillReview from './pages/DriverBillReview';
import DriverMyBills from './pages/DriverMyBills';

const AppLayout = () => {
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const location = useLocation();

  // Close mobile sidebar automatically whenever navigation occurs
  useEffect(() => {
    setSidebarOpen(false);
  }, [location.pathname]);

  return (
    <div className="h-screen bg-slate-50 flex flex-col overflow-hidden antialiased">
      <Navbar onToggleSidebar={() => setSidebarOpen(prev => !prev)} sidebarOpen={sidebarOpen} />
      <div className="flex-1 flex overflow-hidden relative min-h-0">
        <Sidebar isOpen={sidebarOpen} onClose={() => setSidebarOpen(false)} />
        <main className="flex-1 p-3 sm:p-5 md:p-8 overflow-y-auto w-full min-w-0 max-w-full">
          <Outlet />
        </main>
      </div>
    </div>
  );
};

function App() {
  return (
    <AuthProvider>
      <BrowserRouter>
        <Routes>
          {/* Public Auth Routes */}
          <Route path="/login" element={<Login />} />
          <Route path="/initial-setup" element={<InitialSetup />} />

          {/* Protected Routes for Admin, VC, & Driver */}
          <Route
            element={
              <ProtectedRoute allowedRoles={['ADMIN', 'VC', 'DRIVER']}>
                <AppLayout />
              </ProtectedRoute>
            }
          >
            <Route path="/" element={<Dashboard />} />
            <Route
              path="/requests"
              element={
                <ProtectedRoute allowedRoles={['ADMIN', 'VC']}>
                  <FuelRequests />
                </ProtectedRoute>
              }
            />
            <Route
              path="/requests/:id"
              element={
                <ProtectedRoute allowedRoles={['ADMIN', 'VC']}>
                  <FuelDetailReview />
                </ProtectedRoute>
              }
            />
            <Route
              path="/drivers"
              element={
                <ProtectedRoute allowedRoles={['ADMIN', 'VC']}>
                  <DriverBills />
                </ProtectedRoute>
              }
            />
            
            {/* Driver Navigation Pages */}
            <Route
              path="/bill-review"
              element={
                <ProtectedRoute allowedRoles={['DRIVER', 'ADMIN', 'VC']}>
                  <DriverBillReview />
                </ProtectedRoute>
              }
            />
            <Route
              path="/my-bills"
              element={
                <ProtectedRoute allowedRoles={['DRIVER', 'ADMIN', 'VC']}>
                  <DriverMyBills />
                </ProtectedRoute>
              }
            />
            
            {/* Admin-only Configuration Routes */}
            <Route
              path="/fleet"
              element={
                <ProtectedRoute allowedRoles={['ADMIN']}>
                  <FleetManagement />
                </ProtectedRoute>
              }
            />
            <Route
              path="/bunks"
              element={
                <ProtectedRoute allowedRoles={['ADMIN']}>
                  <ApprovedBunks />
                </ProtectedRoute>
              }
            />
            <Route
              path="/users"
              element={
                <ProtectedRoute allowedRoles={['ADMIN']}>
                  <UserManagement />
                </ProtectedRoute>
              }
            />

            {/* Admin-only Audit Trail */}
            <Route
              path="/audit"
              element={
                <ProtectedRoute allowedRoles={['ADMIN']}>
                  <AuditLogs />
                </ProtectedRoute>
              }
            />

            {/* Admin and VC shared Reports */}
            <Route path="/analytics" element={<AnalyticsReports />} />
          </Route>

          {/* Fallback */}
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </AuthProvider>
  );
}

export default App;
