import React, { useState, useEffect } from 'react';
import { Link } from 'react-router-dom';
import api from '../api/client';
import StatusBadge from '../components/StatusBadge';
import { 
  Search, 
  Filter, 
  MapPin, 
  AlertTriangle, 
  Eye, 
  RefreshCw,
  Users,
  Bus,
  ChevronRight,
  Fuel,
  IndianRupee,
  Gauge
} from 'lucide-react';

const FuelRequests = () => {
  const [records, setRecords] = useState([]);
  const [drivers, setDrivers] = useState([]);
  const [loading, setLoading] = useState(true);
  const [statusFilter, setStatusFilter] = useState('');
  const [driverFilter, setDriverFilter] = useState('');
  const [duplicatesOnly, setDuplicatesOnly] = useState(false);
  const [searchTerm, setSearchTerm] = useState('');

  // Fetch drivers list for filter dropdown
  useEffect(() => {
    const loadDrivers = async () => {
      try {
        const res = await api.get('/drivers');
        setDrivers(res.data.drivers || []);
      } catch (err) {
        console.error('Failed to load drivers for filter:', err);
      }
    };
    loadDrivers();
  }, []);

  const fetchRecords = async () => {
    setLoading(true);
    try {
      const params = {};
      if (statusFilter) params.status = statusFilter;
      if (driverFilter) params.driver_id = driverFilter;
      if (duplicatesOnly) params.duplicates_only = true;

      const res = await api.get('/fuel/records', { params });
      setRecords(res.data.records || []);
    } catch (err) {
      console.error('Failed to load fuel records:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchRecords();
  }, [statusFilter, driverFilter, duplicatesOnly]);

  const filteredRecords = records.filter((r) => {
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
    <div className="space-y-4 sm:space-y-5 max-w-7xl mx-auto">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
        <div>
          <div className="flex items-center gap-2">
            <h2 className="text-lg sm:text-xl md:text-2xl font-bold text-slate-900 font-serif">
              Fuel Submission Queue
            </h2>
            {records.filter(r => r.duplicate_flag).length > 0 && (
              <span className="text-[10px] bg-rose-100 text-rose-800 border border-rose-300 px-2 py-0.5 rounded-full font-bold uppercase tracking-wider shrink-0">
                {records.filter(r => r.duplicate_flag).length} Duplicate
              </span>
            )}
          </div>
          <p className="text-xs text-slate-500 mt-0.5">
            Review driver receipts, verify GPS telemetry, inspect OCR scores, and approve logs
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
        {/* Search Input */}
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

      {/* Submissions Container */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        {/* Responsive Mobile Cards View (Visible on screens < 768px) */}
        <div className="block md:hidden divide-y divide-slate-100">
          {loading ? (
            <div className="text-center py-10 text-xs text-slate-500">
              Loading fuel submissions...
            </div>
          ) : filteredRecords.length === 0 ? (
            <div className="text-center py-10 text-xs text-slate-400 p-4">
              No fuel submissions matched the selected criteria.
            </div>
          ) : (
            filteredRecords.map((r) => (
              <div key={r.id} className="p-3.5 space-y-3 hover:bg-slate-50/70 transition">
                {/* Card Top: Ref Code & Status */}
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-1.5">
                    <span className="font-mono font-bold text-xs text-[#541019]">
                      {r.reference_code}
                    </span>
                    {r.duplicate_flag && (
                      <span className="text-[9px] text-rose-700 bg-rose-50 border border-rose-200 px-1 py-0.2 rounded font-bold">
                        Duplicate
                      </span>
                    )}
                  </div>
                  <StatusBadge status={r.status} isDuplicate={r.duplicate_flag} />
                </div>

                {/* Card Mid: Bus, Driver, Date */}
                <div className="grid grid-cols-2 gap-2 text-xs bg-slate-50 p-2.5 rounded-lg border border-slate-100">
                  <div>
                    <span className="text-[10px] text-slate-400 uppercase font-bold block">Vehicle</span>
                    <div className="flex items-center gap-1 font-bold text-slate-800">
                      <Bus className="w-3 h-3 text-[#541019]" />
                      <span>{r.bus_number}</span>
                    </div>
                    <span className="text-[10px] text-slate-500 font-mono block">{r.bus_registration}</span>
                  </div>

                  <div>
                    <span className="text-[10px] text-slate-400 uppercase font-bold block">Driver</span>
                    <span className="font-bold text-slate-800 block truncate">{r.driver_name}</span>
                    <span className="text-[10px] text-slate-500 block truncate">{r.fuel_station_name}</span>
                  </div>
                </div>

                {/* Card Numbers 3-col: Fuel, Rate, Total */}
                <div className="grid grid-cols-3 gap-2 text-center text-xs bg-slate-50/50 p-2 rounded-lg border border-slate-100">
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Volume</span>
                    <span className="font-bold text-slate-900 font-mono">{r.fuel_litres} L</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Rate</span>
                    <span className="font-medium text-slate-700 font-mono">₹{r.rate_per_litre}</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Total Cost</span>
                    <span className="font-bold text-[#541019] font-mono">₹{r.total_cost}</span>
                  </div>
                </div>

                {/* Card Footer: Odometer + Review Button */}
                <div className="flex items-center justify-between gap-2 pt-1">
                  <div className="text-[11px] text-slate-500 font-mono flex items-center gap-1">
                    <Gauge className="w-3.5 h-3.5 text-slate-400" />
                    <span>{r.odometer_reading ? `${r.odometer_reading.toLocaleString()} km` : '—'}</span>
                  </div>

                  <Link
                    to={`/requests/${r.id}`}
                    className="inline-flex items-center justify-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#541019] text-white hover:bg-[#68131f] text-xs font-semibold shadow-sm transition active:scale-[0.98]"
                  >
                    <span>Inspect</span>
                    <ChevronRight className="w-3.5 h-3.5" />
                  </Link>
                </div>
              </div>
            ))
          )}
        </div>

        {/* Desktop Data Table (Visible on screens >= 768px) */}
        <div className="hidden md:block overflow-x-auto">
          <table className="w-full text-left border-collapse text-xs">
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
                    No fuel submissions matched the selected criteria.
                  </td>
                </tr>
              ) : (
                filteredRecords.map((r) => (
                  <tr key={r.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 font-mono font-bold text-[#541019]">
                      <div className="flex flex-col">
                        <span>{r.reference_code}</span>
                        {r.duplicate_flag && (
                          <span className="text-[9px] text-rose-700 bg-rose-50 border border-rose-200 px-1.5 py-0.2 rounded font-bold w-fit mt-0.5">
                            Duplicate
                          </span>
                        )}
                      </div>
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
                      <button
                        onClick={() => setDriverFilter(r.driver_id)}
                        className="hover:underline hover:text-blue-600 block text-left"
                      >
                        {r.driver_name}
                      </button>
                      <span className="text-[10px] text-slate-400 block truncate max-w-[140px]">
                        {r.fuel_station_name}
                      </span>
                    </td>
                    <td className="py-3 px-4 text-slate-600">
                      {r.bill_date ? new Date(r.bill_date).toLocaleDateString() : '—'}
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
                      <StatusBadge status={r.status} isDuplicate={r.duplicate_flag} />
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
