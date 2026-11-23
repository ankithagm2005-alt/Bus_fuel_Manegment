import React, { useState, useEffect } from 'react';
import api from '../api/client';
import StatusBadge from '../components/StatusBadge';
import SecureBillModal from '../components/SecureBillModal';
import { 
  ClipboardList, 
  Fuel, 
  CheckCircle2, 
  Clock, 
  AlertTriangle, 
  XCircle, 
  FileText, 
  RefreshCw,
  Search,
  Filter,
  Eye,
  MapPin,
  Calendar,
  AlertCircle
} from 'lucide-react';

const DriverBillReview = () => {
  const [records, setRecords] = useState([]);
  const [loading, setLoading] = useState(true);
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [searchTerm, setSearchTerm] = useState('');
  const [selectedBillRecord, setSelectedBillRecord] = useState(null);

  const fetchRecords = async () => {
    setLoading(true);
    try {
      const res = await api.get('/fuel/records');
      setRecords(res.data?.records || []);
    } catch (err) {
      console.error('Failed to load bill review records:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchRecords();
  }, []);

  const approvedRecords = records.filter(r => r.status === 'APPROVED');
  const pendingRecords = records.filter(r => r.status === 'PENDING');
  const rejectedRecords = records.filter(r => r.status === 'REJECTED');
  const correctionRecords = records.filter(r => r.status === 'CORRECTION_REQUIRED');

  const filteredRecords = records.filter((r) => {
    const matchesStatus = statusFilter === 'ALL' || r.status === statusFilter;
    const term = searchTerm.toLowerCase();
    const matchesSearch = 
      !searchTerm ||
      r.reference_code?.toLowerCase().includes(term) ||
      r.bus_number?.toLowerCase().includes(term) ||
      r.fuel_station_name?.toLowerCase().includes(term);
    return matchesStatus && matchesSearch;
  });

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="w-8 h-8 border-4 border-[#541019] border-t-transparent rounded-full animate-spin"></div>
      </div>
    );
  }

  return (
    <div className="space-y-5 max-w-7xl mx-auto">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pb-1">
        <div>
          <div className="flex items-center gap-2 mb-1">
            <span className="text-[11px] bg-[#541019] text-[#f6d782] px-2.5 py-0.5 rounded-full font-bold uppercase tracking-wider">
              Navigation &bull; Bill Review
            </span>
          </div>
          <h2 className="text-xl sm:text-2xl font-bold text-slate-900 font-serif">
            Bill Review & Verification Status
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Status breakdown and review progress of all submitted institution fuel records
          </p>
        </div>

        <button
          onClick={fetchRecords}
          className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition self-start sm:self-auto"
        >
          <RefreshCw className="w-3.5 h-3.5 text-slate-500" />
          <span>Refresh Status</span>
        </button>
      </div>

      {/* Bill Review Status Distribution: The 4 Grid Cards */}
      <div className="bg-white rounded-xl border border-slate-200 p-4 sm:p-5 shadow-sm space-y-3 sm:space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 border-b border-slate-100 pb-3">
          <div>
            <h3 className="font-bold text-slate-900 text-xs sm:text-sm">Bill Review Status Distribution</h3>
            <p className="text-[11px] sm:text-xs text-slate-500">Mutual status breakdown of all submitted institution fuel records</p>
          </div>
          <span className="text-[11px] sm:text-xs font-medium text-slate-500 bg-slate-50 px-2.5 py-1 rounded-md border border-slate-100 self-start sm:self-auto">
            Authorized Station: <strong className="text-slate-800">IOC DEALERS, DSS FUEL SOUK</strong>
          </span>
        </div>

        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5 sm:gap-3">
          {/* Approved */}
          <div 
            onClick={() => setStatusFilter(statusFilter === 'APPROVED' ? 'ALL' : 'APPROVED')}
            className={`p-3 rounded-lg border transition cursor-pointer ${
              statusFilter === 'APPROVED' 
                ? 'border-emerald-400 bg-emerald-100/70 shadow-sm ring-2 ring-emerald-400/40' 
                : 'border-emerald-100 bg-emerald-50/50 hover:bg-emerald-50'
            }`}
          >
            <div className="text-[10px] sm:text-[11px] font-bold text-emerald-800 uppercase tracking-wider flex items-center justify-between">
              <span>Approved</span>
              <CheckCircle2 className="w-3.5 h-3.5 text-emerald-600" />
            </div>
            <div className="text-base sm:text-lg font-bold text-emerald-950 mt-1 font-mono">
              {approvedRecords.length} bills
            </div>
            <div className="text-[11px] sm:text-xs text-emerald-700 mt-0.5 truncate">
              ₹{approvedRecords.reduce((sum, r) => sum + (parseFloat(r.total_cost) || 0), 0).toLocaleString('en-IN')}
            </div>
          </div>

          {/* Pending Review */}
          <div 
            onClick={() => setStatusFilter(statusFilter === 'PENDING' ? 'ALL' : 'PENDING')}
            className={`p-3 rounded-lg border transition cursor-pointer ${
              statusFilter === 'PENDING' 
                ? 'border-amber-400 bg-amber-100/70 shadow-sm ring-2 ring-amber-400/40' 
                : 'border-amber-100 bg-amber-50/50 hover:bg-amber-50'
            }`}
          >
            <div className="text-[10px] sm:text-[11px] font-bold text-amber-800 uppercase tracking-wider flex items-center justify-between">
              <span>Pending Review</span>
              <Clock className="w-3.5 h-3.5 text-amber-600" />
            </div>
            <div className="text-base sm:text-lg font-bold text-amber-950 mt-1 font-mono">
              {pendingRecords.length} bills
            </div>
            <div className="text-[11px] sm:text-xs text-amber-700 mt-0.5 truncate">
              ₹{pendingRecords.reduce((sum, r) => sum + (parseFloat(r.total_cost) || 0), 0).toLocaleString('en-IN')}
            </div>
          </div>

          {/* Rejected */}
          <div 
            onClick={() => setStatusFilter(statusFilter === 'REJECTED' ? 'ALL' : 'REJECTED')}
            className={`p-3 rounded-lg border transition cursor-pointer ${
              statusFilter === 'REJECTED' 
                ? 'border-rose-400 bg-rose-100/70 shadow-sm ring-2 ring-rose-400/40' 
                : 'border-rose-100 bg-rose-50/50 hover:bg-rose-50'
            }`}
          >
            <div className="text-[10px] sm:text-[11px] font-bold text-rose-800 uppercase tracking-wider flex items-center justify-between">
              <span>Rejected</span>
              <XCircle className="w-3.5 h-3.5 text-rose-600" />
            </div>
            <div className="text-base sm:text-lg font-bold text-rose-950 mt-1 font-mono">
              {rejectedRecords.length} bills
            </div>
            <div className="text-[11px] sm:text-xs text-rose-700 mt-0.5 truncate">
              ₹{rejectedRecords.reduce((sum, r) => sum + (parseFloat(r.total_cost) || 0), 0).toLocaleString('en-IN')}
            </div>
          </div>

          {/* Correction Needed */}
          <div 
            onClick={() => setStatusFilter(statusFilter === 'CORRECTION_REQUIRED' ? 'ALL' : 'CORRECTION_REQUIRED')}
            className={`p-3 rounded-lg border transition cursor-pointer ${
              statusFilter === 'CORRECTION_REQUIRED' 
                ? 'border-blue-400 bg-blue-100/70 shadow-sm ring-2 ring-blue-400/40' 
                : 'border-blue-100 bg-blue-50/50 hover:bg-blue-50'
            }`}
          >
            <div className="text-[10px] sm:text-[11px] font-bold text-blue-800 uppercase tracking-wider flex items-center justify-between">
              <span>Correction Needed</span>
              <AlertTriangle className="w-3.5 h-3.5 text-blue-600" />
            </div>
            <div className="text-base sm:text-lg font-bold text-blue-950 mt-1 font-mono">
              {correctionRecords.length} bills
            </div>
            <div className="text-[11px] sm:text-xs text-blue-700 mt-0.5 truncate">
              ₹{correctionRecords.reduce((sum, r) => sum + (parseFloat(r.total_cost) || 0), 0).toLocaleString('en-IN')}
            </div>
          </div>
        </div>
      </div>

      {/* Filter Tabs & Search */}
      <div className="bg-white rounded-xl border border-slate-200 p-4 shadow-sm space-y-3">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          {/* Status Pills */}
          <div className="flex flex-wrap items-center gap-1.5 text-xs font-semibold">
            {[
              { id: 'ALL', label: `All Bills (${records.length})` },
              { id: 'PENDING', label: `Pending (${pendingRecords.length})` },
              { id: 'APPROVED', label: `Approved (${approvedRecords.length})` },
              { id: 'CORRECTION_REQUIRED', label: `Correction (${correctionRecords.length})` },
              { id: 'REJECTED', label: `Rejected (${rejectedRecords.length})` },
            ].map(tab => (
              <button
                key={tab.id}
                onClick={() => setStatusFilter(tab.id)}
                className={`px-3 py-1.5 rounded-lg transition ${
                  statusFilter === tab.id
                    ? 'bg-[#541019] text-[#f6d782] shadow-sm font-bold'
                    : 'bg-slate-100 text-slate-600 hover:bg-slate-200'
                }`}
              >
                {tab.label}
              </button>
            ))}
          </div>

          {/* Search Input */}
          <div className="relative min-w-[200px] sm:w-64">
            <Search className="w-4 h-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2" />
            <input
              type="text"
              placeholder="Search reference, station..."
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
              className="w-full pl-9 pr-3 py-1.5 border border-slate-300 rounded-lg text-xs bg-slate-50 focus:bg-white focus:outline-none focus:ring-2 focus:ring-[#541019]"
            />
          </div>
        </div>
      </div>

      {/* Claims Breakdown List */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="p-4 border-b border-slate-100 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <ClipboardList className="w-4 h-4 text-[#541019]" />
            <h3 className="font-bold text-xs sm:text-sm text-slate-800">
              Review Records ({filteredRecords.length})
            </h3>
          </div>
          {statusFilter !== 'ALL' && (
            <button
              onClick={() => setStatusFilter('ALL')}
              className="text-[11px] text-[#541019] hover:underline font-semibold"
            >
              Clear Filter
            </button>
          )}
        </div>

        {filteredRecords.length === 0 ? (
          <div className="text-center py-12 px-4">
            <ClipboardList className="w-10 h-10 text-slate-300 mx-auto mb-2" />
            <p className="text-sm font-bold text-slate-700">No review records found.</p>
            <p className="text-xs text-slate-400 mt-1">
              {statusFilter !== 'ALL' ? `There are no fuel bills in ${statusFilter} state.` : 'No fuel bills submitted yet.'}
            </p>
          </div>
        ) : (
          <div className="divide-y divide-slate-100">
            {filteredRecords.map((r) => (
              <div key={r.id} className="p-4 space-y-3 hover:bg-slate-50/60 transition">
                <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <span className="font-mono font-bold text-sm text-slate-900">{r.reference_code}</span>
                    <span className="text-slate-300">&bull;</span>
                    <span className="text-xs text-slate-500 font-medium">
                      {r.formatted_date || r.bill_date?.split('T')[0]}
                    </span>
                    <span className="text-slate-300">&bull;</span>
                    <span className="text-xs font-semibold text-slate-700 font-mono">Bus: {r.bus_number}</span>
                  </div>
                  <div className="flex items-center gap-3">
                    <StatusBadge status={r.status} isDuplicate={r.duplicate_flag} />
                    <button
                      onClick={() => setSelectedBillRecord(r)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#541019] text-[#f6d782] text-xs font-bold hover:bg-[#68131f] transition shadow-sm active:scale-95"
                    >
                      <Eye className="w-3.5 h-3.5 text-[#d8b15a]" />
                      <span>View Receipt</span>
                    </button>
                  </div>
                </div>

                {r.duplicate_flag && (
                  <div className="p-2.5 rounded-lg bg-rose-50 border border-rose-200 text-rose-800 text-xs flex items-center gap-2">
                    <AlertTriangle className="w-4 h-4 text-rose-600 shrink-0" />
                    <span className="font-semibold">⚠️ Duplicate Flag: {r.duplicate_warning_details || 'Potential duplicate submission detected.'}</span>
                  </div>
                )}

                {/* Metrics Pill Grid */}
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 bg-slate-50 p-2.5 rounded-lg border border-slate-100 text-xs">
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Fuel Litres</span>
                    <span className="font-bold text-slate-900 font-mono">{r.fuel_litres} L</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Rate / Litre</span>
                    <span className="font-mono text-slate-700">₹{Number(r.rate_per_litre).toFixed(2)}</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Total Amount</span>
                    <span className="font-bold text-[#541019] font-mono">₹{Number(r.total_cost).toLocaleString('en-IN', { minimumFractionDigits: 2 })}</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Odometer</span>
                    <span className="font-mono text-slate-700">{r.odometer_reading?.toLocaleString()} km</span>
                  </div>
                </div>

                {/* Station Location */}
                <div className="flex items-center justify-between text-xs text-slate-500 pt-0.5">
                  <span className="flex items-center gap-1 truncate max-w-md">
                    <MapPin className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                    <span>Station: {r.fuel_station_name}</span>
                  </span>
                  <span className="text-[11px] text-slate-400 font-mono">
                    Fuel Type: {r.fuel_type || 'DIESEL'}
                  </span>
                </div>

                {/* Correction or Rejection Remarks from Admin */}
                {r.status === 'CORRECTION_REQUIRED' && r.correction_notes && (
                  <div className="p-3 rounded-lg bg-blue-50 border border-blue-200 text-blue-900 text-xs flex items-start gap-2">
                    <AlertCircle className="w-4 h-4 text-blue-600 shrink-0 mt-0.5" />
                    <div>
                      <span className="font-bold block">Correction Requested by Admin:</span>
                      <span>{r.correction_notes}</span>
                    </div>
                  </div>
                )}

                {r.status === 'REJECTED' && r.admin_remarks && (
                  <div className="p-3 rounded-lg bg-rose-50 border border-rose-200 text-rose-900 text-xs flex items-start gap-2">
                    <AlertTriangle className="w-4 h-4 text-rose-600 shrink-0 mt-0.5" />
                    <div>
                      <span className="font-bold block">Rejection Remarks:</span>
                      <span>{r.admin_remarks}</span>
                    </div>
                  </div>
                )}
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Bill Receipt Preview Modal */}
      {selectedBillRecord && (
        <SecureBillModal
          isOpen={Boolean(selectedBillRecord)}
          record={selectedBillRecord}
          filename={selectedBillRecord?.bill_image_filename}
          referenceCode={selectedBillRecord?.reference_code}
          ocrData={selectedBillRecord?.ocr_extracted_data}
          ocrConfidence={selectedBillRecord?.ocr_confidence_score}
          ocrStatus={selectedBillRecord?.ocr_status}
          onClose={() => setSelectedBillRecord(null)}
        />
      )}
    </div>
  );
};

export default DriverBillReview;