import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import StatusBadge from '../components/StatusBadge';
import SecureBillModal from '../components/SecureBillModal';
import { formatDateIST, formatTimeIST } from '../utils/dateUtils';
import { 
  Fuel, 
  RefreshCw, 
  Search, 
  Filter, 
  Camera, 
  AlertTriangle, 
  CheckCircle2, 
  X, 
  FileText,
  MapPin,
  Calendar,
  Eye,
  Clock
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

  // Receipt state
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
      <div className="pb-1">
        <div className="flex items-center gap-2 mb-1">
          <span className="text-[11px] bg-[#541019] text-[#f6d782] px-2.5 py-0.5 rounded-full font-bold uppercase tracking-wider">
            Navigation &bull; Fuel Logs
          </span>
          <span className="text-[11px] text-slate-400 font-mono">
            Driver: {user?.full_name || user?.username}
          </span>
        </div>
        <h2 className="text-xl sm:text-2xl font-bold text-slate-900 font-serif">
          Fuel Receipts
        </h2>
        <p className="text-xs text-slate-500 mt-0.5">
          Browse, search, and inspect your submitted fuel bills, payment details, and receipt photos
        </p>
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
              Submitted Claims History ({filteredRecords.length})
            </h3>
          </div>
          <button
            onClick={fetchData}
            className="text-xs text-slate-500 hover:text-[#541019] flex items-center gap-1 font-semibold"
          >
            <RefreshCw className="w-3.5 h-3.5" />
            <span>Refresh</span>
          </button>
        </div>

        {filteredRecords.length === 0 ? (
          <div className="text-center py-12 px-4">
            <FileText className="w-12 h-12 text-slate-300 mx-auto mb-3" />
            <h4 className="font-bold text-slate-700 text-sm">No fuel bills found</h4>
            <p className="text-xs text-slate-400 mt-1 max-w-sm mx-auto">
              You haven't submitted any fuel claims matching this criteria. Use "Submit Fuel Bill" in the sidebar to record refuelling.
            </p>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-xs border-collapse">
              <thead>
                <tr className="bg-slate-50 text-slate-600 font-bold border-b border-slate-200 uppercase text-[11px]">
                  <th className="py-3 px-4">Ref Code</th>
                  <th className="py-3 px-4">Date</th>
                  <th className="py-3 px-4">Bus</th>
                  <th className="py-3 px-4">Volume & Rate</th>
                  <th className="py-3 px-4">Total Cost</th>
                  <th className="py-3 px-4">Odometer</th>
                  <th className="py-3 px-4">Station</th>
                  <th className="py-3 px-4">Status</th>
                  <th className="py-3 px-4 text-center">Receipt</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {filteredRecords.map((r) => (
                  <tr key={r.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 font-mono font-bold text-[#541019]">
                      {r.reference_code}
                    </td>
                    <td className="py-3 px-4 whitespace-nowrap">
                      <div className="font-semibold text-slate-700">{formatDateIST(r.bill_date)}</div>
                      <div className="text-[10px] text-slate-400 font-mono">{formatTimeIST(r.bill_date)}</div>
                    </td>
                    <td className="py-3 px-4">
                      <span className="font-bold text-slate-900 block">{r.bus_number}</span>
                      <span className="text-[10px] text-slate-400 font-mono">{r.fuel_type || 'DIESEL'}</span>
                    </td>
                    <td className="py-3 px-4 font-mono">
                      <span className="font-bold text-slate-900">{r.fuel_litres} L</span>
                      <span className="text-slate-400 text-[10px] block">@ ₹{Number(r.rate_per_litre).toFixed(2)}</span>
                    </td>
                    <td className="py-3 px-4 font-mono font-bold text-[#541019]">
                      ₹{Number(r.total_cost).toLocaleString('en-IN', { minimumFractionDigits: 2 })}
                    </td>
                    <td className="py-3 px-4 font-mono text-slate-700">
                      {r.odometer_reading ? `${r.odometer_reading.toLocaleString()} km` : '—'}
                    </td>
                    <td className="py-3 px-4 text-slate-700 max-w-[150px] truncate" title={r.fuel_station_name}>
                      {r.fuel_station_name}
                    </td>
                    <td className="py-3 px-4">
                      <StatusBadge status={r.status} />
                    </td>
                    <td className="py-3 px-4 text-center">
                      {r.bill_image_filename ? (
                        <button
                          onClick={() => setSelectedBillRecord(r)}
                          className="p-1.5 rounded-lg bg-slate-100 hover:bg-[#541019] hover:text-white text-slate-600 transition"
                          title="View Receipt"
                        >
                          <Eye className="w-4 h-4" />
                        </button>
                      ) : (
                        <span className="text-slate-400 italic text-[11px]">None</span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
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
          onClose={() => setSelectedBillRecord(null)}
        />
      )}
    </div>
  );
};

export default DriverMyBills;
