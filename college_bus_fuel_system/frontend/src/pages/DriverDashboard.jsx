import React, { useState, useEffect } from 'react';
import { Link } from 'react-router-dom';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import StatusBadge from '../components/StatusBadge';
import StatCard from '../components/StatCard';
import SecureBillModal from '../components/SecureBillModal';
import { 
  Bus, 
  Fuel, 
  IndianRupee, 
  PlusCircle, 
  Clock, 
  CheckCircle2, 
  AlertTriangle, 
  RefreshCw, 
  Camera, 
  FileText, 
  X,
  Sparkles,
  ArrowRight,
  ClipboardList,
  Eye,
  MapPin
} from 'lucide-react';

const DriverDashboard = () => {
  const { user } = useAuth();
  const [assignedBus, setAssignedBus] = useState(null);
  const [allBuses, setAllBuses] = useState([]);
  const [records, setRecords] = useState([]);
  const [loading, setLoading] = useState(true);
  
  // Submit Modal
  const [isSubmitModalOpen, setIsSubmitModalOpen] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState('');
  const [submitSuccess, setSubmitSuccess] = useState('');
  
  // OCR / Receipt scan state
  const [uploadingReceipt, setUploadingReceipt] = useState(false);
  const [receiptFilename, setReceiptFilename] = useState('');
  const [receiptHash, setReceiptHash] = useState('');
  const [ocrMessage, setOcrMessage] = useState('');
  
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

  const fetchDriverData = async () => {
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
      console.error('Failed to load driver dashboard data:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchDriverData();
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

    const formData = new FormData();
    formData.append('bill_image', file);

    try {
      const res = await api.post('/fuel/scan-receipt', formData, {
        headers: { 'Content-Type': 'multipart/form-data' }
      });

      setReceiptFilename(res.data.bill_image_filename);
      setReceiptHash(res.data.bill_image_hash || '');
      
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
      
      fetchDriverData();
      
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

  // Computations
  const totalLitres = records.reduce((sum, r) => sum + (parseFloat(r.fuel_litres) || 0), 0);
  const totalCost = records.reduce((sum, r) => sum + (parseFloat(r.total_cost) || 0), 0);
  const approvedRecords = records.filter(r => r.status === 'APPROVED');
  const pendingRecords = records.filter(r => r.status === 'PENDING');
  const rejectedRecords = records.filter(r => r.status === 'REJECTED');
  const correctionRecords = records.filter(r => r.status === 'CORRECTION_REQUIRED');

  const approvedCount = approvedRecords.length;
  const pendingCount = pendingRecords.length;
  const rejectedCount = rejectedRecords.length;
  const correctionCount = correctionRecords.length;

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="w-8 h-8 border-4 border-[#541019] border-t-transparent rounded-full animate-spin"></div>
      </div>
    );
  }

  return (
    <div className="space-y-4 sm:space-y-6 max-w-7xl mx-auto">
      {/* Top Banner / Welcome */}
      <div className="pb-1">
        <div>
          <div className="flex items-center gap-2 mb-1">
            <span className="text-[11px] bg-[#541019] text-[#f6d782] px-2.5 py-0.5 rounded-full font-bold uppercase tracking-wider">
              Driver Portal
            </span>
            <span className="text-[11px] text-slate-400 font-mono">
              Driver: {user?.full_name || user?.username}
            </span>
          </div>
          <h2 className="text-lg sm:text-xl md:text-2xl font-bold text-slate-900 font-serif">
            Driver Fuel Operations Dashboard
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            {assignedBus ? (
              <span>Assigned Bus: <strong className="text-slate-800">{assignedBus.bus_number}</strong> ({assignedBus.registration_number} &bull; {assignedBus.model_name})</span>
            ) : (
              <span>Logged in as <strong>{user?.full_name || user?.username}</strong> &bull; Select vehicle when logging fuel refills</span>
            )}
          </p>
        </div>
      </div>

      {/* KPI Cards: Matching Admin Dashboard Color System */}
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 sm:gap-4">
        <StatCard
          title="Diesel Spend"
          value={`₹${totalCost.toLocaleString('en-IN', { maximumFractionDigits: 2 })}`}
          subtitle="My total submitted fuel spend"
          icon={IndianRupee}
          color="blue"
        />
        <StatCard
          title="Diesel Consumed"
          value={`${totalLitres.toFixed(1)} L`}
          subtitle="Total volume filled"
          icon={Fuel}
          color="emerald"
        />
        <StatCard
          title="Total Claims"
          value={`${records.length} Bills`}
          subtitle="All submitted fuel entries"
          icon={FileText}
          color="indigo"
        />
        <StatCard
          title="Approved Claims"
          value={`${approvedCount} Bills`}
          subtitle={`${pendingCount} pending review`}
          icon={CheckCircle2}
          color="amber"
        />
      </div>

      {/* Assigned Vehicle Details & Guidelines */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        {/* Assigned Bus Info Card */}
        <div className="bg-white rounded-xl border border-slate-200 p-5 shadow-sm space-y-4">
          <div className="flex items-center justify-between border-b border-slate-100 pb-3">
            <div className="flex items-center gap-2.5">
              <div className="w-8 h-8 rounded-lg bg-[#541019]/10 text-[#541019] flex items-center justify-center">
                <Bus className="w-4 h-4 text-[#541019]" />
              </div>
              <div>
                <h3 className="font-bold text-slate-900 text-sm">Assigned Bus Information</h3>
                <p className="text-[11px] text-slate-400">Current active bus assignment</p>
              </div>
            </div>
            {assignedBus && (
              <span className="text-[10px] font-bold text-emerald-800 bg-emerald-50 border border-emerald-200 px-2 py-0.5 rounded-full">
                {assignedBus.status || 'Active'}
              </span>
            )}
          </div>

          {assignedBus ? (
            <div className="grid grid-cols-2 gap-3 text-xs">
              <div className="p-3 bg-slate-50 rounded-lg border border-slate-100">
                <span className="text-[10px] text-slate-400 font-bold uppercase block">Bus Number</span>
                <span className="font-mono font-bold text-slate-900 text-sm">{assignedBus.bus_number}</span>
              </div>
              <div className="p-3 bg-slate-50 rounded-lg border border-slate-100">
                <span className="text-[10px] text-slate-400 font-bold uppercase block">Registration</span>
                <span className="font-mono font-bold text-slate-900 text-sm">{assignedBus.registration_number}</span>
              </div>
              <div className="p-3 bg-slate-50 rounded-lg border border-slate-100">
                <span className="text-[10px] text-slate-400 font-bold uppercase block">Model</span>
                <span className="font-semibold text-slate-800">{assignedBus.model_name || 'Standard Bus'}</span>
              </div>
              <div className="p-3 bg-slate-50 rounded-lg border border-slate-100">
                <span className="text-[10px] text-slate-400 font-bold uppercase block">Fuel Type</span>
                <span className="font-semibold text-slate-800">{assignedBus.fuel_type || 'Diesel'}</span>
              </div>
              <div className="p-3 bg-slate-50 rounded-lg border border-slate-100">
                <span className="text-[10px] text-slate-400 font-bold uppercase block">Current Odometer</span>
                <span className="font-mono font-bold text-slate-900">
                  {assignedBus.current_odometer ? `${Number(assignedBus.current_odometer).toLocaleString('en-IN')} km` : '120,415 km'}
                </span>
              </div>
              <div className="p-3 bg-slate-50 rounded-lg border border-slate-100">
                <span className="text-[10px] text-slate-400 font-bold uppercase block">Tank Capacity</span>
                <span className="font-mono font-bold text-slate-900">{assignedBus.capacity_litres || 120} Litres</span>
              </div>
            </div>
          ) : (
            <p className="text-xs text-slate-400 italic py-4">No dedicated bus assigned. Select vehicle during fuel claim entry.</p>
          )}
        </div>

        {/* Navigation & Fuel Policy Guidelines */}
        <div className="bg-white rounded-xl border border-slate-200 p-5 shadow-sm space-y-4">
          <div className="flex items-center gap-2.5 border-b border-slate-100 pb-3">
            <div className="w-8 h-8 rounded-lg bg-[#d8b15a]/20 text-[#541019] flex items-center justify-center">
              <Fuel className="w-4 h-4 text-[#541019]" />
            </div>
            <div>
              <h3 className="font-bold text-slate-900 text-sm">Fuel Policy & Authorized Stations</h3>
              <p className="text-[11px] text-slate-400">GM University Fleet Guidelines</p>
            </div>
          </div>

          <div className="space-y-3 text-xs">
            <div className="p-3 bg-amber-50/70 border border-amber-200/60 rounded-lg text-amber-900 space-y-1">
              <p className="font-bold text-[11px] flex items-center gap-1.5">
                <span>📍</span> Authorized Bunks
              </p>
              <p className="text-[11px] leading-relaxed">
                Refills are authorized at <strong>IOC Dealers, DSS Fuel Souk</strong> and campus-registered vendors. Ensure computer-generated receipts are collected.
              </p>
            </div>

            <div className="p-3 bg-slate-50 border border-slate-200/80 rounded-lg text-slate-700 space-y-1">
              <p className="font-bold text-[11px] text-slate-900">🧭 Navigation Notice</p>
              <p className="text-[11px] text-slate-600 leading-relaxed">
                Please use the navigation bar to access <strong>Bill Review</strong> (approval status & remarks) and <strong>My Submitted Fuel Bills</strong> (full fuel history & new claims).
              </p>
            </div>
          </div>
        </div>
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

export default DriverDashboard;