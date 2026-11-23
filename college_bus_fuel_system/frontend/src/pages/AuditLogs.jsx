import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { ClipboardList, Shield, Search, RefreshCw } from 'lucide-react';

const AuditLogs = () => {
  const [logs, setLogs] = useState([]);
  const [loading, setLoading] = useState(true);
  const [filterAction, setFilterAction] = useState('');

  const fetchLogs = async () => {
    setLoading(true);
    try {
      const params = {};
      if (filterAction) params.action = filterAction;
      const res = await api.get('/audit-logs', { params });
      setLogs(res.data.audit_logs || []);
    } catch (err) {
      console.error('Failed to load audit logs:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchLogs();
  }, [filterAction]);

  return (
    <div className="space-y-4 sm:space-y-5 max-w-7xl mx-auto pb-6">
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
        <div>
          <h2 className="text-lg sm:text-xl font-bold text-slate-900 font-serif">Regulatory Audit Trail</h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Immutable log of all administrative actions, status transitions, and data submissions
          </p>
        </div>
        <button
          onClick={fetchLogs}
          className="flex items-center justify-center gap-1.5 px-3.5 py-2 sm:py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition w-full sm:w-auto min-h-[40px] sm:min-h-0 active:scale-[0.98]"
        >
          <RefreshCw className="w-3.5 h-3.5" />
          <span>Refresh Trail</span>
        </button>
      </div>

      {/* Filter Bar */}
      <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 sm:gap-4">
        <div className="flex flex-col sm:flex-row sm:items-center gap-2 sm:gap-3 w-full sm:w-auto">
          <span className="text-xs font-semibold text-slate-600">Filter Event Action:</span>
          <select
            value={filterAction}
            onChange={(e) => setFilterAction(e.target.value)}
            className="text-xs border border-slate-300 rounded-lg px-3 py-2 sm:py-1.5 bg-white text-slate-700 focus:outline-none focus:ring-2 focus:ring-[#541019] w-full sm:w-auto min-h-[40px] sm:min-h-0"
          >
            <option value="">All Logged Actions</option>
            <option value="FUEL_ENTRY_SUBMITTED">Fuel Entry Submitted</option>
            <option value="RECORD_APPROVED">Record Approved</option>
            <option value="RECORD_REJECTED">Record Rejected</option>
            <option value="RECORD_CORRECTION_REQUESTED">Correction Requested</option>
            <option value="RECORD_RESUBMITTED_AFTER_CORRECTION">Record Resubmitted</option>
            <option value="USER_CREATED">User Created</option>
            <option value="BUS_CREATED">Bus Created</option>
            <option value="BUNK_CONFIGURED">Fuel Station Configured</option>
          </select>
        </div>

        <span className="text-xs text-slate-400 font-mono text-left sm:text-right">
          Showing latest {logs.length} system events
        </span>
      </div>

      {/* Logs Table (Desktop) & Cards (Mobile) */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden flex flex-col">
        {/* Desktop Table View with Contained Scroll and Sticky Header */}
        <div className="hidden md:block overflow-x-auto max-h-[calc(100vh-270px)] overflow-y-auto">
          <table className="w-full text-left border-collapse text-xs">
            <thead className="sticky top-0 z-10 bg-slate-100 shadow-xs border-b border-slate-200">
              <tr className="text-slate-700 uppercase text-[11px] font-bold">
                <th className="py-3.5 px-4 bg-slate-100 whitespace-nowrap">Timestamp</th>
                <th className="py-3.5 px-4 bg-slate-100">Actor</th>
                <th className="py-3.5 px-4 bg-slate-100">Role</th>
                <th className="py-3.5 px-4 bg-slate-100">Action</th>
                <th className="py-3.5 px-4 bg-slate-100">Entity</th>
                <th className="py-3.5 px-4 bg-slate-100">Event Details</th>
                <th className="py-3.5 px-4 bg-slate-100 text-right">IP Address</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 font-mono">
              {loading ? (
                <tr>
                  <td colSpan="7" className="text-center py-10 text-slate-500 font-sans">
                    Loading audit events...
                  </td>
                </tr>
              ) : logs.length === 0 ? (
                <tr>
                  <td colSpan="7" className="text-center py-10 text-slate-400 font-sans">
                    No audit records match the criteria.
                  </td>
                </tr>
              ) : (
                logs.map((log) => (
                  <tr key={log.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 text-slate-500 whitespace-nowrap">
                      {new Date(log.created_at).toLocaleString()}
                    </td>
                    <td className="py-3 px-4 font-bold text-slate-900 font-sans">
                      {log.actor_name}
                    </td>
                    <td className="py-3 px-4">
                      <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-slate-100 text-slate-700">
                        {log.actor_role}
                      </span>
                    </td>
                    <td className="py-3 px-4 font-bold text-blue-700">
                      {log.action}
                    </td>
                    <td className="py-3 px-4 text-slate-600 font-sans">
                      {log.entity_type} #{log.entity_id}
                    </td>
                    <td className="py-3 px-4 text-slate-700 font-sans max-w-md truncate">
                      {log.details || '—'}
                    </td>
                    <td className="py-3 px-4 text-right text-slate-400">
                      {log.ip_address || '127.0.0.1'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {/* Clean Table Card Footer */}
        <div className="hidden md:flex px-4 py-3 bg-slate-50 border-t border-slate-200 items-center justify-between text-xs text-slate-500 font-sans">
          <span>Total <strong>{logs.length}</strong> immutable events recorded</span>
          <span className="text-[11px] font-mono text-slate-400">GM University Transport Compliance Audit</span>
        </div>

        {/* Mobile Cards View */}
        <div className="md:hidden divide-y divide-slate-100">
          {loading ? (
            <div className="p-8 text-center text-xs text-slate-400">
              Loading audit events...
            </div>
          ) : logs.length === 0 ? (
            <div className="p-8 text-center text-xs text-slate-400">
              No audit records match the criteria.
            </div>
          ) : (
            logs.map((log) => (
              <div key={log.id} className="p-3.5 space-y-2 hover:bg-slate-50/50 transition">
                <div className="flex items-center justify-between gap-2">
                  <span className="text-xs font-bold text-blue-700 font-mono break-all">
                    {log.action}
                  </span>
                  <span className="text-[10px] font-bold px-2 py-0.5 rounded-full bg-slate-100 text-slate-700 shrink-0">
                    {log.actor_role}
                  </span>
                </div>
                <div className="flex items-center justify-between text-xs text-slate-600">
                  <span>By <strong className="text-slate-900">{log.actor_name}</strong></span>
                  <span className="text-slate-400 text-[11px] font-mono">
                    {new Date(log.created_at).toLocaleString([], { dateStyle: 'short', timeStyle: 'short' })}
                  </span>
                </div>
                <div className="text-xs text-slate-700 bg-slate-50 p-2.5 rounded-lg border border-slate-100">
                  <span className="font-semibold text-slate-500 text-[11px] block">
                    {log.entity_type} #{log.entity_id}
                  </span>
                  <p className="mt-0.5 break-words">{log.details || '—'}</p>
                </div>
                <div className="text-[10px] text-slate-400 font-mono text-right">
                  IP: {log.ip_address || '127.0.0.1'}
                </div>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
};

export default AuditLogs;
