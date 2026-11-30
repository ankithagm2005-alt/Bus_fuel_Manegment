import React, { useState, useEffect } from 'react';
import { Link } from 'react-router-dom';
import api from '../api/client';
import StatusBadge from '../components/StatusBadge';
import { formatDateIST, formatTimeIST } from '../utils/dateUtils';
import { 
  Search, 
  Eye, 
  RefreshCw,
  Bus,
  ChevronRight,
  Gauge
} from 'lucide-react';

const FuelRequests = () => {
  const [records, setRecords] = useState([]);
  const [loading, setLoading] = useState(true);
  const [searchTerm, setSearchTerm] = useState('');

  const fetchRecords = async () => {
    setLoading(true);
    try {
      const res = await api.get('/fuel/records', { params: { status: 'PENDING' } });
      setRecords(res.data.records || []);
    } catch (err) {
      console.error('Failed to load pending fuel records:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchRecords();
  }, []);

  const pendingRecords = records.filter((r) => r.status === 'PENDING');

  const filteredRecords = pendingRecords.filter((r) => {
    if (!searchTerm) return true;
    const term = searchTerm.toLowerCase();
    return (
      r.reference_code?.toLowerCase().includes(term) ||
      r.bus_number?.toLowerCase().includes(term) ||
      r.driver_name?.toLowerCase().includes(term) ||
      r.fuel_station_name?.toLowerCase().includes(term) ||
      r.fuel_type?.toLowerCase().includes(term)
    );
  });

  return (
    <div className="space-y-4 sm:space-y-5 max-w-7xl mx-auto w-full min-w-0 overflow-x-hidden md:overflow-x-visible">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
        <div>
          <div className="flex items-center gap-2">
            <h2 className="text-lg sm:text-xl md:text-2xl font-bold text-slate-900 font-serif">
              Fuel Submission Queue
            </h2>
            <span className="text-[10px] bg-amber-100 text-amber-900 font-bold px-2 py-0.5 rounded-full uppercase tracking-wider shrink-0 border border-amber-300">
              Pending Review Only ({pendingRecords.length})
            </span>
          </div>
          <p className="text-xs text-slate-500 mt-0.5">
            Review pending driver fuel bills and approve or reject submissions
          </p>
        </div>
        <div className="flex items-center gap-2 self-start sm:self-auto">
          <button
            onClick={fetchRecords}
            disabled={loading}
            className="flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition active:scale-[0.98] disabled:opacity-50"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {/* Search Bar */}
      <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
        <div className="relative w-full">
          <Search className="w-4 h-4 text-slate-400 absolute left-3 top-2.5" />
          <input
            type="text"
            placeholder="Search ref, bus, driver, fuel station..."
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            className="w-full pl-9 pr-3 py-2 text-xs border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
          />
        </div>
      </div>

      {/* Fuel Submissions Table (Horizontally scrollable on mobile) */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse text-xs whitespace-nowrap">
            <thead>
              <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 uppercase text-[11px] font-bold">
                <th className="py-3 px-4">Ref Code</th>
                <th className="py-3 px-4">Bus & Fuel</th>
                <th className="py-3 px-4">Driver</th>
                <th className="py-3 px-4">Date</th>
                <th className="py-3 px-4">Volume & Rate</th>
                <th className="py-3 px-4">Total Cost</th>
                <th className="py-3 px-4">Odometer</th>
                <th className="py-3 px-4">Status</th>
                <th className="py-3 px-4 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {loading ? (
                <tr>
                  <td colSpan="9" className="text-center py-10 text-slate-500">
                    Loading fuel submissions...
                  </td>
                </tr>
              ) : filteredRecords.length === 0 ? (
                <tr>
                  <td colSpan="9" className="text-center py-10 text-slate-400">
                    No pending fuel submissions requiring review.
                  </td>
                </tr>
              ) : (
                filteredRecords.map((r) => (
                  <tr key={r.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 font-mono font-bold text-[#541019]">
                      <div>{r.reference_code}</div>
                      {r.ticket_number && (
                        <div className="text-[10px] font-semibold text-emerald-700 bg-emerald-50 px-1.5 py-0.5 rounded border border-emerald-200 mt-0.5 inline-block">
                          Ticket: {r.ticket_number}
                        </div>
                      )}
                    </td>
                    <td className="py-3 px-4">
                      <div className="flex items-center gap-1.5">
                        <Bus className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                        <span className="font-bold text-slate-900">{r.bus_number}</span>
                      </div>
                      <div className="flex items-center gap-1 mt-0.5">
                        <span className="text-[10px] text-slate-400 font-mono">{r.bus_registration}</span>
                        <span className="text-[9px] px-1 py-0.2 rounded font-bold bg-blue-50 text-blue-700">
                          {r.fuel_type || 'DIESEL'}
                        </span>
                      </div>
                    </td>
                    <td className="py-3 px-4 font-medium text-slate-800">
                      <span className="block text-left">
                        {r.driver_name}
                      </span>
                      <span className="text-[10px] text-slate-400 block truncate max-w-[140px]">
                        {r.fuel_station_name}
                      </span>
                    </td>
                    <td className="py-3 px-4 whitespace-nowrap">
                      <div className="font-semibold text-slate-700">{formatDateIST(r.bill_date)}</div>
                      <div className="text-[10px] text-slate-400 font-mono">{formatTimeIST(r.bill_date)}</div>
                    </td>
                    <td className="py-3 px-4">
                      <span className="font-bold text-slate-900 block font-mono">{r.fuel_litres} L</span>
                      <span className="text-[10px] text-slate-500 block font-mono">₹{r.rate_per_litre} / L</span>
                    </td>
                    <td className="py-3 px-4 font-bold text-[#541019] font-mono">
                      ₹{r.total_cost.toLocaleString('en-IN', { minimumFractionDigits: 2 })}
                    </td>
                    <td className="py-3 px-4 font-mono text-slate-700">
                      {r.odometer_reading ? `${r.odometer_reading.toLocaleString()} km` : '—'}
                    </td>
                    <td className="py-3 px-4">
                      <StatusBadge status={r.status} />
                    </td>
                    <td className="py-3 px-4 text-right">
                      <Link
                        to={`/requests/${r.id}`}
                        className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition"
                      >
                        <Eye className="w-3.5 h-3.5 text-slate-500" />
                        <span>Review</span>
                      </Link>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};

export default FuelRequests;
