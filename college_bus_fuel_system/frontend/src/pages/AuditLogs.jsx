import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { ClipboardList, Shield, RefreshCw } from 'lucide-react';
import { formatDateTimeIST } from '../utils/dateUtils';

const AuditLogs = () => {
  const [logs, setLogs] = useState([]);
  const [loading, setLoading] = useState(true);

  const fetchLogs = async () => {
    setLoading(true);
    try {
      const res = await api.get('/audit-logs');
      setLogs(res.data.audit_logs || []);
    } catch (err) {
      console.error('Failed to load audit logs:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchLogs();
  }, []);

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

      {/* Summary Header */}
      <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm flex items-center justify-between">
        <span className="text-xs font-semibold text-slate-700">
          Official Audit Log Records
        </span>
        <span className="text-xs text-slate-400 font-mono">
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
                  <tr key={log.id} className="hover:bg-slate-50 transition">
                    <td className="py-2.5 px-4 text-slate-500 whitespace-nowrap font-mono text-[11px]">
                      {formatDateTimeIST(log.created_at)}
                    </td>
                    <td className="py-2.5 px-4 font-semibold text-slate-800">
                      {log.actor_name}
                    </td>
                    <td className="py-2.5 px-4">
                      <span className="px-2 py-0.5 rounded text-[10px] font-bold bg-slate-100 text-slate-700 border border-slate-200">
                        {log.actor_role}
                      </span>
                    </td>
                    <td className="py-2.5 px-4 font-bold text-blue-700">
                      {log.action}
                    </td>
                    <td className="py-2.5 px-4 text-slate-600">
                      {log.entity_type} {log.entity_id ? `#${log.entity_id}` : ''}
                    </td>
                    <td className="py-2.5 px-4 font-sans text-slate-700 max-w-xs truncate" title={log.details}>
                      {log.details || '—'}
                    </td>
                    <td className="py-2.5 px-4 text-slate-400 text-right">
                      {log.ip_address || '127.0.0.1'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {/* Mobile Cards View */}
        <div className="block md:hidden divide-y divide-slate-100">
          {loading ? (
            <div className="text-center py-8 text-xs text-slate-500">
              Loading audit events...
            </div>
          ) : logs.length === 0 ? (
            <div className="text-center py-8 text-xs text-slate-400">
              No audit records available.
            </div>
          ) : (
            logs.map((log) => (
              <div key={log.id} className="p-3.5 space-y-2 text-xs">
                <div className="flex items-center justify-between">
                  <span className="font-bold text-blue-700">{log.action}</span>
                  <span className="text-[10px] text-slate-400 font-mono">
                    {formatDateTimeIST(log.created_at)}
                  </span>
                </div>
                <div className="flex items-center gap-2">
                  <span className="font-semibold text-slate-800">{log.actor_name}</span>
                  <span className="px-1.5 py-0.2 rounded text-[9px] font-bold bg-slate-100 text-slate-600">
                    {log.actor_role}
                  </span>
                </div>
                <p className="text-slate-600 text-[11px] leading-relaxed">{log.details || '—'}</p>
              </div>
            ))
          )}
        </div>
      </div>
    </div>
  );
};

export default AuditLogs;
