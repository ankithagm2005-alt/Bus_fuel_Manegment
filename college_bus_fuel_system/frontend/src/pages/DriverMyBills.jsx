import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import StatusBadge from '../components/StatusBadge';
import SecureBillModal from '../components/SecureBillModal';
import { 
  Fuel, 
  PlusCircle, 
  RefreshCw, 
  Search, 
  Filter, 
  Camera, 
  AlertTriangle, 
  CheckCircle2, 
  Sparkles, 
  X, 
  FileText,
  MapPin,
  Calendar,
  Gauge
} from 'lucide-react';

const DriverMyBills = () => {
  const { user } = useAuth();
  const [assignedBus, setAssignedBus] = useState(null);
  const [allBuses, setAllBuses] = useState([]);
  const [records, setRecords] = useState([]);
  const [loading, setLoading] = useState(true);

  // Search & Filter
  const [searchTerm, setSearchTerm] = useState('');
  const [statusFilter, setStatusFilter] = useState('ALL');

  // Submit Modal
  const [isSubmitModalOpen, setIsSubmitModalOpen] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState('');
  const [submitSuccess, setSubmitSuccess] = useState('');

  // OCR state
  const [uploadingReceipt, setUploadingReceipt] = useState(false);
  const [receiptFilename, setReceiptFilename] = useState('');
  const [receiptHash, setReceiptHash] = useState('');
  const [ocrMessage, setOcrMessage] = useState('');
  const [duplicateWarning, setDuplicateWarning] = useState('');

  // Form fields
  const [formBusId, setFormBusId] = useState('');
  const [formLitres, setFormLitres] = useState('');
  const [formRate, setFormRate] = useState('');
  const [formCost, setFormCost] = useState('');
  const [formOdometer, setFormOdometer] = useState('');
  const [formStation, setFormStation] = useState('');
  const [formFuelType, setFormFuelType] = useState('DIESEL');

  // View receipt modal
  const [selectedBillRecord, setSelectedBillRecord] = useState(null);

  const fetchData = async () => {
    setLoading(true);
    try {
      const [busRes, busesRes, recordsRes] = await Promise.all([
        api.get('/buses/my-assigned').catch(() => ({ data: { bus: null } })),
        api.get('/buses').catch(() => ({ data: { buses: [] } })),
        api.get('/fuel/records').catch(() => ({ data: { records: [] } }))
      ]);

      const myBus = busRes.data?.bus || null;
      setAssignedBus(myBus);
      setAllBuses(busesRes.data?.buses || []);
      setRecords(recordsRes.data?.records || []);

      if (myBus && !formBusId) {
        setFormBusId(String(myBus.id));
        if (myBus.fuel_type) setFormFuelType(myBus.fuel_type);
        if (myBus.current_odometer) setFormOdometer(String(myBus.current_odometer));
      }
    } catch (err) {
      console.error('Failed to load my fuel bills data:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchData();
  }, []);

  const handleLitresChange = (val) => {
    setFormLitres(val);
    const l = parseFloat(val);
    const r = parseFloat(formRate);
    if (!isNaN(l) && !isNaN(r)) {
      setFormCost((l * r).toFixed(2));
    }
  };

  const handleRateChange = (val) => {
    setFormRate(val);
    const l = parseFloat(formLitres);
    const r = parseFloat(val);
    if (!isNaN(l) && !isNaN(r)) {
      setFormCost((l * r).toFixed(2));
    }
  };

  const handleReceiptFileChange = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;

    setUploadingReceipt(true);
    setOcrMessage('');
    setSubmitError('');
    setDuplicateWarning('');

    const formData = new FormData();
    formData.append('bill_image', file);

    try {
      const res = await api.post('/fuel/scan-receipt', formData, {
        headers: { 'Content-Type': 'multipart/form-data' }
      });

      setReceiptFilename(res.data.bill_image_filename);
      setReceiptHash(res.data.bill_image_hash || '');

      if (res.data.is_duplicate) {
        setDuplicateWarning(res.data.duplicate_info?.warning || '⚠️ Duplicate Bill Detected: This receipt image was already submitted in an earlier claim.');
      }

      const extracted = res.data.ocr_extracted_data || {};
      if (extracted.fuel_litres && !formLitres) {
        handleLitresChange(String(extracted.fuel_litres));
      }
      if (extracted.rate_per_litre && !formRate) {
        handleRateChange(String(extracted.rate_per_litre));
      }
      if (extracted.total_cost && !formCost) {
        setFormCost(String(extracted.total_cost));
      }
      if (extracted.fuel_station_name && !formStation) {
        setFormStation(extracted.fuel_station_name);
      }

      setOcrMessage(res.data.ocr_message || 'Receipt uploaded and scanned successfully!');
    } catch (err) {
      console.error('Receipt scan failed:', err);
      setSubmitError(err.response?.data?.error || 'Failed to scan receipt image. Please enter details manually.');
    } finally {
      setUploadingReceipt(false);
    }
  };

  const handleFormSubmit = async (e) => {
    e.preventDefault();
    setSubmitError('');
    setSubmitSuccess('');

    if (!formBusId) {
      setSubmitError('Please select a bus.');
      return;
    }
    if (!receiptFilename) {
      setSubmitError('Please upload a fuel bill receipt photo.');
      return;
    }

    setSubmitting(true);
    try {
      const payload = {
        bus_id: parseInt(formBusId, 10),
        fuel_litres: parseFloat(formLitres),
        rate_per_litre: parseFloat(formRate),
        total_cost: parseFloat(formCost),
        odometer_reading: parseFloat(formOdometer),
        fuel_station_name: formStation.trim(),
        fuel_type: formFuelType,
        bill_image_filename: receiptFilename,
        bill_image_hash: receiptHash,
        bill_date: new Date().toISOString()
      };

      await api.post('/fuel/submit', payload);

      setSubmitSuccess('Fuel bill submitted successfully! It is now in queue for Admin approval.');
      setFormLitres('');
      setFormRate('');
      setFormCost('');
      setReceiptFilename('');
      setReceiptHash('');
      setOcrMessage('');
      setDuplicateWarning('');

      fetchData();

      setTimeout(() => {
        setIsSubmitModalOpen(false);
        setSubmitSuccess('');
      }, 1500);
    } catch (err) {
      const details = err.response?.data?.details;
      const mainErr = err.response?.data?.error;
      const errorMsg = details && Array.isArray(details) && details.length > 0
        ? `${mainErr ? mainErr + ': ' : ''}${details.join(' | ')}`
        : (mainErr || 'Submission failed. Please verify inputs.');
      setSubmitError(errorMsg);
    } finally {
      setSubmitting(false);
    }
  };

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
              Navigation &bull; Fuel Logs
            </span>
            <span className="text-[11px] text-slate-400 font-mono">
              Driver: {user?.full_name || user?.username}
            </span>
          </div>
          <h2 className="text-xl sm:text-2xl font-bold text-slate-900 font-serif">
            My Submitted Fuel Bills
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Log fuel entries with automated AI receipt scanning and track submission status
          </p>
        </div>

        <div className="flex items-center gap-2 self-start sm:self-auto w-full sm:w-auto">
          <button
            onClick={() => setIsSubmitModalOpen(true)}
            className="w-full sm:w-auto justify-center flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#541019] hover:bg-[#68131f] text-white text-xs sm:text-sm font-bold shadow-md transition active:scale-[0.98]"
          >
            <PlusCircle className="w-4 h-4 text-[#d8b15a]" />
            <span>Submit Fuel Bill</span>
          </button>
        </div>
      </div>

      {/* Filter and Search Bar */}
      <div className="bg-white rounded-xl border border-slate-200 p-4 shadow-sm flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        {/* Status Dropdown Filter */}
        <div className="flex items-center gap-2">
          <Filter className="w-4 h-4 text-slate-400" />
          <span className="text-xs font-semibold text-slate-600">Status:</span>
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="text-xs border border-slate-300 rounded-lg px-2.5 py-1.5 bg-slate-50 focus:bg-white focus:outline-none focus:ring-2 focus:ring-[#541019]"
          >
            <option value="ALL">All Statuses ({records.length})</option>
            <option value="APPROVED">Approved ({records.filter(r => r.status === 'APPROVED').length})</option>
            <option value="PENDING">Pending Review ({records.filter(r => r.status === 'PENDING').length})</option>
            <option value="CORRECTION_REQUIRED">Correction Needed ({records.filter(r => r.status === 'CORRECTION_REQUIRED').length})</option>
            <option value="REJECTED">Rejected ({records.filter(r => r.status === 'REJECTED').length})</option>
          </select>
        </div>

        {/* Search */}
        <div className="relative min-w-[220px] sm:w-72">
          <Search className="w-4 h-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2" />
          <input
            type="text"
            placeholder="Search ref code, bus, station..."
            value={searchTerm}
            onChange={(e) => setSearchTerm(e.target.value)}
            className="w-full pl-9 pr-3 py-1.5 border border-slate-300 rounded-lg text-xs bg-slate-50 focus:bg-white focus:outline-none focus:ring-2 focus:ring-[#541019]"
          />
        </div>
      </div>

      {/* Fuel Submissions History Table / Cards */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="p-4 border-b border-slate-100 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Fuel className="w-4 h-4 text-[#541019]" />
            <h3 className="font-bold text-xs sm:text-sm text-slate-800">
              Submitted Fuel Bills ({filteredRecords.length})
            </h3>
          </div>
          <span className="text-[11px] text-slate-400 font-mono">
            Total {records.length} Submissions
          </span>
        </div>

        {filteredRecords.length === 0 ? (
          <div className="text-center py-12 px-4">
            <Fuel className="w-10 h-10 text-slate-300 mx-auto mb-2" />
            <p className="text-sm font-bold text-slate-700">No fuel bills found.</p>
            <p className="text-xs text-slate-400 mt-1">
              Click the "Submit Fuel Bill" button above to upload a new receipt.
            </p>
          </div>
        ) : (
          <>
            {/* Mobile Cards View (< 768px) */}
            <div className="block md:hidden divide-y divide-slate-100">
              {filteredRecords.map((r) => (
                <div key={r.id} className="p-3.5 space-y-2.5">
                  <div className="flex items-center justify-between">
                    <div>
                      <span className="font-mono font-bold text-xs text-slate-900">{r.reference_code}</span>
                      <span className="text-[10px] text-slate-400 block">{r.formatted_date || r.bill_date?.split('T')[0]}</span>
                    </div>
                    <StatusBadge status={r.status} isDuplicate={r.duplicate_flag} />
                  </div>

                  <div className="grid grid-cols-3 gap-2 bg-slate-50 p-2.5 rounded-lg border border-slate-100 text-center text-xs">
                    <div>
                      <span className="text-[10px] text-slate-400 block font-semibold">Bus</span>
                      <span className="font-bold text-slate-800 font-mono">{r.bus_number}</span>
                    </div>
                    <div>
                      <span className="text-[10px] text-slate-400 block font-semibold">Fuel</span>
                      <span className="font-bold text-slate-900 font-mono">{r.fuel_litres} L</span>
                    </div>
                    <div>
                      <span className="text-[10px] text-slate-400 block font-semibold">Total Cost</span>
                      <span className="font-bold text-[#541019] font-mono">₹{Number(r.total_cost).toLocaleString('en-IN')}</span>
                    </div>
                  </div>

                  <div className="flex items-center justify-between text-[11px] text-slate-500 pt-1">
                    <span className="truncate max-w-[180px]">📍 {r.fuel_station_name}</span>
                    <button
                      onClick={() => setSelectedBillRecord(r)}
                      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#541019] text-[#f6d782] text-xs font-bold hover:bg-[#68131f] transition shadow-sm active:scale-95"
                    >
                      <FileText className="w-3.5 h-3.5 text-[#d8b15a]" />
                      <span>View Receipt</span>
                    </button>
                  </div>
                </div>
              ))}
            </div>

            {/* Desktop Table (>= 768px) */}
            <div className="hidden md:block overflow-x-auto">
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 uppercase text-[11px] font-bold">
                    <th className="py-3 px-4">Date</th>
                    <th className="py-3 px-4">Reference</th>
                    <th className="py-3 px-4">Bus</th>
                    <th className="py-3 px-4">Litres</th>
                    <th className="py-3 px-4">Rate (₹/L)</th>
                    <th className="py-3 px-4">Total Cost</th>
                    <th className="py-3 px-4">Station</th>
                    <th className="py-3 px-4">Odometer</th>
                    <th className="py-3 px-4 text-center">Status</th>
                    <th className="py-3 px-4 text-right">Receipt</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {filteredRecords.map((r) => (
                    <tr key={r.id} className="hover:bg-slate-50/70 transition">
                      <td className="py-3 px-4 font-mono text-slate-600 whitespace-nowrap">{r.formatted_date || r.bill_date?.split('T')[0]}</td>
                      <td className="py-3 px-4 font-mono font-bold text-slate-900">{r.reference_code}</td>
                      <td className="py-3 px-4 font-bold text-slate-900">{r.bus_number}</td>
                      <td className="py-3 px-4 font-bold font-mono text-slate-900">{r.fuel_litres} L</td>
                      <td className="py-3 px-4 font-mono text-slate-600">₹{Number(r.rate_per_litre).toFixed(2)}</td>
                      <td className="py-3 px-4 font-bold font-mono text-[#541019]">₹{Number(r.total_cost).toLocaleString('en-IN', { minimumFractionDigits: 2 })}</td>
                      <td className="py-3 px-4 text-slate-600 max-w-xs truncate">{r.fuel_station_name}</td>
                      <td className="py-3 px-4 font-mono text-slate-600">{r.odometer_reading?.toLocaleString()} km</td>
                      <td className="py-3 px-4 text-center"><StatusBadge status={r.status} isDuplicate={r.duplicate_flag} /></td>
                      <td className="py-3 px-4 text-right">
                        <button
                          onClick={() => setSelectedBillRecord(r)}
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#541019] text-[#f6d782] text-xs font-bold hover:bg-[#68131f] transition shadow-sm active:scale-95"
                        >
                          <FileText className="w-3.5 h-3.5 text-[#d8b15a]" />
                          <span>View Receipt</span>
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        )}
      </div>

      {/* Submit Fuel Bill Modal */}
      {isSubmitModalOpen && (
        <div className="fixed inset-0 z-50 overflow-y-auto bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-4">
          <div className="bg-white rounded-2xl max-w-lg w-full shadow-2xl border border-slate-200 overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            {/* Modal Header */}
            <div className="bg-[#541019] text-white p-4 flex items-center justify-between">
              <div className="flex items-center gap-2">
                <Fuel className="w-5 h-5 text-[#d8b15a]" />
                <h3 className="font-bold text-sm sm:text-base font-serif">Submit New Fuel Bill</h3>
              </div>
              <button
                onClick={() => setIsSubmitModalOpen(false)}
                className="p-1 rounded-lg hover:bg-white/10 text-rose-200 transition"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Modal Form */}
            <form onSubmit={handleFormSubmit} className="p-4 sm:p-6 space-y-4 max-h-[80vh] overflow-y-auto text-xs">
              {submitError && (
                <div className="p-3 rounded-lg bg-rose-50 border border-rose-200 text-rose-700 font-semibold flex items-center gap-2">
                  <AlertTriangle className="w-4 h-4 shrink-0" />
                  <span>{submitError}</span>
                </div>
              )}
              {submitSuccess && (
                <div className="p-3 rounded-lg bg-emerald-50 border border-emerald-200 text-emerald-800 font-semibold flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4 shrink-0" />
                  <span>{submitSuccess}</span>
                </div>
              )}

              {/* Receipt Image Upload & OCR */}
              <div className="space-y-1.5">
                <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                  1. Fuel Receipt Photo (Required)
                </label>
                <div className="border-2 border-dashed border-slate-300 rounded-xl p-4 text-center hover:border-[#541019] transition bg-slate-50 relative">
                  <input
                    type="file"
                    accept="image/*"
                    capture="environment"
                    onChange={handleReceiptFileChange}
                    className="absolute inset-0 w-full h-full opacity-0 cursor-pointer"
                  />
                  {uploadingReceipt ? (
                    <div className="flex flex-col items-center justify-center gap-2 text-slate-600 py-2">
                      <RefreshCw className="w-6 h-6 animate-spin text-[#541019]" />
                      <span className="font-semibold text-xs">Scanning receipt with OCR AI...</span>
                    </div>
                  ) : receiptFilename ? (
                    <div className="flex items-center justify-center gap-2 text-emerald-700 py-1">
                      <CheckCircle2 className="w-5 h-5" />
                      <span className="font-bold text-xs truncate max-w-[240px]">{receiptFilename}</span>
                    </div>
                  ) : (
                    <div className="flex flex-col items-center justify-center gap-1.5 text-slate-500 py-1">
                      <div className="flex items-center gap-2 text-[#541019]">
                        <Camera className="w-5 h-5" />
                        <span className="font-bold text-xs">Take Photo or Upload Receipt</span>
                      </div>
                      <span className="text-[10px] text-slate-400">JPG, PNG, WebP supported</span>
                    </div>
                  )}
                </div>
                {ocrMessage && (
                  <p className="text-[11px] text-emerald-700 font-medium flex items-center gap-1 mt-1">
                    <Sparkles className="w-3.5 h-3.5" />
                    <span>{ocrMessage}</span>
                  </p>
                )}
                {duplicateWarning && (
                  <div className="p-3 rounded-xl bg-amber-50 border-2 border-amber-400 text-amber-950 flex items-start gap-2.5 mt-2.5 shadow-xs animate-in fade-in">
                    <AlertTriangle className="w-5 h-5 text-amber-600 shrink-0 mt-0.5" />
                    <div className="space-y-0.5">
                      <span className="font-bold text-xs uppercase tracking-wider block text-amber-800">
                        ⚠️ Duplicate Receipt Detected
                      </span>
                      <p className="text-xs font-semibold leading-relaxed text-amber-900">
                        {duplicateWarning}
                      </p>
                      <p className="text-[10px] text-amber-700 mt-0.5">
                        Please upload a unique receipt. Submitting duplicate fuel bills will be flagged and rejected by the audit system.
                      </p>
                    </div>
                  </div>
                )}
              </div>

              {/* Bus Selection */}
              <div className="space-y-1">
                <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                  2. Select Bus
                </label>
                <select
                  required
                  value={formBusId}
                  onChange={(e) => setFormBusId(e.target.value)}
                  className="w-full px-3 py-2 border border-slate-300 rounded-lg text-xs bg-white focus:ring-2 focus:ring-[#541019] focus:outline-none"
                >
                  <option value="">-- Choose Bus --</option>
                  {allBuses.map((b) => (
                    <option key={b.id} value={b.id}>
                      {b.bus_number} &bull; {b.registration_number} ({b.model_name || 'Bus'})
                    </option>
                  ))}
                </select>
              </div>

              {/* Litres and Rate */}
              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                    Fuel Litres (L)
                  </label>
                  <input
                    type="number"
                    step="0.01"
                    required
                    placeholder="45.0"
                    value={formLitres}
                    onChange={(e) => handleLitresChange(e.target.value)}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg text-xs font-mono bg-white focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
                <div className="space-y-1">
                  <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                    Rate / Litre (₹)
                  </label>
                  <input
                    type="number"
                    step="0.01"
                    required
                    placeholder="89.50"
                    value={formRate}
                    onChange={(e) => handleRateChange(e.target.value)}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg text-xs font-mono bg-white focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
              </div>

              {/* Total Cost & Current Odometer */}
              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1">
                  <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                    Total Cost (₹)
                  </label>
                  <input
                    type="number"
                    step="0.01"
                    required
                    placeholder="4027.50"
                    value={formCost}
                    onChange={(e) => setFormCost(e.target.value)}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg text-xs font-mono font-bold text-[#541019] bg-slate-50 focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
                <div className="space-y-1">
                  <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                    Current Odometer (km)
                  </label>
                  <input
                    type="number"
                    step="1"
                    required
                    placeholder="42500"
                    value={formOdometer}
                    onChange={(e) => setFormOdometer(e.target.value)}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg text-xs font-mono bg-white focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
              </div>

              {/* Petrol Bunk Station Name */}
              <div className="space-y-1">
                <label className="block font-bold text-slate-700 uppercase tracking-wider text-[11px]">
                  Fuel Station / Petrol Bunk Name
                </label>
                <input
                  type="text"
                  required
                  placeholder="e.g. Bharat Petroleum, NH-4 Toll Gate"
                  value={formStation}
                  onChange={(e) => setFormStation(e.target.value)}
                  className="w-full px-3 py-2 border border-slate-300 rounded-lg text-xs bg-white focus:ring-2 focus:ring-[#541019] focus:outline-none"
                />
              </div>

              {/* Submit Buttons */}
              <div className="pt-2 flex gap-3">
                <button
                  type="button"
                  onClick={() => setIsSubmitModalOpen(false)}
                  className="flex-1 py-2.5 px-4 rounded-xl border border-slate-200 text-slate-700 font-bold hover:bg-slate-50 transition"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  className="flex-1 py-2.5 px-4 rounded-xl bg-[#541019] hover:bg-[#68131f] text-white font-bold transition shadow-md disabled:opacity-50"
                >
                  {submitting ? 'Submitting...' : 'Submit Claim'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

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

export default DriverMyBills;