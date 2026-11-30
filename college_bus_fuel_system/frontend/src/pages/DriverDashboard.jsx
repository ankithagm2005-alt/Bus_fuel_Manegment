import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import StatusBadge from '../components/StatusBadge';
import StatCard from '../components/StatCard';
import SecureBillModal from '../components/SecureBillModal';
import { QRCodeSVG } from 'qrcode.react';
import { 
  Bus, 
  Fuel, 
  IndianRupee, 
  Clock, 
  CheckCircle2, 
  AlertTriangle, 
  RefreshCw, 
  Camera, 
  FileText, 
  X,
  Eye,
  QrCode,
  Copy,
  Check,
  ShieldCheck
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
  
  // Receipt scan state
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
  
  // View receipt modal
  const [selectedBillRecord, setSelectedBillRecord] = useState(null);

  // Petrol Bunk Ticket & QR State
  const [ticketStatus, setTicketStatus] = useState(null);
  const [isQrModalOpen, setIsQrModalOpen] = useState(false);
  const [copiedToken, setCopiedToken] = useState(false);

  const fetchDriverData = async () => {
    setLoading(true);
    try {
      const [busRes, busesRes, recordsRes, ticketStatusRes] = await Promise.all([
        api.get('/buses/my-assigned').catch(() => ({ data: { bus: null } })),
        api.get('/buses').catch(() => ({ data: { buses: [] } })),
        api.get('/fuel/records').catch(() => ({ data: { records: [] } })),
        api.get('/tickets/driver-status').catch(() => ({ data: null }))
      ]);

      const myBus = busRes.data?.bus || null;
      setAssignedBus(myBus);
      setAllBuses(busesRes.data?.buses || []);
      setRecords(recordsRes.data?.records || []);
      setTicketStatus(ticketStatusRes.data || null);
      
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

  // Approved ticket calculation for QR
  const approvedTickets = ticketStatus?.approved_tickets || [];
  const activeApprovedTicket = approvedTickets.find(
    t => t.qr_token && t.dispense_status !== 'DISPENSED'
  ) || approvedTickets[0] || null;

  const handleCopyToken = (token) => {
    if (!token) return;
    navigator.clipboard.writeText(token);
    setCopiedToken(true);
    setTimeout(() => setCopiedToken(false), 2000);
  };

  const formatExpiryTime = (isoString) => {
    if (!isoString) return 'No expiry set';
    try {
      const d = new Date(isoString);
      return d.toLocaleString('en-IN', {
        timeZone: 'Asia/Kolkata',
        day: 'numeric',
        month: 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
        hour12: true
      }) + ' IST';
    } catch {
      return isoString;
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
      setSubmitError(err.response?.data?.error || 'Failed to upload receipt image. Please enter details manually.');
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
        bill_date: new Date().toISOString()
      };

      await api.post('/fuel/submit', payload);

      setSubmitSuccess('Fuel bill submitted successfully! It is now in queue for Admin approval.');
      setFormLitres('');
      setFormRate('');
      setFormCost('');
      setReceiptFilename('');
      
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

      {/* Approved Fuel Ticket Banner */}
      {activeApprovedTicket && (
        <div className="bg-gradient-to-r from-amber-50 via-white to-amber-50/50 border border-amber-200 rounded-xl p-4 sm:p-5 shadow-sm relative overflow-hidden">
          <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
            <div className="flex items-start sm:items-center gap-3">
              <div className="w-10 h-10 rounded-xl bg-[#541019] text-[#f6d782] flex items-center justify-center shrink-0 shadow-sm">
                <Fuel className="w-5 h-5 text-[#f6d782]" />
              </div>
              <div className="space-y-1">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-serif font-bold text-slate-900 text-sm sm:text-base">
                    Approved Fuel Authorization
                  </span>
                  <span className="font-mono text-xs font-bold text-[#541019] bg-[#541019]/10 px-2 py-0.5 rounded">
                    {activeApprovedTicket.ticket_number}
                  </span>
                  {activeApprovedTicket.dispense_status === 'DISPENSED' ? (
                    <span className="text-[11px] font-bold text-emerald-800 bg-emerald-100/80 border border-emerald-300 px-2 py-0.5 rounded-full flex items-center gap-1">
                      <CheckCircle2 className="w-3 h-3 text-emerald-600" />
                      Dispensed ({activeApprovedTicket.dispensed_litres || activeApprovedTicket.approved_litres} L)
                    </span>
                  ) : (
                    <span className="text-[11px] font-bold text-amber-800 bg-amber-100/80 border border-amber-300 px-2 py-0.5 rounded-full flex items-center gap-1">
                      <Clock className="w-3 h-3 text-amber-600" />
                      Ready for Dispensing
                    </span>
                  )}
                </div>
                <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-xs text-slate-600">
                  <span>Bus: <strong className="text-slate-900 font-mono">{activeApprovedTicket.bus_number}</strong></span>
                  <span>Approved: <strong className="text-[#541019] font-bold">{activeApprovedTicket.approved_litres} L</strong> Diesel</span>
                  {activeApprovedTicket.qr_expires_at && (
                    <span className="text-slate-500">
                      QR Expiry: <strong className="text-slate-700 font-medium">{formatExpiryTime(activeApprovedTicket.qr_expires_at)}</strong>
                    </span>
                  )}
                </div>
              </div>
            </div>

            <div className="flex items-center gap-2 self-start md:self-auto shrink-0">
              {activeApprovedTicket.qr_token && activeApprovedTicket.dispense_status !== 'DISPENSED' && (
                <button
                  type="button"
                  onClick={() => setIsQrModalOpen(true)}
                  className="flex items-center gap-2 px-4 py-2.5 bg-[#541019] hover:bg-[#6b1420] text-[#f6d782] font-semibold text-xs sm:text-sm rounded-lg shadow-sm hover:shadow transition-all duration-150 cursor-pointer"
                >
                  <QrCode className="w-4 h-4 text-[#f6d782]" />
                  <span>Show Petrol Bunk QR Code</span>
                </button>
              )}
              <button
                type="button"
                onClick={fetchDriverData}
                title="Refresh ticket status"
                className="p-2.5 text-slate-500 hover:text-slate-700 bg-white border border-slate-200 rounded-lg hover:bg-slate-50 transition-colors shadow-2xs"
              >
                <RefreshCw className="w-4 h-4" />
              </button>
            </div>
          </div>
        </div>
      )}

      {/* KPI Cards */}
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

      {/* Assigned Vehicle Details */}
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

      {/* Petrol Bunk QR Modal */}
      {isQrModalOpen && activeApprovedTicket?.qr_token && (
        <div className="fixed inset-0 bg-black/60 backdrop-blur-sm z-50 flex items-center justify-center p-4">
          <div className="bg-white rounded-2xl max-w-md w-full shadow-2xl border border-slate-200 overflow-hidden animate-in fade-in zoom-in-95 duration-150">
            {/* Modal Header */}
            <div className="bg-gradient-to-r from-[#541019] to-[#3d0a11] text-white p-5 flex items-center justify-between">
              <div className="flex items-center gap-3">
                <div className="w-10 h-10 rounded-xl bg-white/10 flex items-center justify-center text-[#f6d782]">
                  <QrCode className="w-6 h-6" />
                </div>
                <div>
                  <h3 className="font-bold text-base font-serif text-white">Petrol Bunk QR Code</h3>
                  <p className="text-xs text-amber-200/90 font-sans">Authorized Fuel Dispensing Voucher</p>
                </div>
              </div>
              <button
                type="button"
                onClick={() => setIsQrModalOpen(false)}
                className="w-8 h-8 rounded-lg bg-white/10 hover:bg-white/20 text-white flex items-center justify-center transition-colors cursor-pointer"
                aria-label="Close"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {/* Modal Body */}
            <div className="p-6 space-y-4">
              {/* Ticket Details Summary */}
              <div className="bg-slate-50 border border-slate-200 rounded-xl p-3.5 grid grid-cols-2 gap-2 text-xs">
                <div>
                  <span className="text-[10px] text-slate-400 font-bold uppercase block">Ticket Number</span>
                  <span className="font-mono font-bold text-slate-900">{activeApprovedTicket.ticket_number}</span>
                </div>
                <div>
                  <span className="text-[10px] text-slate-400 font-bold uppercase block">Vehicle</span>
                  <span className="font-mono font-bold text-slate-900">{activeApprovedTicket.bus_number}</span>
                </div>
                <div>
                  <span className="text-[10px] text-slate-400 font-bold uppercase block">Approved Volume</span>
                  <span className="font-bold text-[#541019] text-sm">{activeApprovedTicket.approved_litres} L Diesel</span>
                </div>
                <div>
                  <span className="text-[10px] text-slate-400 font-bold uppercase block">Valid Until</span>
                  <span className="font-medium text-slate-700">{formatExpiryTime(activeApprovedTicket.qr_expires_at)}</span>
                </div>
              </div>

              {/* QR Code Container */}
              <div className="bg-white border-2 border-slate-200 rounded-2xl p-5 flex flex-col items-center justify-center shadow-inner">
                <QRCodeSVG
                  value={activeApprovedTicket.qr_token}
                  size={220}
                  level="M"
                  includeMargin={true}
                  className="rounded-lg shadow-sm"
                />
                <div className="mt-3 flex items-center gap-1.5 text-xs text-slate-600 font-medium">
                  <ShieldCheck className="w-4 h-4 text-emerald-600" />
                  <span>Present to Bunk Member for Scanning</span>
                </div>
              </div>

              {/* Monospace Token & Copy Action */}
              <div className="space-y-1.5">
                <div className="flex items-center justify-between text-[11px] text-slate-500 font-medium">
                  <span>Cryptographic QR Token</span>
                  <span className="text-[10px] text-slate-400 font-mono">Single-use</span>
                </div>
                <div className="bg-slate-50 border border-slate-200 rounded-xl p-2.5 flex items-center justify-between gap-2">
                  <div className="truncate flex-1">
                    <span className="font-mono text-xs text-slate-700 truncate block select-all">
                      {activeApprovedTicket.qr_token}
                    </span>
                  </div>
                  <button
                    type="button"
                    onClick={() => handleCopyToken(activeApprovedTicket.qr_token)}
                    className="flex items-center gap-1 px-3 py-1.5 text-xs font-semibold rounded-lg border border-slate-300 bg-white hover:bg-slate-50 text-slate-700 transition-colors shrink-0 shadow-sm cursor-pointer"
                  >
                    {copiedToken ? (
                      <>
                        <Check className="w-3.5 h-3.5 text-emerald-600" />
                        <span className="text-emerald-600 font-bold">Copied!</span>
                      </>
                    ) : (
                      <>
                        <Copy className="w-3.5 h-3.5 text-slate-500" />
                        <span>Copy</span>
                      </>
                    )}
                  </button>
                </div>
              </div>
            </div>

            {/* Modal Footer */}
            <div className="bg-slate-50 border-t border-slate-200 px-6 py-3.5 flex justify-end">
              <button
                type="button"
                onClick={() => setIsQrModalOpen(false)}
                className="px-4 py-2 text-xs font-semibold text-slate-700 bg-white border border-slate-300 rounded-lg hover:bg-slate-100 transition-colors shadow-sm cursor-pointer"
              >
                Close
              </button>
            </div>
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
          onClose={() => setSelectedBillRecord(null)}
        />
      )}
    </div>
  );
};

export default DriverDashboard;
