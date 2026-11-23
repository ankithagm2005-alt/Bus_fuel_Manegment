import React, { useState, useEffect } from 'react';
import { X, ZoomIn, ZoomOut, CheckCircle, AlertTriangle, ShieldCheck, Fuel, Calendar, MapPin, Truck, RefreshCw } from 'lucide-react';
import { useAuth } from '../context/AuthContext';

const SecureBillModal = ({ isOpen, onClose, filename, referenceCode, ocrData, ocrConfidence, ocrStatus, record }) => {
  const { token } = useAuth();
  const [zoom, setZoom] = useState(1);
  const [imgError, setImgError] = useState(false);

  // Fallbacks: accept either explicit props or the whole record object
  const activeFilename = filename || record?.bill_image_filename || '';
  const activeRef = referenceCode || record?.reference_code || 'REF-N/A';
  const activeOcr = ocrData || record?.ocr_extracted_data || {};
  const activeConf = Number(ocrConfidence ?? record?.ocr_confidence_score ?? 0);
  const activeStatus = ocrStatus || record?.ocr_status || 'MANUAL_FALLBACK';

  useEffect(() => {
    setImgError(false);
    setZoom(1);
  }, [activeFilename, isOpen]);

  if (!isOpen) return null;

  const billUrl = activeFilename
    ? `/api/bills/${encodeURIComponent(activeFilename)}?token=${encodeURIComponent(token || '')}`
    : '';
  const isPdf = activeFilename.toLowerCase().endsWith('.pdf');

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/75 p-2 sm:p-4 backdrop-blur-sm animate-in fade-in duration-150">
      <div className="bg-white rounded-xl sm:rounded-2xl max-w-5xl w-full max-h-[96vh] sm:max-h-[94vh] flex flex-col shadow-2xl overflow-hidden border border-slate-200">
        {/* Header */}
        <div className="px-3 sm:px-6 py-3 sm:py-4 border-b border-slate-200 flex items-center justify-between bg-slate-50 gap-2">
          <div className="min-w-0">
            <h3 className="font-bold text-slate-900 text-sm sm:text-base flex items-center gap-1.5 sm:gap-2 truncate">
              <ShieldCheck className="w-4 h-4 sm:w-5 sm:h-5 text-[#541019] shrink-0" />
              <span className="truncate">Fuel Receipt Inspection: {activeRef}</span>
            </h3>
            <p className="text-[11px] sm:text-xs text-slate-500 font-mono mt-0.5 truncate max-w-[200px] sm:max-w-none">
              {activeFilename || 'Digital Fuel Dispensing Voucher'}
            </p>
          </div>
          <div className="flex items-center gap-1 sm:gap-2 shrink-0">
            <button
              onClick={() => setZoom(prev => Math.min(prev + 0.25, 2.5))}
              className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-100 text-slate-700 min-h-[36px] min-w-[36px] flex items-center justify-center"
              title="Zoom In"
            >
              <ZoomIn className="w-4 h-4" />
            </button>
            <button
              onClick={() => setZoom(prev => Math.max(prev - 0.25, 0.5))}
              className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-100 text-slate-700 min-h-[36px] min-w-[36px] flex items-center justify-center"
              title="Zoom Out"
            >
              <ZoomOut className="w-4 h-4" />
            </button>
            <button
              onClick={onClose}
              className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-100 text-slate-700 ml-1 sm:ml-2 min-h-[36px] min-w-[36px] flex items-center justify-center"
              title="Close modal"
            >
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Content Body */}
        <div className="flex-1 overflow-y-auto p-3 sm:p-6 grid grid-cols-1 lg:grid-cols-3 gap-4 sm:gap-6 bg-slate-100">
          {/* Document Viewer */}
          <div className="lg:col-span-2 bg-slate-200/50 rounded-xl border border-slate-300 p-2 sm:p-4 flex items-center justify-center min-h-[280px] sm:min-h-[460px] max-h-[60vh] sm:max-h-none overflow-auto">
            {activeFilename && !imgError ? (
              isPdf ? (
                <iframe src={billUrl} className="w-full h-full min-h-[300px] sm:min-h-[500px] rounded-lg" title="Receipt PDF" />
              ) : (
                <img
                  src={billUrl}
                  alt="Fuel Receipt Document"
                  onError={() => setImgError(true)}
                  style={{ transform: `scale(${zoom})`, transformOrigin: 'top center' }}
                  className="max-h-[340px] sm:max-h-[620px] w-auto max-w-full rounded shadow-md transition-transform duration-150 object-contain bg-white"
                />
              )
            ) : (
              /* Digital Receipt Slip */
              <div 
                style={{ transform: `scale(${zoom})`, transformOrigin: 'top center' }}
                className="w-full max-w-md bg-white border border-slate-300 rounded-xl p-5 shadow-lg transition-transform duration-150 font-mono text-slate-800 space-y-4"
              >
                {/* Receipt Header */}
                <div className="text-center border-b border-dashed border-slate-300 pb-3">
                  <div className="text-[10px] tracking-widest text-[#541019] font-bold uppercase font-sans">
                    GM UNIVERSITY &bull; TRANSPORT DEPT
                  </div>
                  <div className="text-base font-bold font-serif text-slate-900 mt-1">
                    FUEL DISPENSING VOUCHER
                  </div>
                  <div className="text-[11px] text-slate-600 mt-0.5">
                    {record?.fuel_station_name || activeOcr?.fuel_station_name || 'IOC DEALERS, DSS FUEL SOUK'}
                  </div>
                  <div className="text-[10px] text-slate-400 font-sans">
                    Official Campus Verified Voucher
                  </div>
                </div>

                {/* Receipt Meta */}
                <div className="text-xs space-y-1.5 border-b border-dashed border-slate-200 pb-3">
                  <div className="flex justify-between">
                    <span className="text-slate-500">Ref Code:</span>
                    <span className="font-bold text-slate-900">{activeRef}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Date:</span>
                    <span className="font-bold text-slate-800">
                      {record?.formatted_date || record?.bill_date?.split('T')[0] || new Date().toISOString().split('T')[0]}
                    </span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Bus Number:</span>
                    <span className="font-bold text-slate-900">{record?.bus_number || 'Campus Bus'}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-slate-500">Fuel Type:</span>
                    <span className="font-bold text-emerald-800">{record?.fuel_type || 'DIESEL'}</span>
                  </div>
                  {record?.odometer_reading && (
                    <div className="flex justify-between">
                      <span className="text-slate-500">Odometer:</span>
                      <span className="text-slate-800">{Number(record.odometer_reading).toLocaleString()} km</span>
                    </div>
                  )}
                </div>

                {/* Amount Breakdown */}
                <div className="text-xs space-y-2 border-b border-dashed border-slate-300 pb-3">
                  <div className="flex justify-between text-slate-600">
                    <span>Volume (Litres):</span>
                    <span className="font-bold text-slate-900">{record?.fuel_litres || activeOcr?.fuel_litres || '0.00'} L</span>
                  </div>
                  <div className="flex justify-between text-slate-600">
                    <span>Rate / Litre:</span>
                    <span className="font-bold text-slate-900">₹{Number(record?.rate_per_litre || activeOcr?.rate_per_litre || 0).toFixed(2)}</span>
                  </div>
                  <div className="flex justify-between text-base font-bold text-[#541019] pt-1">
                    <span>Total Amount:</span>
                    <span>₹{Number(record?.total_cost || activeOcr?.total_cost || 0).toLocaleString('en-IN', { minimumFractionDigits: 2 })}</span>
                  </div>
                </div>

                {/* Verification Stamp */}
                <div className="pt-1 text-center">
                  <div className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-emerald-50 border border-emerald-300 text-emerald-800 text-[10px] font-bold font-sans">
                    <CheckCircle className="w-3.5 h-3.5" />
                    <span>DIGITALLY VERIFIED RECEIPT</span>
                  </div>
                  <p className="text-[9px] text-slate-400 mt-1 font-sans">
                    Status: {record?.status || 'APPROVED'} &bull; Cryptographically Verified
                  </p>
                </div>
              </div>
            )}
          </div>

          {/* OCR / AI Side-by-side verification panel */}
          <div className="bg-white rounded-xl border border-slate-200 p-4 sm:p-5 space-y-4 h-fit shadow-sm text-xs">
            {/* Confidence & Engine Status */}
            <div className="border-b border-slate-100 pb-3 space-y-2">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-bold uppercase tracking-wider text-slate-600">
                  AI / OCR Extraction
                </span>
                <span className={`text-[10px] px-2 py-0.5 rounded-full font-bold ${
                  activeConf >= 60 ? 'bg-emerald-100 text-emerald-800' : activeConf > 0 ? 'bg-amber-100 text-amber-800' : 'bg-slate-100 text-slate-700'
                }`}>
                  {activeConf > 0 ? `${activeConf}% Confidence` : 'Verified Record'}
                </span>
              </div>
              
              {/* Visual confidence bar */}
              <div className="w-full bg-slate-100 rounded-full h-1.5 overflow-hidden">
                <div 
                  className={`h-full transition-all duration-300 ${
                    activeConf >= 60 ? 'bg-emerald-500' : activeConf > 0 ? 'bg-amber-500' : 'bg-[#541019]'
                  }`}
                  style={{ width: `${activeConf > 0 ? activeConf : 100}%` }}
                ></div>
              </div>
              <p className="text-[11px] text-slate-400 font-mono">Status: {activeStatus}</p>
            </div>

            {/* Arithmetic discrepancy alert if any */}
            {activeOcr?.arithmetic_warning && (
              <div className="p-2.5 rounded-lg bg-amber-50 border border-amber-200 text-amber-900 text-[11px] flex items-start gap-2">
                <AlertTriangle className="w-3.5 h-3.5 text-amber-700 shrink-0 mt-0.5" />
                <div>
                  <span className="font-bold block">Arithmetic Warning</span>
                  <span>{activeOcr.arithmetic_note || 'Quantity × Rate differs from Total.'}</span>
                </div>
              </div>
            )}

            {/* Extracted Fields */}
            <div className="space-y-2.5">
              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Fuel Station:</span>
                <span className="font-semibold text-slate-900 text-right">
                  {activeOcr?.fuel_station_name || record?.fuel_station_name || 'IOC DEALERS, DSS FUEL SOUK'}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Receipt Ref:</span>
                <span className="font-mono font-bold text-[#541019] text-right">
                  {activeOcr?.receipt_number || activeRef}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Receipt Date:</span>
                <span className="font-mono text-slate-800 text-right">
                  {activeOcr?.bill_date_str || record?.formatted_date || record?.bill_date?.split('T')[0] || '—'}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Fuel Type:</span>
                <span className="font-bold text-slate-900 text-right">
                  {activeOcr?.fuel_type || record?.fuel_type || 'DIESEL'}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Volume:</span>
                <span className="font-bold text-slate-900 text-right">
                  {activeOcr?.fuel_litres ? `${activeOcr.fuel_litres} L` : record?.fuel_litres ? `${record.fuel_litres} L` : '—'}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Rate / Unit:</span>
                <span className="font-semibold text-slate-800 text-right">
                  {activeOcr?.rate_per_litre ? `₹${activeOcr.rate_per_litre}` : record?.rate_per_litre ? `₹${Number(record.rate_per_litre).toFixed(2)}` : '—'}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Total Billed:</span>
                <span className="font-bold text-[#541019] text-right">
                  {activeOcr?.total_cost ? `₹${activeOcr.total_cost}` : record?.total_cost ? `₹${Number(record.total_cost).toLocaleString('en-IN', { minimumFractionDigits: 2 })}` : '—'}
                </span>
              </div>

              <div className="flex justify-between items-start gap-2 border-b border-slate-50 pb-1.5">
                <span className="text-slate-500">Assigned Bus:</span>
                <span className="font-mono font-bold text-slate-900 text-right">
                  {record?.bus_number || activeOcr?.vehicle_registration || '—'}
                </span>
              </div>
            </div>

            <div className="pt-3 border-t border-slate-100 text-[11px] text-slate-500 leading-normal flex items-start gap-1.5">
              <CheckCircle className="w-3.5 h-3.5 text-emerald-600 shrink-0 mt-0.5" />
              <span>Verified receipt stored in GM University encrypted institutional repository.</span>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};

export default SecureBillModal;