import React, { useState, useEffect } from 'react';
import { useNavigate, Link } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import api, { getServerUrl, setServerUrl, getDefaultServerUrl } from '../api/client';
import { 
  Fuel, 
  Lock, 
  User, 
  AlertCircle, 
  ShieldCheck, 
  Server, 
  CheckCircle2, 
  RefreshCw, 
  Bus, 
  Shield,
  Zap
} from 'lucide-react';

const Login = () => {
  const [roleTab, setRoleTab] = useState('ADMIN'); // 'ADMIN' or 'DRIVER'
  const [identifier, setIdentifier] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(false);
  const [needsSetup, setNeedsSetup] = useState(false);
  const [showServerConfig, setShowServerConfig] = useState(false);
  const [serverUrlInput, setServerUrlInput] = useState(getServerUrl() || getDefaultServerUrl());
  const [serverTestStatus, setServerTestStatus] = useState(null);
  const { login } = useAuth();
  const navigate = useNavigate();

  const handleTestServer = async () => {
    setServerTestStatus('testing');
    try {
      const target = serverUrlInput.trim().replace(/\/$/, '');
      const res = await fetch(`${target}/api/health`, { method: 'GET' });
      if (res.ok) {
        setServerUrl(target);
        setServerTestStatus('success');
        checkSetup();
      } else {
        setServerTestStatus('failed');
      }
    } catch (e) {
      setServerTestStatus('failed');
    }
  };

  const checkSetup = async () => {
    try {
      const res = await api.get('/auth/setup-status');
      if (res.data.needs_initial_setup) {
        setNeedsSetup(true);
      }
    } catch (err) {
      console.error('Error checking setup status:', err);
    }
  };

  useEffect(() => {
    checkSetup();
  }, []);

  const handleRoleTabChange = (role) => {
    setRoleTab(role);
    setError('');
    if (role === 'ADMIN') {
      setIdentifier('admin');
      setPassword('admin123');
    } else if (role === 'DRIVER') {
      setIdentifier('driver_rajesh');
      setPassword('Driver@2026');
    } else if (role === 'PETROL_BUNK') {
      setIdentifier('bunk_ioc_test');
      setPassword('Bunk@2026');
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError('');
    setLoading(true);

    try {
      const res = await api.post('/auth/login', { identifier, password });
      login(res.data.access_token, res.data.user, res.data.policies);
      const userRole = res.data.user?.role?.toUpperCase();
      if (userRole === 'PETROL_BUNK') {
        navigate('/bunk-dashboard');
      } else {
        navigate('/');
      }
    } catch (err) {
      if (!err.response) {
        const currentTarget = getServerUrl() || getDefaultServerUrl();
        setError(`Cannot reach backend server at ${currentTarget}. Tap 'Server IP' below and set: http://10.241.90.105:5000`);
        setShowServerConfig(true);
      } else {
        setError(err.response?.data?.error || 'Authentication failed. Please verify credentials.');
      }
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-gradient-to-br from-[#380a10] via-[#4a0d16] to-[#25050a] flex flex-col justify-between py-6 px-4 sm:px-6 lg:px-8">
      {/* Empty spacer to center form */}
      <div></div>

      <div className="my-auto">
        {/* University Crest & Title */}
        <div className="sm:mx-auto sm:w-full sm:max-w-md text-center">
          <div className="flex flex-col items-center justify-center mb-2">
            <img
              src="/gmu_emblem.png"
              alt="GM University Crest"
              className="h-20 sm:h-24 w-auto object-contain drop-shadow-lg"
            />
          </div>
          <h2 className="text-2xl sm:text-3xl font-extrabold text-[#f6d782] font-serif uppercase tracking-wider drop-shadow">
            GM University
          </h2>
          <p className="text-[11px] sm:text-xs text-[#f6d782]/85 italic font-serif tracking-wider -mt-0.5 mb-1">
            Innovating Minds
          </p>
          <p className="text-[10px] sm:text-xs font-bold text-rose-200/90 tracking-widest uppercase">
            Bus Fuel Management System
          </p>
        </div>

        <div className="mt-5 sm:mt-6 sm:mx-auto sm:w-full sm:max-w-md">
          {needsSetup && (
            <div className="mb-4 p-4 rounded-xl bg-[#541019] border-2 border-[#d8b15a] text-white shadow-lg">
              <div className="flex items-start gap-3">
                <ShieldCheck className="w-5 h-5 text-[#f6d782] shrink-0 mt-0.5" />
                <div>
                  <p className="font-bold text-[#f6d782]">First-Time System Deployment</p>
                  <p className="text-xs text-rose-200 mt-1">
                    No Administrator account has been configured yet.
                  </p>
                  <Link
                    to="/initial-setup"
                    className="inline-block mt-3 px-3 py-1.5 rounded-lg bg-[#d8b15a] hover:bg-[#e5ad35] text-[#3d0910] font-bold text-xs transition shadow"
                  >
                    Configure Primary Administrator →
                  </Link>
                </div>
              </div>
            </div>
          )}

          <div className="bg-white rounded-2xl shadow-2xl border border-[#d8b15a]/30 overflow-hidden">
            {/* Unified Role Switcher Header: Admin vs Driver */}
            <div className="bg-slate-100 p-1.5 border-b border-slate-200 flex gap-1.5">
              <button
                type="button"
                onClick={() => handleRoleTabChange('ADMIN')}
                className={`flex-1 py-2 px-3 rounded-xl text-xs font-bold transition-all flex items-center justify-center gap-1.5 ${
                  roleTab === 'ADMIN'
                    ? 'bg-[#541019] text-[#f6d782] shadow-sm'
                    : 'text-slate-600 hover:text-slate-900 hover:bg-slate-200/60'
                }`}
              >
                <Shield className="w-4 h-4" />
                <span>Admin Login</span>
              </button>
              <button
                type="button"
                onClick={() => handleRoleTabChange('DRIVER')}
                className={`flex-1 py-2 px-3 rounded-xl text-xs font-bold transition-all flex items-center justify-center gap-1.5 ${
                  roleTab === 'DRIVER'
                    ? 'bg-[#541019] text-[#f6d782] shadow-sm'
                    : 'text-slate-600 hover:text-slate-900 hover:bg-slate-200/60'
                }`}
              >
                <Bus className="w-4 h-4" />
                <span>Driver Login</span>
              </button>
              <button
                type="button"
                onClick={() => handleRoleTabChange('PETROL_BUNK')}
                className={`flex-1 py-2 px-3 rounded-xl text-xs font-bold transition-all flex items-center justify-center gap-1.5 ${
                  roleTab === 'PETROL_BUNK'
                    ? 'bg-[#541019] text-[#f6d782] shadow-sm'
                    : 'text-slate-600 hover:text-slate-900 hover:bg-slate-200/60'
                }`}
              >
                <Fuel className="w-4 h-4" />
                <span>Bunk Login</span>
              </button>
            </div>

            <div className="py-5 px-4 sm:px-8">
              {error && (
                <div className="mb-4 p-3 rounded-lg bg-rose-50 border border-rose-300 flex items-center gap-2 text-xs text-rose-800 font-medium">
                  <AlertCircle className="w-4 h-4 shrink-0 text-rose-600" />
                  <span>{error}</span>
                </div>
              )}

              <form onSubmit={handleSubmit} className="space-y-4">
                <div>
                  <label className="block text-xs font-bold text-[#541019] uppercase tracking-wider mb-1.5">
                    {roleTab === 'DRIVER' 
                      ? 'Driver ID or Username' 
                      : roleTab === 'PETROL_BUNK' 
                      ? 'Petrol Bunk Station Username' 
                      : 'Username or Official Email'}
                  </label>
                  <div className="relative">
                    <div className="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-stone-400">
                      <User className="w-4 h-4" />
                    </div>
                    <input
                      type="text"
                      id="username"
                      name="username"
                      autoComplete="username"
                      required
                      value={identifier}
                      onChange={(e) => setIdentifier(e.target.value)}
                      className="w-full pl-9 pr-3 py-2.5 border border-stone-300 rounded-xl text-sm focus:outline-none focus:ring-2 focus:ring-[#541019] focus:border-transparent bg-white shadow-inner"
                      placeholder={
                        roleTab === 'DRIVER' 
                          ? 'e.g. driver_rajesh, driver_suresh' 
                          : roleTab === 'PETROL_BUNK'
                          ? 'e.g. bunk_ioc_test'
                          : 'admin or admin@college.edu'
                      }
                    />
                  </div>
                </div>

                <div>
                  <label className="block text-xs font-bold text-[#541019] uppercase tracking-wider mb-1.5">
                    Password
                  </label>
                  <div className="relative">
                    <div className="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-stone-400">
                      <Lock className="w-4 h-4" />
                    </div>
                    <input
                      type="password"
                      id="password"
                      name="password"
                      autoComplete="current-password"
                      required
                      value={password}
                      onChange={(e) => setPassword(e.target.value)}
                      className="w-full pl-9 pr-3 py-2.5 border border-stone-300 rounded-xl text-sm focus:outline-none focus:ring-2 focus:ring-[#541019] focus:border-transparent bg-white shadow-inner"
                      placeholder="••••••••"
                    />
                  </div>
                </div>

                {/* Quick Auto-Fill Demo Buttons */}
                <div className="flex flex-wrap items-center justify-between text-[11px] gap-2 pt-0.5">
                  <div className="flex items-center gap-2">
                    {roleTab === 'ADMIN' && (
                      <button
                        type="button"
                        onClick={() => {
                          setIdentifier('admin');
                          setPassword('admin123');
                        }}
                        className={`font-semibold hover:underline px-2.5 py-1 rounded-lg transition-all flex items-center gap-1.5 ${
                          identifier === 'admin' ? 'bg-[#541019] text-[#f6d782] shadow-sm' : 'text-[#541019] bg-stone-100 hover:bg-stone-200'
                        }`}
                      >
                        <Zap className="w-3 h-3 text-[#d8b15a]" />
                        <span>Autofill Admin</span>
                      </button>
                    )}
                    {roleTab === 'DRIVER' && (
                      <button
                        type="button"
                        onClick={() => {
                          setIdentifier('driver_rajesh');
                          setPassword('Driver@2026');
                        }}
                        className={`font-semibold hover:underline px-2.5 py-1 rounded-lg transition-all flex items-center gap-1.5 ${
                          identifier === 'driver_rajesh' ? 'bg-[#541019] text-[#f6d782] shadow-sm' : 'text-[#541019] bg-stone-100 hover:bg-stone-200'
                        }`}
                      >
                        <Zap className="w-3 h-3 text-[#d8b15a]" />
                        <span>Autofill Driver</span>
                      </button>
                    )}
                    {roleTab === 'PETROL_BUNK' && (
                      <button
                        type="button"
                        onClick={() => {
                          setIdentifier('bunk_ioc_test');
                          setPassword('Bunk@2026');
                        }}
                        className={`font-semibold hover:underline px-2.5 py-1 rounded-lg transition-all flex items-center gap-1.5 ${
                          identifier === 'bunk_ioc_test' ? 'bg-[#541019] text-[#f6d782] shadow-sm' : 'text-[#541019] bg-stone-100 hover:bg-stone-200'
                        }`}
                      >
                        <Zap className="w-3 h-3 text-[#d8b15a]" />
                        <span>Autofill Bunk</span>
                      </button>
                    )}
                  </div>

                  <button
                    type="button"
                    onClick={() => setShowServerConfig(!showServerConfig)}
                    className="inline-flex items-center gap-1 font-semibold text-stone-500 hover:text-[#541019] transition ml-auto"
                  >
                    <Server className="w-3 h-3 text-stone-400" />
                    <span>Server IP</span>
                  </button>
                </div>

                {/* Submit Button */}
                <button
                  type="submit"
                  disabled={loading}
                  className="w-full py-3 px-4 rounded-xl bg-[#541019] hover:bg-[#68131f] text-white font-bold text-sm shadow-md transition-all duration-150 disabled:opacity-50 flex items-center justify-center gap-2"
                >
                  {loading ? (
                    <>
                      <RefreshCw className="w-4 h-4 animate-spin text-[#d8b15a]" />
                      <span>Authenticating...</span>
                    </>
                  ) : (
                    <span>Sign In to {roleTab === 'DRIVER' ? 'Driver Portal' : roleTab === 'PETROL_BUNK' ? 'Bunk Portal' : 'Admin Dashboard'}</span>
                  )}
                </button>

                {/* Backend Server Configuration Toggle for Mobile APK */}
                {showServerConfig && (
                  <div className="mt-3 p-3.5 rounded-xl bg-stone-50 border border-stone-200 text-xs space-y-2.5">
                    <div className="flex items-center justify-between">
                      <span className="font-bold text-stone-700">API Host Address</span>
                      {serverTestStatus === 'success' && (
                        <span className="inline-flex items-center gap-1 text-[10px] font-bold text-emerald-700 bg-emerald-50 px-2 py-0.5 rounded-full border border-emerald-200">
                          <CheckCircle2 className="w-3 h-3" /> Connected
                        </span>
                      )}
                      {serverTestStatus === 'failed' && (
                        <span className="inline-flex items-center gap-1 text-[10px] font-bold text-rose-700 bg-rose-50 px-2 py-0.5 rounded-full border border-rose-200">
                          <AlertCircle className="w-3 h-3" /> Offline / Unreachable
                        </span>
                      )}
                    </div>
                    <input
                      type="text"
                      value={serverUrlInput}
                      onChange={(e) => setServerUrlInput(e.target.value)}
                      placeholder="http://10.241.90.105:5000"
                      className="w-full px-3 py-2 border border-stone-300 rounded-lg text-xs font-mono focus:ring-2 focus:ring-[#541019] focus:outline-none bg-white"
                    />
                    <button
                      type="button"
                      onClick={() => {
                        const cur = 'http://10.241.90.105:5000';
                        setServerUrlInput(cur);
                        setServerUrl(cur);
                        handleTestServer();
                      }}
                      className="w-full py-1.5 px-3 rounded-lg bg-emerald-700 hover:bg-emerald-800 text-white font-bold text-xs transition flex items-center justify-center gap-1.5 shadow-sm active:scale-95"
                    >
                      <Zap className="w-3.5 h-3.5 text-yellow-300" />
                      <span>⚡ Set to Hotspot IP (10.241.90.105)</span>
                    </button>
                    <div className="flex gap-2">
                      <button
                        type="button"
                        onClick={handleTestServer}
                        disabled={serverTestStatus === 'testing'}
                        className="flex-1 py-1.5 px-3 rounded-lg bg-[#541019] text-white font-bold text-xs hover:bg-[#68131f] transition disabled:opacity-50 flex items-center justify-center gap-1.5"
                      >
                        {serverTestStatus === 'testing' ? (
                          <>
                            <RefreshCw className="w-3 h-3 animate-spin" />
                            <span>Testing...</span>
                          </>
                        ) : (
                          <span>Test Server</span>
                        )}
                      </button>
                      <button
                        type="button"
                        onClick={() => {
                          const def = getDefaultServerUrl();
                          setServerUrlInput(def);
                          setServerUrl(def);
                          setServerTestStatus(null);
                        }}
                        className="py-1.5 px-2.5 rounded-lg border border-stone-200 text-stone-600 font-semibold text-xs hover:bg-stone-100"
                      >
                        Reset
                      </button>
                    </div>
                  </div>
                )}
              </form>
            </div>
          </div>
        </div>
      </div>

      {/* Clean University Copyright Footer */}
      <div className="text-center py-3 text-xs text-rose-200/60 font-medium">
        GM University &bull; Fleet Operations &copy; 2026. All rights reserved.
      </div>
    </div>
  );
};

export default Login;
