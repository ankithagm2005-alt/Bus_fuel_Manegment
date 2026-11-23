import React, { useState, useEffect, useMemo } from 'react';
import { Link } from 'react-router-dom';
import api from '../api/client';
import StatusBadge from '../components/StatusBadge';
import SecureBillModal from '../components/SecureBillModal';
import { 
  Users, 
  Bus, 
  Fuel, 
  IndianRupee, 
  Search, 
  FileText, 
  Eye, 
  RefreshCw,
  Clock,
  CheckCircle,
  Filter,
  ChevronRight,
  Gauge
} from 'lucide-react';

const DriverBills = () => {
  const [records, setRecords] = useState([]);
  const [drivers, setDrivers] = useState([]);
  const [loading, setLoading] = useState(true);
  const [selectedDriverId, setSelectedDriverId] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [searchTerm, setSearchTerm] = useState('');

  // Bill preview modal
  const [selectedBillRecord, setSelectedBillRecord] = useState(null);

  const fetchData = async () => {
    setLoading(true);
    try {
      const [recordsRes, driversRes] = await Promise.all([
        api.get('/fuel/records'),
        api.get('/drivers')
      ]);
      setRecords(recordsRes.data.records || []);
      setDrivers(driversRes.data.drivers || []);
    } catch (err) {
      console.error('Failed to load driver bills data:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchData();
  }, []);

  // Filter records based on driver, status, and search query
  const filteredRecords = useMemo(() => {
    return records.filter(r => {
      // Driver filter
      if (selectedDriverId && String(r.driver_id) !== String(selectedDriverId)) {
        return false;
      }
      // Status filter
      if (statusFilter && r.status !== statusFilter) {
        return false;
      }
      // Search term
      if (searchTerm.trim()) {
        const q = searchTerm.toLowerCase();
        const matchesRef = r.reference_code?.toLowerCase().includes(q);
        const matchesDriver = r.driver_name?.toLowerCase().includes(q);
        const matchesBus = r.bus_number?.toLowerCase().includes(q) || r.bus_registration?.toLowerCase().includes(q);
        const matchesStation = r.fuel_station_name?.toLowerCase().includes(q);
        if (!matchesRef && !matchesDriver && !matchesBus && !matchesStation) {
          return false;
        }
      }
      return true;
    });
  }, [records, selectedDriverId, statusFilter, searchTerm]);

  // Overall metrics calculation
  const metrics = useMemo(() => {
    const totalBills = records.length;
    const approved = records.filter(r => r.status === 'APPROVED');
    const pending = records.filter(r => r.status === 'PENDING');
    const approvedSpend = approved.reduce((sum, r) => sum + (Number(r.total_cost) || 0), 0);
    const totalVolume = records.reduce((sum, r) => sum + (Number(r.fuel_litres) || 0), 0);
    return {
      totalBills,
      approvedSpend,
      pendingCount: pending.length,
      totalVolume,
      driverCount: drivers.length
    };
  }, [records, drivers]);

  return (
    <div className="space-y-4 sm:space-y-6 max-w-7xl mx-auto">
      {/* Page Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pb-1">
        <div>
          <h2 className="text-lg sm:text-xl md:text-2xl font-bold text-slate-900 font-serif flex items-center gap-2">
            <span>Driver Bills & Fuel Receipts</span>
            <span className="text-[10px] bg-[#d8b15a] text-[#3d0910] font-bold px-2 py-0.5 rounded-full uppercase tracking-wider shrink-0">
              Audit Portal
            </span>
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Browse, inspect, and verify fuel claims, scanned bill receipts, and odometer readings
          </p>
        </div>

        <button
          onClick={fetchData}
          disabled={loading}
          className="flex items-center gap-1.5 px-3 py-1.5 sm:py-2 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition disabled:opacity-50 self-start sm:self-auto active:scale-[0.98]"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
          <span>Refresh Bills</span>
        </button>
      </div>

      {/* 4 Summary Cards */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-2.5 sm:gap-4">
        {/* Total Bills */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Total Bills</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-[#fdf2f4] text-[#541019] flex items-center justify-center">
              <FileText className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-slate-900 font-mono">
            {metrics.totalBills} Bills
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Across {metrics.driverCount} drivers</p>
        </div>

        {/* Approved Spend */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Approved Value</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-[#fdf2f4] text-[#541019] flex items-center justify-center">
              <IndianRupee className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-[#541019] font-mono truncate">
            ₹{metrics.approvedSpend.toLocaleString('en-IN', { maximumFractionDigits: 0 })}
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Verified institutional spend</p>
        </div>

        {/* Pending Review */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Pending Review</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-amber-50 text-amber-700 flex items-center justify-center">
              <Clock className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-amber-700 font-mono">
            {metrics.pendingCount} Bills
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Awaiting review</p>
        </div>

        {/* Total Volume */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Fuel Drawn</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-emerald-50 text-emerald-700 flex items-center justify-center">
              <Fuel className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-slate-900 font-mono truncate">
            {metrics.totalVolume.toLocaleString('en-IN', { maximumFractionDigits: 1 })} L
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Diesel volume issued</p>
        </div>
      </div>

      {/* Filter and Search Bar */}
      <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm flex flex-col md:flex-row items-stretch md:items-center justify-between gap-3">
        {/* Search Input */}
        <div className="relative w-full md:w-72">
          <Search className="w-4 h-4 text-slate-400 absolute left-3 top-2.5" />
          <input
            type="text"
            placeholder="Search ref, driver, bus, station..."
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            className="w-full pl-9 pr-3 py-2 text-xs border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
          />
        </div>

        {/* Dropdowns */}
        <div className="flex flex-col sm:flex-row flex-wrap items-stretch sm:items-center gap-2.5 sm:gap-3 w-full md:w-auto">
          {/* Driver Select */}
          <select
            value={selectedDriverId}
            onChange={(e) => setSelectedDriverId(e.target.value)}
            className="w-full sm:w-auto text-xs border border-slate-300 rounded-lg px-2.5 py-2 bg-white text-slate-700 focus:outline-none focus:ring-2 focus:ring-[#541019]"
          >
            <option value="">All Drivers ({drivers.length})</option>
            {drivers.map(d => (
              <option key={d.id} value={d.id}>
                {d.full_name} ({d.assigned_bus_number || 'Unassigned'})
              </option>
            ))}
          </select>

          {/* Status Select */}
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="w-full sm:w-auto text-xs border border-slate-300 rounded-lg px-3 py-2 bg-white text-slate-700 focus:outline-none focus:ring-2 focus:ring-[#541019]"
          >
            <option value="">All Statuses</option>
            <option value="APPROVED">Approved Only</option>
            <option value="PENDING">Pending Only</option>
            <option value="CORRECTION_REQUIRED">Correction Needed</option>
            <option value="REJECTED">Rejected</option>
          </select>

          {/* Reset Filters */}
          {(selectedDriverId || statusFilter || searchTerm) && (
            <button
              onClick={() => {
                setSelectedDriverId('');
                setStatusFilter('');
                setSearchTerm('');
              }}
              className="text-xs text-rose-700 hover:text-rose-900 font-semibold px-2 py-1 text-center"
            >
              Clear Filters
            </button>
          )}
        </div>
      </div>

      {/* Driver Bills Register */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="p-3.5 sm:p-4 border-b border-slate-100 flex items-center justify-between">
          <h3 className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-2">
            <span>Submitted Fuel Bills</span>
            <span className="text-slate-400 font-normal">
              ({filteredRecords.length} {filteredRecords.length === 1 ? 'record' : 'records'})
            </span>
          </h3>
          <span className="text-[11px] text-slate-400 hidden sm:inline">
            Verified institutional fuel receipts
          </span>
        </div>

        {/* Mobile Cards List (< 768px) */}
        <div className="block md:hidden divide-y divide-slate-100">
          {loading ? (
            <div className="text-center py-10 text-xs text-slate-500">
              Loading driver bills...
            </div>
          ) : filteredRecords.length === 0 ? (
            <div className="text-center py-10 text-xs text-slate-400 p-4">
              No fuel bills found matching your filter criteria.
            </div>
          ) : (
            filteredRecords.map(r => (
              <div key={r.id} className="p-3.5 space-y-2.5 hover:bg-slate-50/70 transition">
                {/* Row 1: Ref Code + Status */}
                <div className="flex items-center justify-between gap-2">
                  <span className="font-mono font-bold text-xs text-[#541019]">
                    {r.reference_code}
                  </span>
                  <StatusBadge status={r.status} />
                </div>

                {/* Row 2: Driver & Bus details */}
                <div className="bg-slate-50 p-2.5 rounded-lg border border-slate-100 flex items-center justify-between text-xs">
                  <div>
                    <span className="font-bold text-slate-800 block">{r.driver_name || 'Unassigned'}</span>
                    <span className="text-[10px] text-slate-400 font-mono">Driver ID: #{r.driver_id}</span>
                  </div>
                  <div className="text-right">
                    <span className="font-bold text-slate-800 block">{r.bus_number}</span>
                    <span className="text-[10px] text-slate-500 font-mono">{r.bus_registration}</span>
                  </div>
                </div>

                {/* Row 3: Financials & Volume */}
                <div className="grid grid-cols-3 gap-2 bg-slate-50/50 p-2 rounded-lg border border-slate-100 text-center text-xs">
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Volume</span>
                    <span className="font-bold text-slate-900 font-mono">{r.fuel_litres} L</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Rate</span>
                    <span className="font-medium text-slate-700 font-mono">₹{r.rate_per_litre}</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Total</span>
                    <span className="font-bold text-[#541019] font-mono">₹{r.total_cost}</span>
                  </div>
                </div>

                {/* Row 4: Actions (Inspect / View Receipt) */}
                <div className="flex items-center justify-between gap-2 pt-1">
                  <div className="text-[11px] text-slate-500 font-mono flex items-center gap-1">
                    <Gauge className="w-3.5 h-3.5 text-slate-400" />
                    <span>{r.odometer_reading ? `${r.odometer_reading.toLocaleString()} km` : '—'}</span>
                  </div>

                  <div className="flex items-center gap-1.5">
                    {r.bill_image_filename && (
                      <button
                        onClick={() => setSelectedBillRecord(r)}
                        className="px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white text-slate-700 hover:bg-slate-50 text-xs font-semibold shadow-xs flex items-center gap-1"
                      >
                        <FileText className="w-3.5 h-3.5 text-[#541019]" />
                        <span>Bill</span>
                      </button>
                    )}
                    <Link
                      to={`/requests/${r.id}`}
                      className="px-2.5 py-1.5 rounded-lg bg-[#541019] text-white hover:bg-[#68131f] text-xs font-semibold shadow-xs flex items-center gap-1"
                    >
                      <span>Review</span>
                      <ChevronRight className="w-3.5 h-3.5" />
                    </Link>
                  </div>
                </div>
              </div>
            ))
          )}
        </div>

        {/* Desktop Table (>= 768px) */}
        <div className="hidden md:block overflow-x-auto">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 uppercase text-[11px] font-bold">
                <th className="py-3 px-4">Ref Code</th>
                <th className="py-3 px-4">Driver</th>
                <th className="py-3 px-4">Bus & Station</th>
                <th className="py-3 px-4">Date</th>
                <th className="py-3 px-4">Volume & Rate</th>
                <th className="py-3 px-4">Total Amount</th>
                <th className="py-3 px-4">Odometer</th>
                <th className="py-3 px-4">Status</th>
                <th className="py-3 px-4 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {loading ? (
                <tr>
                  <td colSpan="9" className="text-center py-10 text-slate-400">
                    Loading driver bills...
                  </td>
                </tr>
              ) : filteredRecords.length === 0 ? (
                <tr>
                  <td colSpan="9" className="text-center py-10 text-slate-400">
                    No fuel bills found matching your filter criteria.
                  </td>
                </tr>
              ) : (
                filteredRecords.map(r => (
                  <tr key={r.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 font-mono font-bold text-[#541019]">
                      {r.reference_code}
                    </td>
                    <td className="py-3 px-4">
                      <span className="font-bold text-slate-900 block">{r.driver_name || 'Unassigned'}</span>
                      <span className="text-[10px] text-slate-400 font-mono">Driver ID: #{r.driver_id}</span>
                    </td>
                    <td className="py-3 px-4">
                      <div className="flex items-center gap-1.5">
                        <Bus className="w-3.5 h-3.5 text-[#541019] shrink-0" />
                        <span className="font-bold text-slate-900">{r.bus_number}</span>
                        {r.bus_registration && (
                          <span className="text-[10px] text-slate-500 font-mono">({r.bus_registration})</span>
                        )}
                      </div>
                      <span className="text-[11px] text-slate-500 block truncate max-w-[180px]">
                        {r.fuel_station_name || 'IOC Station'}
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
                      ₹{Number(r.total_cost || 0).toLocaleString('en-IN', { minimumFractionDigits: 2 })}
                    </td>
                    <td className="py-3 px-4 font-mono text-slate-700">
                      {r.odometer_reading ? `${r.odometer_reading.toLocaleString()} km` : '—'}
                    </td>
                    <td className="py-3 px-4">
                      <StatusBadge status={r.status} />
                    </td>
                    <td className="py-3 px-4 text-right space-x-1.5 whitespace-nowrap">
                      {r.bill_image_filename && (
                        <button
                          onClick={() => setSelectedBillRecord(r)}
                          className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition"
                          title="Inspect scanned bill receipt"
                        >
                          <FileText className="w-3.5 h-3.5 text-[#541019]" />
                          <span>Receipt</span>
                        </button>
                      )}
                      <Link
                        to={`/requests/${r.id}`}
                        className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg bg-[#541019] hover:bg-[#68131f] text-white text-xs font-semibold shadow-sm transition"
                        title="Open review workflow"
                      >
                        <Eye className="w-3.5 h-3.5" />
                        <span>Inspect</span>
                      </Link>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Secure Bill Inspection Modal */}
      {selectedBillRecord && (
        <SecureBillModal
          isOpen={!!selectedBillRecord}
          onClose={() => setSelectedBillRecord(null)}
          filename={selectedBillRecord.bill_image_filename}
          referenceCode={selectedBillRecord.reference_code}
          ocrData={selectedBillRecord.ocr_extracted_data}
          ocrConfidence={selectedBillRecord.ocr_confidence_score}
          ocrStatus={selectedBillRecord.ocr_status}
        />
      )}
    </div>
  );
};

export default DriverBills;
