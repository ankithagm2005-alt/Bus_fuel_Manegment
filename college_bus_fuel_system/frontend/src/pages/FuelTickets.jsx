import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import StatusBadge from '../components/StatusBadge';
import { formatDateIST, formatTimeIST, formatDateTimeIST } from '../utils/dateUtils';
import { 
  Ticket, 
  CheckCircle2, 
  XCircle, 
  Eye, 
  Clock, 
  AlertCircle, 
  RefreshCw, 
  Bus as BusIcon, 
  User as UserIcon, 
  Fuel, 
  X,
  ShieldCheck,
  Search,
  Filter
} from 'lucide-react';

const FuelTickets = () => {
  const { user } = useAuth();
  const isAdmin = user?.role === 'ADMIN';

  const [tickets, setTickets] = useState([]);
  const [loading, setLoading] = useState(true);
  const [activeTab, setActiveTab] = useState('ALL');
  const [searchTerm, setSearchTerm] = useState('');

  // Modals
  const [selectedTicket, setSelectedTicket] = useState(null);
  const [rejectingTicket, setRejectingTicket] = useState(null);
  const [rejectionReason, setRejectionReason] = useState('');
  const [actionLoading, setActionLoading] = useState(false);
  const [actionError, setActionError] = useState('');
  const [actionSuccess, setActionSuccess] = useState('');

  const fetchTickets = async () => {
    setLoading(true);
    try {
      const res = await api.get('/tickets');
      setTickets(res.data?.tickets || []);
    } catch (err) {
      console.error('Failed to load tickets:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchTickets();
  }, []);

  const formatBusNumber = (raw) => {
    if (!raw) return 'Assigned Bus';
    const trimmed = String(raw).trim();
    if (/^bus\d+$/i.test(trimmed)) {
      return `BUS-${trimmed.replace(/^bus/i, '')}`;
    }
    if (/^\d+$/.test(trimmed)) {
      return `BUS-${trimmed}`;
    }
    if (trimmed.toLowerCase().startsWith('bus-') || trimmed.toLowerCase().startsWith('bus ')) {
      return trimmed.toUpperCase();
    }
    return trimmed;
  };

  const formatBusConfirmation = (ticket) => {
    if (!ticket) return 'Assigned Bus';
    const busNum = formatBusNumber(ticket.bus_number);
    const reg = (ticket.bus_registration || ticket.registration_number || '').trim();
    if (reg && reg.toUpperCase() !== busNum.toUpperCase()) {
      return `${busNum} (${reg})`;
    }
    return busNum;
  };

  const handleApprove = async (ticket) => {
    if (!isAdmin) {
      alert(`Action Not Permitted: Administrator role required to approve fuel tickets. Currently authenticated as ${user?.full_name || 'User'} (${user?.role || 'Unknown'}).`);
      return;
    }
    const busDisplay = formatBusConfirmation(ticket);
    if (!window.confirm(`Are you sure you want to approve fuel ticket ${ticket.ticket_number} for ${busDisplay}?`)) {
      return;
    }

    setActionLoading(true);
    setActionError('');
    setActionSuccess('');

    try {
      const res = await api.post(`/tickets/${ticket.id}/approve`);
      const successMsg = res.data?.message || 'Fuel ticket approved successfully.';
      const updatedTicket = res.data?.ticket;

      // Optimistically update tickets array so UI updates instantly
      setTickets((prev) =>
        prev.map((t) =>
          t.id === ticket.id
            ? {
                ...t,
                status: 'APPROVED',
                reviewed_by: user?.id,
                reviewer_name: user?.full_name || 'Administrator',
                reviewed_at: updatedTicket?.reviewed_at || new Date().toISOString()
              }
            : t
        )
      );

      if (selectedTicket?.id === ticket.id) {
        setSelectedTicket((prev) =>
          prev
            ? {
                ...prev,
                status: 'APPROVED',
                reviewed_by: user?.id,
                reviewer_name: user?.full_name || 'Administrator',
                reviewed_at: updatedTicket?.reviewed_at || new Date().toISOString()
              }
            : null
        );
      }

      setActionSuccess(successMsg);
      fetchTickets();
    } catch (err) {
      console.error('Approval failed:', err);
      const errMsg = err.response?.data?.error || err.message || 'Failed to approve ticket.';
      setActionError(errMsg);
      alert(`Approval Failed:\n${errMsg}`);
    } finally {
      setActionLoading(false);
    }
  };

  const handleRejectSubmit = async (e) => {
    e.preventDefault();
    if (!isAdmin || !rejectingTicket) return;
    if (!rejectionReason.trim()) {
      setActionError('Please specify a rejection reason.');
      return;
    }

    setActionLoading(true);
    setActionError('');
    setActionSuccess('');

    try {
      const res = await api.post(`/tickets/${rejectingTicket.id}/reject`, {
        rejection_reason: rejectionReason.trim()
      });
      const successMsg = res.data?.message || 'Fuel ticket rejected.';
      const updatedTicket = res.data?.ticket;

      // Optimistically update tickets array
      setTickets((prev) =>
        prev.map((t) =>
          t.id === rejectingTicket.id
            ? {
                ...t,
                status: 'REJECTED',
                rejection_reason: rejectionReason.trim(),
                reviewed_by: user?.id,
                reviewer_name: user?.full_name || 'Administrator',
                reviewed_at: updatedTicket?.reviewed_at || new Date().toISOString()
              }
            : t
        )
      );

      if (selectedTicket?.id === rejectingTicket.id) {
        setSelectedTicket((prev) =>
          prev
            ? {
                ...prev,
                status: 'REJECTED',
                rejection_reason: rejectionReason.trim(),
                reviewed_by: user?.id,
                reviewer_name: user?.full_name || 'Administrator',
                reviewed_at: updatedTicket?.reviewed_at || new Date().toISOString()
              }
            : null
        );
      }

      setActionSuccess(successMsg);
      setRejectingTicket(null);
      setRejectionReason('');
      fetchTickets();
    } catch (err) {
      console.error('Rejection failed:', err);
      const errMsg = err.response?.data?.error || err.message || 'Failed to reject ticket.';
      setActionError(errMsg);
      alert(`Rejection Failed:\n${errMsg}`);
    } finally {
      setActionLoading(false);
    }
  };

  const getStatusBadge = (status) => {
    switch (status) {
      case 'PENDING':
        return (
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-amber-50 text-amber-800 border border-amber-200">
            <span className="w-1.5 h-1.5 rounded-full bg-amber-500 animate-pulse"></span>
            Pending Admin Approval
          </span>
        );
      case 'APPROVED':
        return (
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-emerald-50 text-emerald-800 border border-emerald-200">
            <span className="w-1.5 h-1.5 rounded-full bg-emerald-600"></span>
            Approved
          </span>
        );
      case 'REJECTED':
        return (
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-rose-50 text-rose-800 border border-rose-200">
            <span className="w-1.5 h-1.5 rounded-full bg-rose-600"></span>
            Rejected
          </span>
        );
      case 'BILL_SUBMITTED':
        return (
          <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full text-xs font-semibold bg-blue-50 text-blue-800 border border-blue-200">
            <span className="w-1.5 h-1.5 rounded-full bg-blue-600"></span>
            Bill Submitted
          </span>
        );
      default:
        return <StatusBadge status={status} />;
    }
  };

  // Filtered tickets
  const filteredTickets = tickets.filter((t) => {
    const matchesTab = activeTab === 'ALL' || t.status === activeTab;
    const matchesSearch = 
      t.ticket_number?.toLowerCase().includes(searchTerm.toLowerCase()) ||
      t.driver_name?.toLowerCase().includes(searchTerm.toLowerCase()) ||
      t.bus_number?.toLowerCase().includes(searchTerm.toLowerCase()) ||
      t.bus_registration?.toLowerCase().includes(searchTerm.toLowerCase());
    return matchesTab && matchesSearch;
  });

  const pendingCount = tickets.filter(t => t.status === 'PENDING').length;
  const approvedCount = tickets.filter(t => t.status === 'APPROVED').length;
  const rejectedCount = tickets.filter(t => t.status === 'REJECTED').length;
  const billedCount = tickets.filter(t => t.status === 'BILL_SUBMITTED').length;

  return (
    <div className="max-w-7xl mx-auto space-y-6 pb-12">
      {/* Top Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pb-3 border-b border-slate-200">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-[#541019] text-[#f6d782] flex items-center justify-center font-bold shadow-sm">
            <Ticket className="w-5 h-5 text-[#d8b15a]" />
          </div>
          <div>
            <h1 className="text-xl sm:text-2xl font-bold text-slate-900 font-serif flex items-center gap-2">
              Fuel Tickets
            </h1>
            <p className="text-xs text-slate-500 mt-0.5">
              Review driver pre-refuelling authorization requests before pump disbursement
            </p>
          </div>
        </div>
        <button
          onClick={fetchTickets}
          className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl border border-slate-200 bg-white hover:bg-slate-50 text-slate-600 text-xs font-semibold shadow-2xs transition self-start sm:self-auto"
        >
          <RefreshCw className="w-3.5 h-3.5" />
          Refresh
        </button>
      </div>

      {/* Notifications */}
      {actionSuccess && (
        <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs flex items-center justify-between">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
            <span className="font-semibold">{actionSuccess}</span>
          </div>
          <button onClick={() => setActionSuccess('')}><X className="w-4 h-4" /></button>
        </div>
      )}

      {actionError && (
        <div className="p-3.5 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs flex items-center justify-between">
          <div className="flex items-center gap-2">
            <AlertCircle className="w-4 h-4 text-rose-600 shrink-0" />
            <span className="font-semibold">{actionError}</span>
          </div>
          <button onClick={() => setActionError('')}><X className="w-4 h-4" /></button>
        </div>
      )}

      {/* Filter Tabs & Search Bar */}
      <div className="flex flex-col md:flex-row md:items-center md:justify-between gap-3 bg-white p-3 rounded-2xl border border-slate-200 shadow-xs">
        {/* Tabs */}
        <div className="flex items-center gap-1 overflow-x-auto pb-1 md:pb-0">
          {[
            { id: 'ALL', label: 'All Tickets', count: tickets.length },
            { id: 'PENDING', label: 'Pending Review', count: pendingCount, highlight: pendingCount > 0 },
            { id: 'APPROVED', label: 'Approved', count: approvedCount },
            { id: 'REJECTED', label: 'Rejected', count: rejectedCount },
            { id: 'BILL_SUBMITTED', label: 'Bill Submitted', count: billedCount }
          ].map((tab) => (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id)}
              className={`px-3 py-1.5 rounded-xl text-xs font-bold transition flex items-center gap-1.5 shrink-0 ${
                activeTab === tab.id
                  ? 'bg-[#541019] text-[#f6d782] shadow-xs'
                  : 'text-slate-600 hover:bg-slate-100'
              }`}
            >
              <span>{tab.label}</span>
              <span className={`text-[10px] px-1.5 py-0.2 rounded-full ${
                activeTab === tab.id
                  ? 'bg-[#430c14] text-[#f6d782]'
                  : tab.highlight
                  ? 'bg-amber-100 text-amber-800 font-extrabold'
                  : 'bg-slate-200 text-slate-700'
              }`}>
                {tab.count}
              </span>
            </button>
          ))}
        </div>

        {/* Search Input */}
        <div className="relative min-w-[220px]">
          <Search className="w-3.5 h-3.5 absolute left-3 top-2.5 text-slate-400" />
          <input
            type="text"
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            placeholder="Search ticket, driver, bus..."
            className="w-full pl-8 pr-3 py-1.5 rounded-xl border border-slate-200 bg-slate-50 text-xs text-slate-900 focus:outline-hidden focus:border-[#541019] focus:bg-white"
          />
        </div>
      </div>

      {/* Tickets Table Card */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-xs overflow-hidden">
        {loading ? (
          <div className="p-12 text-center text-slate-400 text-xs">Loading fuel tickets...</div>
        ) : filteredTickets.length === 0 ? (
          <div className="p-12 text-center text-slate-400 text-xs">
            No fuel tickets found for the selected view.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left border-collapse text-xs">
              <thead>
                <tr className="border-b border-slate-200 bg-slate-50 text-[11px] font-bold text-slate-600 uppercase tracking-wider">
                  <th className="py-3 px-4">Ticket ID</th>
                  <th className="py-3 px-4">Driver</th>
                  <th className="py-3 px-4">Bus</th>
                  <th className="py-3 px-4">Quantity</th>
                  <th className="py-3 px-4">Reason</th>
                  <th className="py-3 px-4">Odometer</th>
                  <th className="py-3 px-4">Request Date</th>
                  <th className="py-3 px-4">Status</th>
                  <th className="py-3 px-4 text-right">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {filteredTickets.map((t) => (
                  <tr key={t.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3.5 px-4 font-mono font-bold text-[#541019]">
                      {t.ticket_number}
                    </td>
                    <td className="py-3.5 px-4">
                      <div className="font-semibold text-slate-800">{t.driver_name}</div>
                      <div className="text-[10px] text-slate-400">@{t.driver_username}</div>
                    </td>
                    <td className="py-3.5 px-4">
                      <div className="font-semibold text-slate-800">{formatBusNumber(t.bus_number)}</div>
                      <div className="text-[10px] text-slate-400 font-mono">{t.bus_registration}</div>
                    </td>
                    <td className="py-3.5 px-4 font-semibold text-slate-800">
                      {t.requested_litres} L <span className="text-[10px] text-slate-400">({t.fuel_type})</span>
                    </td>
                    <td className="py-3.5 px-4 max-w-xs truncate text-slate-600" title={t.reason}>
                      {t.reason}
                    </td>
                    <td className="py-3.5 px-4 font-mono text-slate-700">
                      {t.odometer_reading} km
                    </td>
                    <td className="py-3.5 px-4 whitespace-nowrap">
                      <div className="font-semibold text-slate-700">{formatDateIST(t.created_at)}</div>
                      <div className="text-[10px] text-slate-400 font-mono">{formatTimeIST(t.created_at)}</div>
                    </td>
                    <td className="py-3.5 px-4">
                      {getStatusBadge(t.status)}
                    </td>
                    <td className="py-3.5 px-4 text-right">
                      <div className="inline-flex items-center gap-1.5">
                        <button
                          onClick={() => setSelectedTicket(t)}
                          className="p-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-100 text-slate-700 transition"
                          title="View Details"
                        >
                          <Eye className="w-3.5 h-3.5" />
                        </button>

                        {/* Approval / Rejection buttons: Admin */}
                        {isAdmin && t.status === 'PENDING' && (
                          <>
                            <button
                              onClick={() => handleApprove(t)}
                              disabled={actionLoading}
                              className="px-2.5 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold text-xs transition shadow-2xs"
                              title="Approve Ticket"
                            >
                              Approve
                            </button>
                            <button
                              onClick={() => {
                                setRejectingTicket(t);
                                setRejectionReason('');
                              }}
                              disabled={actionLoading}
                              className="px-2.5 py-1.5 rounded-lg bg-rose-600 hover:bg-rose-700 text-white font-semibold text-xs transition shadow-2xs"
                              title="Reject Ticket"
                            >
                              Reject
                            </button>
                          </>
                        )}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Ticket Details Modal */}
      {selectedTicket && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-900/60 backdrop-blur-xs">
          <div className="bg-white rounded-2xl border border-slate-200 shadow-xl w-full max-w-lg overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            <div className="px-5 py-4 border-b border-slate-100 bg-[#541019] text-[#f6d782] flex items-center justify-between">
              <div className="flex items-center gap-2">
                <Ticket className="w-4 h-4 text-[#d8b15a]" />
                <h3 className="font-bold text-sm">Fuel Ticket Details</h3>
              </div>
              <button
                onClick={() => setSelectedTicket(null)}
                className="p-1 rounded-lg text-rose-200 hover:bg-white/10 transition"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <div className="p-5 space-y-4 text-xs">
              <div className="flex items-center justify-between p-3 rounded-xl bg-slate-50 border border-slate-100">
                <div>
                  <div className="text-[10px] text-slate-400 uppercase font-bold">Ticket Identifier</div>
                  <div className="font-mono text-sm font-bold text-[#541019]">{selectedTicket.ticket_number}</div>
                </div>
                <div>{getStatusBadge(selectedTicket.status)}</div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="p-3 rounded-xl border border-slate-100">
                  <div className="text-[10px] text-slate-400 uppercase font-bold">Driver Name</div>
                  <div className="font-semibold text-slate-800 text-sm mt-0.5">{selectedTicket.driver_name}</div>
                  <div className="text-[10px] text-slate-500">@{selectedTicket.driver_username}</div>
                </div>

                <div className="p-3 rounded-xl border border-slate-100">
                  <div className="text-[10px] text-slate-400 uppercase font-bold">Vehicle Allocated</div>
                  <div className="font-semibold text-slate-800 text-sm mt-0.5">{formatBusNumber(selectedTicket.bus_number)}</div>
                  <div className="text-[10px] text-slate-500 font-mono">{selectedTicket.bus_registration}</div>
                </div>

                <div className="p-3 rounded-xl border border-slate-100">
                  <div className="text-[10px] text-slate-400 uppercase font-bold">Requested Quantity</div>
                  <div className="font-bold text-slate-900 text-sm mt-0.5">{selectedTicket.requested_litres} Litres</div>
                  <div className="text-[10px] text-slate-500">{selectedTicket.fuel_type} (Cap: {selectedTicket.fuel_tank_capacity}L)</div>
                </div>

                <div className="p-3 rounded-xl border border-slate-100">
                  <div className="text-[10px] text-slate-400 uppercase font-bold">Odometer at Request</div>
                  <div className="font-bold text-slate-900 text-sm mt-0.5 font-mono">{selectedTicket.odometer_reading} km</div>
                  <div className="text-[10px] text-slate-500">Pre-trip reading</div>
                </div>
              </div>

              <div className="p-3 rounded-xl border border-slate-100">
                <div className="text-[10px] text-slate-400 uppercase font-bold">Reason for Request</div>
                <div className="text-slate-700 text-xs mt-1 leading-relaxed">{selectedTicket.reason}</div>
              </div>

              {selectedTicket.status === 'REJECTED' && selectedTicket.rejection_reason && (
                <div className="p-3 rounded-xl bg-rose-50 border border-rose-200">
                  <div className="text-[10px] text-rose-800 uppercase font-bold">Rejection Reason</div>
                  <div className="text-rose-900 font-semibold text-xs mt-1">{selectedTicket.rejection_reason}</div>
                </div>
              )}

              {selectedTicket.reviewer_name && (
                <div className="p-3 rounded-xl bg-slate-50 border border-slate-100 text-[11px] text-slate-600 flex items-center justify-between">
                  <span>Reviewed By: <strong className="text-slate-800">{selectedTicket.reviewer_name}</strong></span>
                  <span className="font-mono">{formatDateTimeIST(selectedTicket.reviewed_at)}</span>
                </div>
              )}

              {selectedTicket.qr_token && (
                <div className="p-3 rounded-xl bg-amber-50/70 border border-amber-200 text-xs space-y-1.5">
                  <div className="flex items-center justify-between">
                    <span className="font-bold text-amber-900 uppercase text-[10px]">Petrol Bunk Verification</span>
                    <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                      selectedTicket.dispense_status === 'DISPENSED' 
                        ? 'bg-emerald-100 text-emerald-800' 
                        : 'bg-amber-100 text-amber-800'
                    }`}>
                      {selectedTicket.dispense_status === 'DISPENSED' ? 'Dispensed' : 'Pending Dispense'}
                    </span>
                  </div>
                  {selectedTicket.dispense_status === 'DISPENSED' ? (
                    <div className="text-slate-700">
                      Dispensed: <strong className="text-emerald-700">{selectedTicket.dispensed_litres} L</strong> by {selectedTicket.bunk_name || 'Authorized Station'} ({selectedTicket.dispensed_at_ist})
                    </div>
                  ) : (
                    <div className="text-slate-500 font-mono text-[11px] truncate">
                      QR Token: {selectedTicket.qr_token}
                    </div>
                  )}
                </div>
              )}
            </div>

            <div className="px-5 py-3.5 border-t border-slate-100 bg-slate-50 flex items-center justify-end gap-2">
              {isAdmin && selectedTicket.status === 'PENDING' && (
                <>
                  <button
                    onClick={() => {
                      setRejectingTicket(selectedTicket);
                      setRejectionReason('');
                    }}
                    className="px-3.5 py-1.5 rounded-xl bg-rose-600 hover:bg-rose-700 text-white font-semibold text-xs transition"
                  >
                    Reject Ticket
                  </button>
                  <button
                    onClick={() => handleApprove(selectedTicket)}
                    className="px-4 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white font-semibold text-xs transition"
                  >
                    Approve Ticket
                  </button>
                </>
              )}
              <button
                onClick={() => setSelectedTicket(null)}
                className="px-3 py-1.5 rounded-xl border border-slate-200 bg-white hover:bg-slate-100 text-slate-700 font-semibold text-xs transition"
              >
                Close
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Reject Reason Modal */}
      {rejectingTicket && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-slate-900/60 backdrop-blur-xs">
          <div className="bg-white rounded-2xl border border-slate-200 shadow-xl w-full max-w-md overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            <div className="px-5 py-4 border-b border-slate-100 bg-rose-600 text-white flex items-center justify-between">
              <div className="flex items-center gap-2">
                <XCircle className="w-4 h-4" />
                <h3 className="font-bold text-sm">Reject Fuel Ticket</h3>
              </div>
              <button
                onClick={() => setRejectingTicket(null)}
                className="p-1 rounded-lg hover:bg-white/10 transition"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            <form onSubmit={handleRejectSubmit} className="p-5 space-y-4">
              <p className="text-xs text-slate-600">
                You are rejecting ticket <strong className="text-slate-900">{rejectingTicket.ticket_number}</strong> for driver <strong className="text-slate-900">{rejectingTicket.driver_name}</strong> on <strong className="text-slate-900">{formatBusConfirmation(rejectingTicket)}</strong>. Please provide a clear explanation:
              </p>

              <div>
                <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                  Rejection Reason *
                </label>
                <textarea
                  rows={3}
                  value={rejectionReason}
                  onChange={(e) => setRejectionReason(e.target.value)}
                  placeholder="e.g. Tank has sufficient fuel for the scheduled campus run, route cancelled, or odometer discrepancy..."
                  required
                  className="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 focus:border-rose-600 focus:ring-2 focus:ring-rose-500/10 text-slate-900 text-xs outline-hidden"
                />
              </div>

              <div className="pt-2 flex items-center justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setRejectingTicket(null)}
                  className="px-3.5 py-2 rounded-xl border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 font-semibold text-xs transition"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={actionLoading}
                  className="px-4 py-2 rounded-xl bg-rose-600 hover:bg-rose-700 text-white font-semibold text-xs transition shadow-xs disabled:opacity-50"
                >
                  {actionLoading ? 'Rejecting...' : 'Confirm Rejection'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default FuelTickets;
