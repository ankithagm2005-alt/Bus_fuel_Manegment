import React, { useState, useEffect } from 'react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import { formatDateIST, formatDateTimeIST } from '../utils/dateUtils';
import { 
  Fuel, 
  Camera, 
  CheckCircle2, 
  AlertTriangle, 
  RefreshCw, 
  ArrowLeft,
  Calendar,
  Bus as BusIcon,
  Ticket,
  Clock,
  XCircle,
  PlusCircle,
  ArrowRight
} from 'lucide-react';

const SubmitFuelBill = () => {
  const { user } = useAuth();
  const navigate = useNavigate();
  const [searchParams] = useSearchParams();
  const paramTicketId = searchParams.get('ticket_id');

  const [assignedBus, setAssignedBus] = useState(null);
  const [allBuses, setAllBuses] = useState([]);
  const [loading, setLoading] = useState(true);

  // Ticket Status & Authorization Gating
  const [ticketStatus, setTicketStatus] = useState(null);
  const [selectedTicketId, setSelectedTicketId] = useState('');

  // Form states
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState('');
  const [submitSuccess, setSubmitSuccess] = useState('');

  // Upload state
  const [uploadingReceipt, setUploadingReceipt] = useState(false);
  const [receiptFilename, setReceiptFilename] = useState('');

  // Form fields
  const [formBusId, setFormBusId] = useState('');
  const [formLitres, setFormLitres] = useState('');
  const [formRate, setFormRate] = useState('');
  const [formCost, setFormCost] = useState('');
  const [formOdometer, setFormOdometer] = useState('');
  const [formStation, setFormStation] = useState('');
  const [formFuelType, setFormFuelType] = useState('DIESEL');

  const fetchPageData = async () => {
    setLoading(true);
    try {
      const [busRes, busesRes, ticketRes] = await Promise.all([
        api.get('/buses/my-assigned').catch(() => ({ data: { bus: null } })),
        api.get('/buses').catch(() => ({ data: { buses: [] } })),
        api.get('/tickets/driver-status').catch(() => ({ data: null }))
      ]);

      const myBus = busRes.data?.bus || null;
      setAssignedBus(myBus);
      setAllBuses(busesRes.data?.buses || []);
      
      const tStatus = ticketRes.data;
      setTicketStatus(tStatus);

      // Select ticket
      if (tStatus?.approved_tickets?.length > 0) {
        let chosen = tStatus.approved_tickets[0];
        if (paramTicketId) {
          const match = tStatus.approved_tickets.find(t => String(t.id) === String(paramTicketId));
          if (match) chosen = match;
        }
        setSelectedTicketId(String(chosen.id));
        setFormBusId(String(chosen.bus_id));
        setFormFuelType(chosen.fuel_type || 'DIESEL');
        if (chosen.odometer_reading) {
          setFormOdometer(String(chosen.odometer_reading));
        }
        if (chosen.requested_litres) {
          setFormLitres(String(chosen.requested_litres));
        }
      } else if (myBus) {
        setFormBusId(String(myBus.id));
        if (myBus.fuel_type) setFormFuelType(myBus.fuel_type);
        if (myBus.current_odometer) setFormOdometer(String(myBus.current_odometer));
      }
    } catch (err) {
      console.error('Failed to load submit bill data:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchPageData();
  }, [paramTicketId]);

  const handleTicketSelect = (ticketIdStr) => {
    setSelectedTicketId(ticketIdStr);
    const chosen = ticketStatus?.approved_tickets?.find(t => String(t.id) === ticketIdStr);
    if (chosen) {
      setFormBusId(String(chosen.bus_id));
      setFormFuelType(chosen.fuel_type || 'DIESEL');
      if (chosen.odometer_reading) {
        setFormOdometer(String(chosen.odometer_reading));
      }
      if (chosen.requested_litres) {
        setFormLitres(String(chosen.requested_litres));
      }
    }
  };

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
    setSubmitError('');

    const formData = new FormData();
    formData.append('bill_image', file);

    try {
      const res = await api.post('/fuel/scan-receipt', formData, {
        headers: { 'Content-Type': 'multipart/form-data' }
      });

      setReceiptFilename(res.data.bill_image_filename);
    } catch (err) {
      console.error('Receipt upload failed:', err);
      setSubmitError(err.response?.data?.error || 'Failed to upload receipt image. Please select a valid photo.');
    } finally {
      setUploadingReceipt(false);
    }
  };

  const handleFormSubmit = async (e) => {
    e.preventDefault();
    setSubmitError('');
    setSubmitSuccess('');

    if (!selectedTicketId) {
      setSubmitError('An approved fuel ticket is required. You must raise a fuel ticket and get Admin approval before submitting a fuel bill.');
      return;
    }

    if (!formBusId) {
      setSubmitError('Please select a bus.');
      return;
    }
    if (!receiptFilename) {
      setSubmitError('Please take or upload a clear photo of the fuel receipt.');
      return;
    }
    if (!formLitres || parseFloat(formLitres) <= 0) {
      setSubmitError('Please enter valid fuel litres.');
      return;
    }
    if (!formRate || parseFloat(formRate) <= 0) {
      setSubmitError('Please enter a valid rate per litre.');
      return;
    }
    if (!formOdometer || parseFloat(formOdometer) <= 0) {
      setSubmitError('Please enter the current odometer reading.');
      return;
    }

    setSubmitting(true);
    try {
      const payload = {
        ticket_id: parseInt(selectedTicketId),
        bus_id: parseInt(formBusId),
        fuel_litres: parseFloat(formLitres),
        rate_per_litre: parseFloat(formRate),
        total_cost: parseFloat(formCost) || (parseFloat(formLitres) * parseFloat(formRate)),
        odometer_reading: parseFloat(formOdometer),
        fuel_station_name: formStation.trim() || 'IOC DEALERS, DSS FUEL SOUK',
        fuel_type: formFuelType || 'DIESEL',
        bill_image_filename: receiptFilename,
        bill_date: new Date().toISOString()
      };

      const res = await api.post('/fuel/submit', payload);
      setSubmitSuccess(res.data?.message || 'Fuel bill successfully submitted and queued for review.');

      setTimeout(() => {
        navigate('/my-bills');
      }, 1500);
    } catch (err) {
      console.error('Submit fuel entry error:', err);
      setSubmitError(err.response?.data?.error || 'Failed to submit fuel entry. Please verify details and try again.');
    } finally {
      setSubmitting(false);
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center h-64">
        <div className="w-8 h-8 border-4 border-[#541019] border-t-transparent rounded-full animate-spin"></div>
      </div>
    );
  }

  const hasApprovedTicket = ticketStatus?.approved_tickets && ticketStatus.approved_tickets.length > 0;
  const currentTicket = ticketStatus?.approved_tickets?.find(t => String(t.id) === selectedTicketId) || ticketStatus?.approved_tickets?.[0];

  return (
    <div className="max-w-3xl mx-auto space-y-6 pb-12">
      {/* Top Header */}
      <div className="flex items-center justify-between pb-2 border-b border-slate-200">
        <div className="flex items-center gap-3">
          <button
            onClick={() => navigate(-1)}
            className="p-2 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-600 transition"
          >
            <ArrowLeft className="w-4 h-4" />
          </button>
          <div>
            <h1 className="text-xl sm:text-2xl font-bold text-slate-900 font-serif">
              Submit Fuel Bill
            </h1>
            <p className="text-xs text-slate-500 mt-0.5">
              Record refuelling voucher, attach printed pump slip photo, and log odometer
            </p>
          </div>
        </div>
      </div>

      {/* Notifications */}
      {submitError && (
        <div className="p-3.5 rounded-xl bg-rose-50 border border-rose-200 text-rose-800 text-xs flex items-start gap-2 shadow-xs">
          <AlertTriangle className="w-4 h-4 text-rose-600 shrink-0 mt-0.5" />
          <div className="font-semibold">{submitError}</div>
        </div>
      )}

      {submitSuccess && (
        <div className="p-3.5 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs flex items-start gap-2 shadow-xs">
          <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0 mt-0.5" />
          <div className="font-semibold">{submitSuccess}</div>
        </div>
      )}

      {/* Mandatory Ticket Verification Gates */}
      {!hasApprovedTicket ? (
        <div className="bg-white rounded-2xl border border-slate-200 shadow-sm p-6 sm:p-8 text-center space-y-5">
          {ticketStatus?.has_pending ? (
            /* Scenario B: Pending ticket */
            <div className="space-y-4 max-w-md mx-auto">
              <div className="w-14 h-14 rounded-2xl bg-amber-50 text-amber-600 border border-amber-200 flex items-center justify-center mx-auto">
                <Clock className="w-7 h-7 animate-pulse" />
              </div>
              <div className="space-y-1.5">
                <h2 className="text-base font-bold text-slate-900">Your fuel ticket is waiting for Admin approval.</h2>
                <p className="text-xs text-slate-500 leading-relaxed">
                  Your submitted fuel ticket is currently under review by the Administrator. Fuel bills cannot be submitted until your ticket is authorized.
                </p>
              </div>
              <button
                onClick={() => navigate('/raise-ticket')}
                className="inline-flex items-center gap-2 px-5 py-2.5 rounded-xl bg-[#541019] text-[#f6d782] text-xs font-semibold hover:bg-[#430c14] transition shadow-xs"
              >
                <Ticket className="w-4 h-4 text-[#d8b15a]" />
                View Fuel Ticket Status
              </button>
            </div>
          ) : ticketStatus?.has_rejected ? (
            /* Scenario C: Rejected ticket */
            <div className="space-y-4 max-w-md mx-auto">
              <div className="w-14 h-14 rounded-2xl bg-rose-50 text-rose-600 border border-rose-200 flex items-center justify-center mx-auto">
                <XCircle className="w-7 h-7" />
              </div>
              <div className="space-y-1.5">
                <h2 className="text-base font-bold text-slate-900">Fuel Ticket Rejected</h2>
                <div className="p-3 bg-rose-50 rounded-xl border border-rose-200 text-xs text-rose-800 text-left">
                  <span className="font-bold block mb-0.5">Administrator Decision:</span>
                  <span>{ticketStatus.latest_rejected_reason || 'Rejection reason was not specified.'}</span>
                </div>
                <p className="text-xs text-slate-500 leading-relaxed">
                  Bill submission is blocked for rejected tickets. Please raise a new ticket with updated justifications.
                </p>
              </div>
              <button
                onClick={() => navigate('/raise-ticket')}
                className="inline-flex items-center gap-2 px-5 py-2.5 rounded-xl bg-[#541019] text-[#f6d782] text-xs font-semibold hover:bg-[#430c14] transition shadow-xs"
              >
                <PlusCircle className="w-4 h-4 text-[#d8b15a]" />
                Raise New Fuel Ticket
              </button>
            </div>
          ) : (
            /* Scenario A: No ticket at all */
            <div className="space-y-4 max-w-md mx-auto">
              <div className="w-14 h-14 rounded-2xl bg-amber-50 text-amber-600 border border-amber-200 flex items-center justify-center mx-auto">
                <Ticket className="w-7 h-7 text-amber-700" />
              </div>
              <div className="space-y-1.5">
                <h2 className="text-base font-bold text-slate-900">
                  You must raise a fuel ticket and get Admin approval before submitting a fuel bill.
                </h2>
                <p className="text-xs text-slate-500 leading-relaxed">
                  All fuel disbursements require pre-authorization from the Administrator. Please submit a fuel ticket first.
                </p>
              </div>
              <button
                onClick={() => navigate('/raise-ticket')}
                className="inline-flex items-center gap-2 px-6 py-2.5 rounded-xl bg-[#541019] text-[#f6d782] text-xs font-bold hover:bg-[#430c14] transition shadow-xs"
              >
                <PlusCircle className="w-4 h-4 text-[#d8b15a]" />
                Raise Fuel Ticket Now
              </button>
            </div>
          )}
        </div>
      ) : (
        /* Scenario D: Approved ticket exists -> Allow bill submission */
        <form onSubmit={handleFormSubmit} className="bg-white rounded-2xl border border-slate-200 shadow-sm p-5 sm:p-7 space-y-6">
          
          {/* Approved Ticket Selection Banner */}
          <div className="p-4 rounded-xl bg-emerald-50/80 border border-emerald-200 space-y-3">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2 text-emerald-900 font-bold text-xs uppercase tracking-wider">
                <Ticket className="w-4 h-4 text-emerald-700" />
                Select Approved Fuel Ticket *
              </div>
              <span className="text-[11px] font-semibold text-emerald-800 bg-emerald-100 px-2.5 py-0.5 rounded-full">
                Admin Approved
              </span>
            </div>

            <select
              value={selectedTicketId}
              onChange={(e) => handleTicketSelect(e.target.value)}
              required
              className="w-full text-xs font-semibold p-2.5 border border-emerald-300 rounded-lg bg-white text-slate-900 focus:ring-2 focus:ring-emerald-500 focus:outline-none"
            >
              {ticketStatus.approved_tickets.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.ticket_number} — Bus #{t.bus_number} ({t.requested_litres}L {t.fuel_type}) approved on {formatDateIST(t.reviewed_at)}
                </option>
              ))}
            </select>

            {currentTicket && (
              <div className="text-[11px] text-emerald-900 flex flex-wrap items-center gap-x-4 gap-y-1 pt-1 border-t border-emerald-200/60 font-medium">
                <span>Authorized: <strong>{currentTicket.requested_litres} Litres</strong></span>
                <span>Vehicle: <strong>Bus #{currentTicket.bus_number}</strong> ({currentTicket.bus_registration})</span>
                <span>Fuel: <strong>{currentTicket.fuel_type}</strong></span>
                <span>Approved by: <strong>{currentTicket.reviewer_name || 'Administrator'}</strong></span>
              </div>
            )}
          </div>

          {/* Step 1: Receipt Photo Upload */}
          <div className="space-y-2 border-b border-slate-100 pb-5">
            <label className="block text-xs font-bold text-slate-800 uppercase tracking-wider">
              1. Receipt Document Photo <span className="text-rose-500">*</span>
            </label>
            <p className="text-[11px] text-slate-500">
              Attach or photograph the printed pump slip showing litres, rate, and amount.
            </p>

            <div className="mt-2 flex flex-col sm:flex-row items-center gap-4">
              <label className="cursor-pointer flex-1 w-full flex flex-col items-center justify-center p-6 border-2 border-dashed border-slate-300 hover:border-[#541019] rounded-xl bg-slate-50/60 hover:bg-slate-50 transition text-center group">
                <Camera className="w-8 h-8 text-slate-400 group-hover:text-[#541019] transition mb-1.5" />
                <span className="text-xs font-bold text-slate-700 group-hover:text-[#541019]">
                  {receiptFilename ? 'Change Bill Photo' : 'Upload or Photograph Receipt'}
                </span>
                <span className="text-[10px] text-slate-400 mt-0.5">JPG, PNG, WebP or PDF</span>
                <input
                  type="file"
                  accept="image/*,application/pdf"
                  capture="environment"
                  onChange={handleReceiptFileChange}
                  disabled={uploadingReceipt}
                  className="hidden"
                />
              </label>

              {uploadingReceipt && (
                <div className="flex items-center gap-2 text-xs text-slate-600">
                  <RefreshCw className="w-4 h-4 animate-spin text-[#541019]" />
                  <span>Uploading receipt photo...</span>
                </div>
              )}

              {receiptFilename && !uploadingReceipt && (
                <div className="p-3 bg-emerald-50 border border-emerald-200 rounded-xl text-emerald-900 text-xs flex items-center gap-2">
                  <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
                  <span className="font-mono font-medium truncate max-w-xs">{receiptFilename}</span>
                </div>
              )}
            </div>
          </div>

          {/* Step 2: Bus & Fuel Specifications */}
          <div className="space-y-4">
            <h3 className="text-xs font-bold text-slate-800 uppercase tracking-wider border-b border-slate-100 pb-2">
              2. Refuelling Transaction Details
            </h3>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
              {/* Bus Selection */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Vehicle / Bus <span className="text-rose-500">*</span>
                </label>
                <select
                  value={formBusId}
                  onChange={(e) => {
                    setFormBusId(e.target.value);
                    const sel = allBuses.find(b => String(b.id) === e.target.value);
                    if (sel?.fuel_type) setFormFuelType(sel.fuel_type);
                    if (sel?.current_odometer) setFormOdometer(String(sel.current_odometer));
                  }}
                  required
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none bg-white font-semibold"
                >
                  <option value="">Select bus...</option>
                  {allBuses.map(b => (
                    <option key={b.id} value={b.id}>
                      {b.bus_number} — {b.registration_number || 'KA-XX'} ({b.fuel_type || 'DIESEL'})
                    </option>
                  ))}
                </select>
              </div>

              {/* Fuel Type */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Fuel Type
                </label>
                <select
                  value={formFuelType}
                  onChange={(e) => setFormFuelType(e.target.value)}
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none bg-white font-semibold"
                >
                  <option value="DIESEL">DIESEL</option>
                  <option value="PETROL">PETROL</option>
                  <option value="CNG">CNG</option>
                </select>
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
              {/* Volume */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Actual Litres Dispensed <span className="text-rose-500">*</span>
                </label>
                <input
                  type="number"
                  step="0.01"
                  min="0.1"
                  value={formLitres}
                  onChange={(e) => handleLitresChange(e.target.value)}
                  placeholder="e.g. 45.00"
                  required
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none font-mono font-semibold"
                />
              </div>

              {/* Rate */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Rate / Litre (₹) <span className="text-rose-500">*</span>
                </label>
                <input
                  type="number"
                  step="0.01"
                  min="1"
                  value={formRate}
                  onChange={(e) => handleRateChange(e.target.value)}
                  placeholder="e.g. 89.50"
                  required
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none font-mono font-semibold"
                />
              </div>

              {/* Total Cost */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Total Amount (₹) <span className="text-rose-500">*</span>
                </label>
                <input
                  type="number"
                  step="0.01"
                  value={formCost}
                  onChange={(e) => setFormCost(e.target.value)}
                  placeholder="e.g. 4027.50"
                  required
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none font-mono font-bold text-[#541019]"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
              {/* Odometer */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Current Odometer (km) <span className="text-rose-500">*</span>
                </label>
                <input
                  type="number"
                  step="0.1"
                  min="0"
                  value={formOdometer}
                  onChange={(e) => setFormOdometer(e.target.value)}
                  placeholder="e.g. 15650"
                  required
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none font-mono font-semibold"
                />
              </div>

              {/* Petrol Station */}
              <div>
                <label className="block text-xs font-semibold text-slate-700 mb-1">
                  Fuel Station Name
                </label>
                <input
                  type="text"
                  value={formStation}
                  onChange={(e) => setFormStation(e.target.value)}
                  placeholder="IOC DEALERS, DSS FUEL SOUK"
                  className="w-full text-xs p-2.5 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
                />
              </div>
            </div>
          </div>

          {/* Submit Actions */}
          <div className="pt-4 border-t border-slate-100 flex flex-col sm:flex-row items-center justify-end gap-3">
            <button
              type="button"
              onClick={() => navigate(-1)}
              className="w-full sm:w-auto px-5 py-2.5 rounded-xl border border-slate-300 text-xs font-semibold text-slate-700 hover:bg-slate-50 transition"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={submitting || uploadingReceipt || !selectedTicketId}
              className="w-full sm:w-auto px-6 py-2.5 rounded-xl bg-[#541019] hover:bg-[#68131f] text-[#f6d782] text-xs font-bold transition shadow-sm disabled:opacity-50 flex items-center justify-center gap-2"
            >
              {submitting ? (
                <>
                  <RefreshCw className="w-4 h-4 animate-spin text-[#d8b15a]" />
                  <span>Submitting Entry...</span>
                </>
              ) : (
                <span>Submit Fuel Bill</span>
              )}
            </button>
          </div>
        </form>
      )}
    </div>
  );
};

export default SubmitFuelBill;
