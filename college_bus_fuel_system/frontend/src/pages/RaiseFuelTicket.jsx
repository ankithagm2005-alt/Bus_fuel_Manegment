import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import StatusBadge from '../components/StatusBadge';
import { formatDateIST, formatTimeIST, getCurrentISTDateTime } from '../utils/dateUtils';
import { 
  Ticket, 
  Bus as BusIcon, 
  Fuel, 
  Gauge, 
  Clock, 
  AlertCircle, 
  CheckCircle2, 
  Send, 
  FileText, 
  ArrowRight,
  Info
} from 'lucide-react';

const RaiseFuelTicket = () => {
  const { user } = useAuth();
  const navigate = useNavigate();

  const [assignedBus, setAssignedBus] = useState(null);
  const [loadingBus, setLoadingBus] = useState(true);
  const [myTickets, setMyTickets] = useState([]);
  const [loadingTickets, setLoadingTickets] = useState(true);

  // Form states
  const [requestedLitres, setRequestedLitres] = useState('');
  const [reason, setReason] = useState('');
  const [odometerReading, setOdometerReading] = useState('');
  const [fuelType, setFuelType] = useState('DIESEL');
  const [submitting, setSubmitting] = useState(false);
  const [errorMsg, setErrorMsg] = useState('');
  const [successMsg, setSuccessMsg] = useState('');

  // Fetch driver assigned bus
  useEffect(() => {
    const fetchBus = async () => {
      setLoadingBus(true);
      try {
        const res = await api.get('/buses/my-assigned');
        const bus = res.data?.bus || null;
        setAssignedBus(bus);
        if (bus) {
          setFuelType(bus.fuel_type || 'DIESEL');
          setOdometerReading(String(bus.current_odometer || ''));
        }
      } catch (err) {
        console.error('Failed to load assigned bus:', err);
      } finally {
        setLoadingBus(false);
      }
    };

    fetchBus();
    fetchTickets();
  }, []);

  const fetchTickets = async () => {
    setLoadingTickets(true);
    try {
      const res = await api.get('/tickets');
      setMyTickets(res.data?.tickets || []);
    } catch (err) {
      console.error('Failed to load tickets:', err);
    } finally {
      setLoadingTickets(false);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMsg('');
    setSuccessMsg('');

    if (!assignedBus) {
      setErrorMsg('No active bus is assigned to your profile. Please contact the administrator.');
      return;
    }

    const litresNum = parseFloat(requestedLitres);
    if (isNaN(litresNum) || litresNum <= 0) {
      setErrorMsg('Please enter a valid fuel quantity greater than 0 litres.');
      return;
    }

    const tankCap = parseFloat(assignedBus.fuel_tank_capacity) || 200;
    if (litresNum > tankCap) {
      setErrorMsg(`Requested quantity (${litresNum}L) exceeds fuel tank capacity of Bus #${assignedBus.bus_number} (${tankCap}L).`);
      return;
    }

    const busExpectedFuel = (assignedBus.fuel_type || 'DIESEL').toUpperCase();
    if (fuelType.toUpperCase() !== busExpectedFuel) {
      setErrorMsg(`Incompatible fuel type '${fuelType}'. Bus #${assignedBus.bus_number} requires ${busExpectedFuel}.`);
      return;
    }

    if (!reason.trim()) {
      setErrorMsg('Please provide a specific reason for requesting fuel.');
      return;
    }

    const odoNum = parseFloat(odometerReading);
    if (isNaN(odoNum) || odoNum < 0) {
      setErrorMsg('Please enter a valid current odometer reading.');
      return;
    }

    setSubmitting(true);
    try {
      const payload = {
        bus_id: assignedBus.id,
        fuel_type: fuelType,
        requested_litres: litresNum,
        reason: reason.trim(),
        odometer_reading: odoNum
      };

      const res = await api.post('/tickets', payload);
      setSuccessMsg(res.data?.message || 'Fuel ticket raised successfully!');
      setRequestedLitres('');
      setReason('');
      fetchTickets();
    } catch (err) {
      console.error('Ticket submission error:', err);
      setErrorMsg(err.response?.data?.error || 'Failed to raise fuel ticket. Please try again.');
    } finally {
      setSubmitting(false);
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

  return (
    <div className="max-w-5xl mx-auto space-y-6 pb-12">
      {/* Header */}
      <div className="pb-3 border-b border-slate-200">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-xl bg-[#541019] text-[#f6d782] flex items-center justify-center font-bold shadow-sm">
            <Ticket className="w-5 h-5 text-[#d8b15a]" />
          </div>
          <div>
            <h1 className="text-xl sm:text-2xl font-bold text-slate-900 font-serif">
              Raise Fuel Ticket
            </h1>
            <p className="text-xs text-slate-500 mt-0.5">
              Submit pre-refuelling authorization request for Administrator approval
            </p>
          </div>
        </div>
      </div>

      {/* Notice Banner */}
      <div className="p-4 rounded-xl bg-blue-50/80 border border-blue-200 text-blue-900 text-xs flex items-start gap-3 shadow-xs">
        <Info className="w-4 h-4 text-blue-600 shrink-0 mt-0.5" />
        <div className="space-y-1">
          <p className="font-semibold text-blue-950">Mandatory Authorization Protocol</p>
          <p className="text-blue-800">
            Institutional policy requires all refuelling requests to be approved by the Administrator before visiting the petrol station. Once approved, you can proceed to refuel and submit your pump bill.
          </p>
        </div>
      </div>

      {/* Ticket Creation Form Card */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-xs overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-100 bg-slate-50/70 flex items-center justify-between">
          <h2 className="text-sm font-bold text-slate-800 flex items-center gap-2">
            <Send className="w-4 h-4 text-[#541019]" />
            New Fuel Ticket Request
          </h2>
          <span className="text-[11px] font-semibold text-slate-500 flex items-center gap-1.5 font-mono">
            <Clock className="w-3.5 h-3.5" />
            {getCurrentISTDateTime()}
          </span>
        </div>

        <form onSubmit={handleSubmit} className="p-5 sm:p-6 space-y-5">
          {errorMsg && (
            <div className="p-3.5 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs flex items-start gap-2">
              <AlertCircle className="w-4 h-4 text-rose-600 shrink-0 mt-0.5" />
              <div className="font-semibold">{errorMsg}</div>
            </div>
          )}

          {successMsg && (
            <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs flex items-start gap-2">
              <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0 mt-0.5" />
              <div className="font-semibold">{successMsg}</div>
            </div>
          )}

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 sm:gap-5">
            {/* Driver Name (Auto-populated) */}
            <div>
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                Driver Name (Account)
              </label>
              <input
                type="text"
                readOnly
                value={user?.full_name || user?.username || ''}
                className="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 bg-slate-100 text-slate-700 text-sm font-semibold cursor-not-allowed"
              />
              <p className="text-[10px] text-slate-400 mt-1">Logged-in driver profile</p>
            </div>

            {/* Assigned Bus (Auto-populated) */}
            <div>
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                Assigned Bus
              </label>
              {loadingBus ? (
                <div className="h-10 bg-slate-100 rounded-xl animate-pulse"></div>
              ) : assignedBus ? (
                <div className="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 bg-slate-100 text-slate-800 text-sm font-semibold flex items-center justify-between">
                  <span>Bus #{assignedBus.bus_number} ({assignedBus.registration_number})</span>
                  <span className="text-[11px] font-bold text-[#541019] bg-[#541019]/10 px-2 py-0.5 rounded-md">
                    Cap: {assignedBus.fuel_tank_capacity}L
                  </span>
                </div>
              ) : (
                <div className="w-full px-3.5 py-2.5 rounded-xl border border-rose-200 bg-rose-50 text-rose-700 text-xs font-semibold">
                  No active bus assigned. Contact Fleet Admin.
                </div>
              )}
              <p className="text-[10px] text-slate-400 mt-1">Vehicle allocated for campus routes</p>
            </div>

            {/* Fuel Type (Validated against bus) */}
            <div>
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                Fuel Type (Matched to Bus)
              </label>
              <input
                type="text"
                readOnly
                value={fuelType}
                className="w-full px-3.5 py-2.5 rounded-xl border border-slate-200 bg-slate-100 text-slate-700 text-sm font-bold cursor-not-allowed"
              />
              <p className="text-[10px] text-slate-400 mt-1">
                Strictly validated: Must match Bus #{assignedBus?.bus_number || ''} engine type
              </p>
            </div>

            {/* Requested Fuel Quantity */}
            <div>
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                Required Fuel Quantity (Litres) *
              </label>
              <div className="relative">
                <input
                  type="number"
                  step="0.01"
                  min="1"
                  max={assignedBus?.fuel_tank_capacity || 200}
                  value={requestedLitres}
                  onChange={(e) => setRequestedLitres(e.target.value)}
                  placeholder={`e.g. 45.0 (Max ${assignedBus?.fuel_tank_capacity || 200}L)`}
                  required
                  className="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 focus:border-[#541019] focus:ring-2 focus:ring-[#541019]/10 text-slate-900 text-sm font-semibold outline-hidden pr-12"
                />
                <span className="absolute right-3.5 top-2.5 text-xs font-bold text-slate-400">LITRES</span>
              </div>
              <p className="text-[10px] text-slate-400 mt-1">
                Must not exceed tank capacity ({assignedBus?.fuel_tank_capacity || '...'}L)
              </p>
            </div>

            {/* Current Odometer Reading */}
            <div>
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                Current Odometer Reading (km) *
              </label>
              <div className="relative">
                <input
                  type="number"
                  step="0.1"
                  value={odometerReading}
                  onChange={(e) => setOdometerReading(e.target.value)}
                  placeholder="e.g. 121300"
                  required
                  className="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 focus:border-[#541019] focus:ring-2 focus:ring-[#541019]/10 text-slate-900 text-sm font-semibold outline-hidden pr-12"
                />
                <span className="absolute right-3.5 top-2.5 text-xs font-bold text-slate-400">KM</span>
              </div>
              <p className="text-[10px] text-slate-400 mt-1">Verify against physical dashboard cluster</p>
            </div>

            {/* Request Reason */}
            <div className="md:col-span-2">
              <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider mb-1.5">
                Reason for Requesting Fuel *
              </label>
              <textarea
                rows={2}
                value={reason}
                onChange={(e) => setReason(e.target.value)}
                placeholder="e.g. Regular scheduled student pickup route (Route 4), inter-campus shuttle, or academic field trip..."
                required
                className="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 focus:border-[#541019] focus:ring-2 focus:ring-[#541019]/10 text-slate-900 text-sm outline-hidden"
              />
              <p className="text-[10px] text-slate-400 mt-1">
                Provided to the Administrator for audit compliance and approval
              </p>
            </div>
          </div>

          {/* Submit Button */}
          <div className="pt-2 flex justify-end">
            <button
              type="submit"
              disabled={submitting || !assignedBus}
              className="w-full sm:w-auto px-6 py-2.5 rounded-xl bg-[#541019] text-[#f6d782] font-semibold text-xs flex items-center justify-center gap-2 hover:bg-[#430c14] active:scale-98 transition shadow-sm disabled:opacity-50 disabled:cursor-not-allowed"
            >
              {submitting ? (
                <>
                  <div className="w-3.5 h-3.5 border-2 border-white/50 border-t-white rounded-full animate-spin"></div>
                  Submitting Ticket...
                </>
              ) : (
                <>
                  <Send className="w-3.5 h-3.5" />
                  Submit Fuel Ticket
                </>
              )}
            </button>
          </div>
        </form>
      </div>

      {/* Driver's Fuel Tickets History */}
      <div className="bg-white rounded-2xl border border-slate-200 shadow-xs overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-100 bg-slate-50/70 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <FileText className="w-4 h-4 text-[#541019]" />
            <h2 className="text-sm font-bold text-slate-800">My Fuel Tickets</h2>
            <span className="text-[11px] font-bold text-slate-600 bg-slate-200/70 px-2 py-0.5 rounded-full">
              {myTickets.length}
            </span>
          </div>
          <button
            onClick={fetchTickets}
            className="text-xs font-semibold text-[#541019] hover:underline"
          >
            Refresh
          </button>
        </div>

        {loadingTickets ? (
          <div className="p-8 text-center text-slate-400 text-xs">Loading ticket history...</div>
        ) : myTickets.length === 0 ? (
          <div className="p-8 text-center text-slate-400 text-xs">
            No fuel tickets raised yet. Fill the form above to raise your first ticket.
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left border-collapse text-xs">
              <thead>
                <tr className="border-b border-slate-200 bg-slate-50 text-[11px] font-bold text-slate-600 uppercase tracking-wider">
                  <th className="py-3 px-4">Ticket ID</th>
                  <th className="py-3 px-4">Bus</th>
                  <th className="py-3 px-4">Quantity</th>
                  <th className="py-3 px-4">Reason</th>
                  <th className="py-3 px-4">Odometer</th>
                  <th className="py-3 px-4">Date</th>
                  <th className="py-3 px-4">Status</th>
                  <th className="py-3 px-4 text-right">Action</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {myTickets.map((t) => (
                  <tr key={t.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3.5 px-4 font-mono font-bold text-[#541019]">
                      {t.ticket_number}
                    </td>
                    <td className="py-3.5 px-4">
                      <div className="font-semibold text-slate-800">Bus #{t.bus_number}</div>
                      <div className="text-[10px] text-slate-400">{t.bus_registration}</div>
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
                      {t.status === 'REJECTED' && t.rejection_reason && (
                        <div className="text-[10px] text-rose-700 font-medium mt-1 max-w-xs truncate" title={t.rejection_reason}>
                          Reason: {t.rejection_reason}
                        </div>
                      )}
                    </td>
                    <td className="py-3.5 px-4 text-right">
                      {t.status === 'APPROVED' ? (
                        <button
                          onClick={() => navigate(`/submit-bill?ticket_id=${t.id}`)}
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-700 text-white font-semibold text-xs shadow-xs transition"
                        >
                          Submit Bill
                          <ArrowRight className="w-3 h-3" />
                        </button>
                      ) : t.status === 'BILL_SUBMITTED' ? (
                        <span className="text-[11px] font-semibold text-slate-400">
                          Bill Logged
                        </span>
                      ) : t.status === 'REJECTED' ? (
                        <button
                          onClick={() => {
                            setRequestedLitres(String(t.requested_litres));
                            setReason(t.reason);
                            window.scrollTo({ top: 0, behavior: 'smooth' });
                          }}
                          className="text-[11px] font-semibold text-[#541019] hover:underline"
                        >
                          Retry Ticket
                        </button>
                      ) : (
                        <span className="text-[11px] font-semibold text-amber-600">
                          In Review
                        </span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

export default RaiseFuelTicket;
