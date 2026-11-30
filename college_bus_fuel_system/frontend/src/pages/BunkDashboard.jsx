import React, { useState, useEffect, useRef } from 'react';
import { useAuth } from '../context/AuthContext';
import { useNavigate } from 'react-router-dom';
import api from '../api/client';
import { Html5Qrcode, Html5QrcodeSupportedFormats, Html5QrcodeScannerState } from 'html5-qrcode';
import { 
  Fuel, 
  QrCode, 
  CheckCircle2, 
  AlertCircle, 
  Clock, 
  Bus, 
  User, 
  LogOut, 
  RefreshCw, 
  Search, 
  Check, 
  ShieldCheck,
  Camera,
  CameraOff,
  SwitchCamera,
  Image as ImageIcon,
  AlertTriangle
} from 'lucide-react';

export default function BunkDashboard() {
  const { user, logout } = useAuth();
  const navigate = useNavigate();

  const [tokenInput, setTokenInput] = useState('');
  const [verifying, setVerifying] = useState(false);
  const [ticketData, setTicketData] = useState(null);
  const [errorMsg, setErrorMsg] = useState('');
  const [successMsg, setSuccessMsg] = useState('');

  const [dispensedLitres, setDispensedLitres] = useState('');
  const [confirming, setConfirming] = useState(false);
  const [confirmedReceipt, setConfirmedReceipt] = useState(null);

  const [history, setHistory] = useState([]);
  const [loadingHistory, setLoadingHistory] = useState(false);

  // Camera scanner state
  const [cameraActive, setCameraActive] = useState(false);
  const [cameras, setCameras] = useState([]);
  const [selectedCameraId, setSelectedCameraId] = useState('');
  const [scanningStatus, setScanningStatus] = useState(''); // '', 'initializing', 'scanning', 'error'
  const [isInsecureContext, setIsInsecureContext] = useState(false);
  const [scanningFile, setScanningFile] = useState(false);

  const scannerRef = useRef(null);
  const fileInputRef = useRef(null);

  const handleLogout = () => {
    stopCamera();
    logout();
    navigate('/login');
  };

  const fetchHistory = async () => {
    try {
      setLoadingHistory(true);
      const res = await api.get('/bunk/history');
      setHistory(res.data.history || []);
    } catch (_) {
      // Ignored
    } finally {
      setLoadingHistory(false);
    }
  };

  useEffect(() => {
    const isSecure = window.isSecureContext || 
      window.location.hostname === 'localhost' || 
      window.location.hostname === '127.0.0.1';
    setIsInsecureContext(!isSecure);

    fetchHistory();
    return () => {
      stopCamera();
    };
  }, []);

  const stopCamera = async () => {
    if (scannerRef.current) {
      try {
        if (scannerRef.current.getState() === Html5QrcodeScannerState.SCANNING) {
          await scannerRef.current.stop();
        }
        scannerRef.current.clear();
      } catch (err) {
        console.warn('Error stopping scanner:', err);
      }
      scannerRef.current = null;
    }
    setCameraActive(false);
    setScanningStatus('');
  };

  const startCamera = async () => {
    setErrorMsg('');
    setScanningStatus('initializing');

    // Check secure context
    if (!window.isSecureContext && window.location.hostname !== 'localhost' && window.location.hostname !== '127.0.0.1') {
      setErrorMsg(`Camera access requires a secure connection (HTTPS). Please open https://${window.location.hostname}:3000 or use the photo capture button below.`);
      setScanningStatus('error');
      return;
    }

    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      setErrorMsg('Camera access is not supported by this browser. Please use photo capture or manual token input.');
      setScanningStatus('error');
      return;
    }

    setCameraActive(true);
  };

  const handleSwitchCamera = (newCameraId) => {
    setSelectedCameraId(newCameraId);
  };

  // Html5Qrcode Scanner Lifecycle Effect
  useEffect(() => {
    let isCancelled = false;

    const initScanner = async () => {
      if (!cameraActive) return;

      const element = document.getElementById('qr-reader');
      if (!element) return;

      // Stop previous instance if any
      if (scannerRef.current) {
        try {
          if (scannerRef.current.getState() === Html5QrcodeScannerState.SCANNING) {
            await scannerRef.current.stop();
          }
          scannerRef.current.clear();
        } catch (_) {}
        scannerRef.current = null;
      }

      const html5QrCode = new Html5Qrcode('qr-reader', {
        formatsToSupport: [Html5QrcodeSupportedFormats.QR_CODE],
        verbose: false
      });
      scannerRef.current = html5QrCode;

      try {
        // Enumerate devices to populate camera switcher
        let deviceList = [];
        try {
          deviceList = await Html5Qrcode.getCameras();
          if (!isCancelled && deviceList && deviceList.length > 0) {
            setCameras(deviceList);
          }
        } catch (_) {}

        // Determine camera target (prefer back/environment camera)
        let cameraConfig;
        if (selectedCameraId) {
          cameraConfig = selectedCameraId;
        } else if (deviceList && deviceList.length > 0) {
          const backCam = deviceList.find(c => 
            /back|rear|environment|facing\s*back/i.test(c.label)
          );
          cameraConfig = backCam ? backCam.id : deviceList[0].id;
          if (!isCancelled && !selectedCameraId) {
            setSelectedCameraId(cameraConfig);
          }
        } else {
          cameraConfig = { facingMode: 'environment' };
        }

        const config = {
          fps: 15,
          qrbox: (viewfinderWidth, viewfinderHeight) => {
            const minEdge = Math.min(viewfinderWidth, viewfinderHeight);
            const edge = Math.max(180, Math.floor(minEdge * 0.72));
            return { width: edge, height: edge };
          },
          aspectRatio: 1.333333
        };

        await html5QrCode.start(
          cameraConfig,
          config,
          (decodedText) => {
            if (isCancelled) return;
            // Successful scan
            if (navigator.vibrate) {
              try { navigator.vibrate(100); } catch (_) {}
            }
            stopCamera();
            setTokenInput(decodedText.trim());
            handleVerifyToken(null, decodedText.trim());
          },
          () => {
            // Frame parse error - ignore while scanning
          }
        );

        if (!isCancelled) {
          setScanningStatus('scanning');
        }
      } catch (err) {
        if (isCancelled) return;
        console.error('Html5Qrcode start error:', err);
        let userFriendlyMsg = 'Could not start camera scanner. Please enter token manually.';
        const errStr = (err && (err.name || err.message || String(err))).toLowerCase();

        if (errStr.includes('notallowed') || errStr.includes('permission')) {
          userFriendlyMsg = 'Camera permission was denied. Please allow camera permissions in your browser address bar.';
        } else if (errStr.includes('notreadable') || errStr.includes('trackstart') || errStr.includes('in use')) {
          userFriendlyMsg = 'Camera is already in use by another application or tab. Please close other camera apps and retry.';
        } else if (errStr.includes('notfound') || errStr.includes('device')) {
          userFriendlyMsg = 'No camera found on this device. Please use manual token input or photo upload.';
        } else if (errStr.includes('overconstrained')) {
          userFriendlyMsg = 'Camera resolution constraints not supported. Please retry with a different camera.';
        }

        setErrorMsg(userFriendlyMsg);
        setScanningStatus('error');
        setCameraActive(false);
      }
    };

    initScanner();

    return () => {
      isCancelled = true;
      if (scannerRef.current) {
        try {
          if (scannerRef.current.getState() === Html5QrcodeScannerState.SCANNING) {
            scannerRef.current.stop();
          }
          scannerRef.current.clear();
        } catch (_) {}
        scannerRef.current = null;
      }
    };
  }, [cameraActive, selectedCameraId]);

  // Native Photo File Scan Fallback (Works even in non-secure HTTP mobile contexts)
  const handleFileScan = async (e) => {
    const file = e.target.files?.[0];
    if (!file) return;

    setScanningFile(true);
    setErrorMsg('');
    try {
      const dummyElement = document.getElementById('qr-file-dummy');
      if (!dummyElement) {
        throw new Error('Scanner element not found');
      }
      const html5QrCode = new Html5Qrcode('qr-file-dummy', false);
      const decodedText = await html5QrCode.scanFile(file, false);
      html5QrCode.clear();
      if (decodedText) {
        setTokenInput(decodedText.trim());
        handleVerifyToken(null, decodedText.trim());
      }
    } catch (err) {
      setErrorMsg('Could not detect a clear QR code in the selected photo. Please ensure the QR is well-lit and in focus, or enter token manually.');
    } finally {
      setScanningFile(false);
      if (e.target) e.target.value = '';
    }
  };

  const handleVerifyToken = async (e, tokenOverride = null) => {
    if (e) e.preventDefault();
    const token = (tokenOverride !== null ? tokenOverride : tokenInput).trim();
    if (!token) {
      setErrorMsg('Please enter or scan a valid QR token.');
      return;
    }

    setVerifying(true);
    setErrorMsg('');
    setSuccessMsg('');
    setConfirmedReceipt(null);
    setTicketData(null);

    try {
      const res = await api.get(`/bunk/verify-ticket/${encodeURIComponent(token)}`);
      if (res.data.valid && res.data.ticket) {
        setTicketData(res.data.ticket);
        setDispensedLitres(res.data.ticket.approved_litres?.toString() || '');
        stopCamera();
      } else {
        setErrorMsg('Invalid or unrecognized ticket QR code.');
      }
    } catch (err) {
      const msg = err.response?.data?.error || err.response?.data?.message || 'Verification failed. Token may be invalid or expired.';
      setErrorMsg(msg);
    } finally {
      setVerifying(false);
    }
  };

  const handleConfirmDispense = async (e) => {
    e.preventDefault();
    if (!ticketData) return;

    const litres = parseFloat(dispensedLitres);
    if (isNaN(litres) || litres <= 0) {
      setErrorMsg('Please enter a valid diesel quantity in litres.');
      return;
    }

    if (litres > ticketData.approved_litres) {
      setErrorMsg(`Dispensed quantity (${litres} L) cannot exceed the approved ceiling of ${ticketData.approved_litres} L.`);
      return;
    }

    setConfirming(true);
    setErrorMsg('');

    try {
      const res = await api.post('/bunk/confirm-dispense', {
        qr_token: tokenInput.trim(),
        dispensed_litres: litres
      });

      setConfirmedReceipt(res.data);
      setSuccessMsg(`Diesel dispensing of ${litres} L for Ticket #${res.data.ticket_number} recorded successfully!`);
      setTicketData(null);
      setTokenInput('');
      setDispensedLitres('');
      fetchHistory();
    } catch (err) {
      const msg = err.response?.data?.error || 'Dispense confirmation failed. Please re-verify ticket.';
      setErrorMsg(msg);
    } finally {
      setConfirming(false);
    }
  };

  const handleResetForNext = () => {
    setTicketData(null);
    setConfirmedReceipt(null);
    setTokenInput('');
    setDispensedLitres('');
    setErrorMsg('');
    setSuccessMsg('');
  };

  return (
    <div className="min-h-screen bg-slate-100 flex flex-col font-sans">
      {/* Top Navbar */}
      <header className="bg-[#541019] text-white shadow-md sticky top-0 z-30">
        <div className="max-w-5xl mx-auto px-4 py-3 flex items-center justify-between">
          <div className="flex items-center space-x-3">
            <div className="bg-amber-400 p-1.5 rounded-lg text-[#541019]">
              <Fuel className="w-5 h-5 font-bold" />
            </div>
            <div>
              <h1 className="text-base sm:text-lg font-bold tracking-tight">PETROL BUNK OPERATOR PORTAL</h1>
              <p className="text-xs text-amber-200">
                Station: <span className="font-semibold text-white">{user?.full_name || user?.username || 'Authorized Station'}</span>
              </p>
            </div>
          </div>
          <div className="flex items-center space-x-3">
            <span className="hidden sm:inline-block text-xs bg-[#6b1823] px-2.5 py-1 rounded text-stone-200 border border-red-900/40">
              User: {user?.username}
            </span>
            <button
              onClick={handleLogout}
              className="flex items-center space-x-1.5 bg-white/10 hover:bg-white/20 px-3 py-1.5 rounded text-xs font-semibold transition"
              title="Logout"
            >
              <LogOut className="w-4 h-4" />
              <span className="hidden sm:inline">Logout</span>
            </button>
          </div>
        </div>
      </header>

      {/* Main Container */}
      <main className="flex-1 max-w-4xl w-full mx-auto px-4 py-6 space-y-6">

        {/* Global Error Banner */}
        {errorMsg && (
          <div className="bg-rose-50 border-l-4 border-rose-500 p-4 rounded-r-lg shadow-sm flex items-start space-x-3">
            <AlertCircle className="w-5 h-5 text-rose-600 flex-shrink-0 mt-0.5" />
            <div className="flex-1">
              <h4 className="text-sm font-bold text-rose-800">Dispensing Error</h4>
              <p className="text-xs text-rose-700 mt-0.5">{errorMsg}</p>
            </div>
            <button onClick={() => setErrorMsg('')} className="text-rose-400 hover:text-rose-700 text-xs font-bold">
              Dismiss
            </button>
          </div>
        )}

        {/* Global Success Banner */}
        {successMsg && !confirmedReceipt && (
          <div className="bg-emerald-50 border-l-4 border-emerald-500 p-4 rounded-r-lg shadow-sm flex items-start space-x-3">
            <CheckCircle2 className="w-5 h-5 text-emerald-600 flex-shrink-0 mt-0.5" />
            <p className="text-sm font-semibold text-emerald-800">{successMsg}</p>
          </div>
        )}

        {/* STEP 5: SUCCESS RECEIPT MODAL / CARD */}
        {confirmedReceipt && (
          <div className="bg-white rounded-xl shadow-md border-2 border-emerald-500 p-6 text-center space-y-4">
            <div className="w-16 h-16 bg-emerald-100 rounded-full flex items-center justify-center mx-auto text-emerald-600 shadow-inner">
              <Check className="w-8 h-8 stroke-[3]" />
            </div>
            <div>
              <span className="text-xs font-bold uppercase tracking-wider text-emerald-600 bg-emerald-50 px-3 py-1 rounded-full border border-emerald-200">
                Dispense Confirmed
              </span>
              <h2 className="text-xl font-bold text-slate-800 mt-2 font-serif">Fuel Dispensing Completed</h2>
              <p className="text-xs text-slate-500">Transaction recorded in College Fleet audit log.</p>
            </div>

            <div className="bg-slate-50 rounded-lg p-4 max-w-md mx-auto text-left text-xs space-y-2 border border-slate-200">
              <div className="flex justify-between border-b pb-1.5">
                <span className="text-slate-500">Ticket Number:</span>
                <span className="font-bold font-mono text-slate-800">{confirmedReceipt.ticket_number}</span>
              </div>
              <div className="flex justify-between border-b pb-1.5">
                <span className="text-slate-500">Bus Identifier:</span>
                <span className="font-bold text-slate-800">{confirmedReceipt.bus_number}</span>
              </div>
              <div className="flex justify-between border-b pb-1.5">
                <span className="text-slate-500">Diesel Supplied:</span>
                <span className="font-bold text-emerald-700 text-sm">{confirmedReceipt.dispensed_litres} Litres</span>
              </div>
              <div className="flex justify-between border-b pb-1.5">
                <span className="text-slate-500">Dispense Time:</span>
                <span className="font-mono text-slate-700">{confirmedReceipt.dispensed_at_ist}</span>
              </div>
              <div className="flex justify-between">
                <span className="text-slate-500">Recorded Station:</span>
                <span className="font-semibold text-slate-800">{confirmedReceipt.station_name}</span>
              </div>
            </div>

            <button
              onClick={handleResetForNext}
              className="bg-[#541019] hover:bg-[#6b1823] text-white px-6 py-2.5 rounded-lg text-sm font-bold shadow transition inline-flex items-center space-x-2"
            >
              <QrCode className="w-4 h-4" />
              <span>Scan Next Fuel Ticket</span>
            </button>
          </div>
        )}

        {/* STEP 1: SCAN QR CODE / INPUT TOKEN (Shown when no ticket is verified yet) */}
        {!ticketData && !confirmedReceipt && (
          <div className="bg-white rounded-xl shadow-sm border border-slate-200 overflow-hidden">
            {/* Hidden dummy elements for file scanning and camera capture */}
            <div id="qr-file-dummy" className="hidden" />
            <input 
              ref={fileInputRef} 
              type="file" 
              accept="image/*" 
              capture="environment" 
              onChange={handleFileScan} 
              className="hidden" 
            />

            <div className="bg-slate-50 border-b border-slate-200 px-5 py-3.5 flex flex-wrap items-center justify-between gap-2">
              <div className="flex items-center space-x-2.5">
                <div className="bg-[#541019] p-1.5 rounded-md text-white">
                  <QrCode className="w-4 h-4" />
                </div>
                <h3 className="text-sm font-bold text-slate-800 uppercase tracking-wide">
                  Step 1: Scan Approved Fuel QR Code
                </h3>
              </div>

              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => fileInputRef.current?.click()}
                  disabled={scanningFile}
                  title="Capture or select QR photo using mobile camera"
                  className="text-xs px-3 py-1.5 rounded-lg font-semibold flex items-center space-x-1.5 transition bg-white text-slate-700 hover:bg-slate-100 border border-slate-300 shadow-2xs"
                >
                  <ImageIcon className="w-3.5 h-3.5 text-slate-500" />
                  <span>{scanningFile ? 'Scanning Image...' : 'Take Photo to Scan'}</span>
                </button>

                <button
                  type="button"
                  onClick={cameraActive ? stopCamera : startCamera}
                  className={`text-xs px-3 py-1.5 rounded-lg font-semibold flex items-center space-x-1.5 transition shadow-2xs ${
                    cameraActive 
                      ? 'bg-rose-100 text-rose-700 hover:bg-rose-200 border border-rose-300' 
                      : 'bg-[#541019] text-[#f6d782] hover:bg-[#6b1420]'
                  }`}
                >
                  {cameraActive ? (
                    <>
                      <CameraOff className="w-3.5 h-3.5" />
                      <span>Close Camera</span>
                    </>
                  ) : (
                    <>
                      <Camera className="w-3.5 h-3.5" />
                      <span>Open Camera Scanner</span>
                    </>
                  )}
                </button>
              </div>
            </div>

            <div className="p-5 space-y-4">
              {/* Insecure Context Guidance Alert */}
              {isInsecureContext && (
                <div className="bg-amber-50 border border-amber-300 rounded-lg p-3 text-xs text-amber-900 space-y-1.5">
                  <div className="flex items-center gap-1.5 font-bold text-amber-800">
                    <AlertTriangle className="w-4 h-4 text-amber-600 shrink-0" />
                    <span>Mobile Browser Security Notice (HTTP LAN Access)</span>
                  </div>
                  <p className="text-[11px] text-amber-800">
                    Mobile browsers require HTTPS to stream live camera video over Wi-Fi. For live video, connect to the secure HTTPS port:
                  </p>
                  <div className="bg-white/80 p-2 rounded border border-amber-200 font-mono text-[11px] text-slate-800 break-all">
                    https://{window.location.hostname}:3000
                  </div>
                  <p className="text-[11px] text-amber-800">
                    Alternatively, click <strong>"Take Photo to Scan"</strong> above to capture and decode the QR code directly with your phone camera over HTTP.
                  </p>
                </div>
              )}

              {/* Camera Scanner Viewport */}
              {cameraActive && (
                <div className="space-y-2">
                  {/* Camera Selection Switcher (when multiple cameras available) */}
                  {cameras.length > 1 && (
                    <div className="flex items-center justify-between bg-slate-50 border border-slate-200 rounded-lg px-3 py-1.5 max-w-md mx-auto">
                      <div className="flex items-center gap-1.5 text-xs text-slate-600 font-medium">
                        <SwitchCamera className="w-4 h-4 text-[#541019]" />
                        <span>Camera:</span>
                      </div>
                      <select
                        value={selectedCameraId}
                        onChange={(e) => handleSwitchCamera(e.target.value)}
                        className="bg-white border border-slate-300 rounded px-2 py-1 text-xs text-slate-800 font-medium focus:ring-1 focus:ring-[#541019] outline-none max-w-[200px] truncate"
                      >
                        {cameras.map((cam, idx) => (
                          <option key={cam.id || idx} value={cam.id}>
                            {cam.label || `Camera ${idx + 1}`}
                          </option>
                        ))}
                      </select>
                    </div>
                  )}

                  {/* Html5Qrcode Scanner Target Viewport */}
                  <div className="relative bg-black rounded-xl overflow-hidden border border-slate-700 max-w-md mx-auto shadow-inner flex flex-col items-center justify-center min-h-[280px]">
                    <div id="qr-reader" className="w-full" />
                    {scanningStatus === 'initializing' && (
                      <div className="absolute inset-0 bg-black/80 flex flex-col items-center justify-center text-white space-y-2 z-10">
                        <RefreshCw className="w-7 h-7 animate-spin text-[#f6d782]" />
                        <span className="text-xs font-semibold">Starting camera preview...</span>
                      </div>
                    )}
                  </div>

                  <p className="text-center text-[11px] text-slate-500 font-medium">
                    Align the Driver's Fuel Ticket QR code inside the viewfinder box.
                  </p>
                </div>
              )}

              {/* Manual Token Entry Form */}
              <form onSubmit={handleVerifyToken} className="space-y-3">
                <label className="block text-xs font-bold text-slate-700 uppercase tracking-wider">
                  Driver Ticket QR Token
                </label>
                <div className="flex gap-2">
                  <div className="relative flex-1">
                    <div className="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-slate-400">
                      <Search className="w-4 h-4" />
                    </div>
                    <input
                      type="text"
                      value={tokenInput}
                      onChange={(e) => setTokenInput(e.target.value)}
                      placeholder="e.g. QTK-2026-a9f82bc3d4e5f67a..."
                      className="w-full pl-9 pr-3 py-2.5 border border-slate-300 rounded-lg text-sm font-mono focus:ring-2 focus:ring-[#541019] focus:outline-none"
                    />
                  </div>
                  <button
                    type="submit"
                    disabled={verifying || !tokenInput.trim()}
                    className="bg-[#541019] hover:bg-[#6b1823] disabled:opacity-50 text-white px-5 py-2.5 rounded-lg text-xs font-bold uppercase tracking-wider flex items-center space-x-2 transition shadow-sm cursor-pointer"
                  >
                    {verifying ? (
                      <>
                        <RefreshCw className="w-4 h-4 animate-spin" />
                        <span>Verifying...</span>
                      </>
                    ) : (
                      <>
                        <ShieldCheck className="w-4 h-4" />
                        <span>Verify Ticket</span>
                      </>
                    )}
                  </button>
                </div>
                <p className="text-[11px] text-slate-500">
                  Tip: Point camera at the Driver's mobile screen, capture a photo, or paste the secure 64-character token directly.
                </p>
              </form>
            </div>
          </div>
        )}

        {/* STEP 2, 3 & 4: TICKET DETAILS & DIESEL LITRES ENTRY */}
        {ticketData && !confirmedReceipt && (
          <div className="bg-white rounded-xl shadow-md border border-slate-300 overflow-hidden space-y-0">
            {/* Ticket Header */}
            <div className="bg-amber-50 border-b border-amber-200 px-5 py-3.5 flex items-center justify-between">
              <div className="flex items-center space-x-2">
                <CheckCircle2 className="w-5 h-5 text-emerald-600" />
                <span className="font-bold text-sm text-amber-900 uppercase">
                  Step 2: Approved Ticket Verified
                </span>
              </div>
              <span className="text-xs font-mono font-bold bg-white text-slate-700 px-2.5 py-1 rounded border border-amber-300">
                {ticketData.ticket_number}
              </span>
            </div>

            {/* Ticket Information Grid */}
            <div className="p-5 grid grid-cols-1 sm:grid-cols-2 gap-4 border-b border-slate-200 bg-slate-50/50">
              <div className="flex items-start space-x-3 bg-white p-3 rounded-lg border border-slate-200">
                <Bus className="w-5 h-5 text-slate-500 mt-0.5" />
                <div>
                  <div className="text-[11px] font-bold text-slate-400 uppercase">Bus Number & Reg</div>
                  <div className="text-sm font-bold text-slate-800">{ticketData.bus_number}</div>
                  <div className="text-xs font-mono text-slate-500">{ticketData.bus_registration}</div>
                </div>
              </div>

              <div className="flex items-start space-x-3 bg-white p-3 rounded-lg border border-slate-200">
                <User className="w-5 h-5 text-slate-500 mt-0.5" />
                <div>
                  <div className="text-[11px] font-bold text-slate-400 uppercase">Assigned Driver</div>
                  <div className="text-sm font-bold text-slate-800">{ticketData.driver_name}</div>
                  <div className="text-xs font-mono text-slate-500">{ticketData.driver_phone || 'Phone on file'}</div>
                </div>
              </div>

              <div className="flex items-start space-x-3 bg-white p-3 rounded-lg border border-slate-200">
                <Fuel className="w-5 h-5 text-amber-600 mt-0.5" />
                <div>
                  <div className="text-[11px] font-bold text-slate-400 uppercase">Approved Max Fuel</div>
                  <div className="text-lg font-bold text-emerald-700">{ticketData.approved_litres} Litres</div>
                  <div className="text-xs text-slate-500">Fuel Type: {ticketData.fuel_type}</div>
                </div>
              </div>

              <div className="flex items-start space-x-3 bg-white p-3 rounded-lg border border-slate-200">
                <Clock className="w-5 h-5 text-slate-500 mt-0.5" />
                <div>
                  <div className="text-[11px] font-bold text-slate-400 uppercase">QR Token Validity</div>
                  <div className="text-xs font-bold text-slate-700">Expires 48h after approval</div>
                  <div className="text-xs font-mono text-slate-500">{ticketData.qr_expires_at_ist}</div>
                </div>
              </div>
            </div>

            {/* STEP 3 & 4: ENTER DIESEL LITRES & CONFIRM */}
            <form onSubmit={handleConfirmDispense} className="p-5 space-y-4">
              <div className="bg-amber-50/60 p-4 rounded-lg border border-amber-200 space-y-2">
                <label className="block text-xs font-bold text-[#541019] uppercase tracking-wider">
                  Step 3: Enter Actual Diesel Supplied (Litres)
                </label>
                <div className="relative">
                  <input
                    type="number"
                    step="0.01"
                    min="0.1"
                    max={ticketData.approved_litres}
                    value={dispensedLitres}
                    onChange={(e) => setDispensedLitres(e.target.value)}
                    required
                    className="w-full text-xl font-bold text-slate-900 px-3.5 py-2.5 border-2 border-amber-300 rounded-lg focus:border-[#541019] focus:outline-none"
                    placeholder={`Max ${ticketData.approved_litres}`}
                  />
                  <div className="absolute inset-y-0 right-0 pr-4 flex items-center pointer-events-none text-slate-500 font-bold">
                    Litres
                  </div>
                </div>
                <div className="flex items-center justify-between text-xs text-slate-600 pt-0.5">
                  <span>Approved ceiling: <strong>{ticketData.approved_litres} L</strong></span>
                  <span className="text-[#541019] font-medium">* Actual cannot exceed approved limit</span>
                </div>
              </div>

              {/* Confirm / Cancel Button Row */}
              <div className="flex items-center justify-end space-x-3 pt-2">
                <button
                  type="button"
                  onClick={handleResetForNext}
                  className="px-4 py-2 text-xs font-semibold text-slate-600 hover:text-slate-800 transition"
                >
                  Cancel / Re-Scan
                </button>
                <button
                  type="submit"
                  disabled={confirming || !dispensedLitres || parseFloat(dispensedLitres) <= 0 || parseFloat(dispensedLitres) > ticketData.approved_litres}
                  className="bg-[#541019] hover:bg-[#6b1823] disabled:opacity-50 text-white px-6 py-2.5 rounded-lg text-sm font-bold shadow-md flex items-center space-x-2 transition"
                >
                  {confirming ? (
                    <>
                      <RefreshCw className="w-4 h-4 animate-spin" />
                      <span>Recording...</span>
                    </>
                  ) : (
                    <>
                      <CheckCircle2 className="w-4 h-4" />
                      <span>Step 4: Confirm Diesel Dispensed</span>
                    </>
                  )}
                </button>
              </div>
            </form>
          </div>
        )}

        {/* STATION FULFILLMENT HISTORY TABLE */}
        <div className="bg-white rounded-xl shadow-sm border border-slate-200 overflow-hidden">
          <div className="bg-slate-50 border-b border-slate-200 px-5 py-3.5 flex items-center justify-between">
            <h3 className="text-xs font-bold text-slate-700 uppercase tracking-wide">
              Recent Station Dispensing History
            </h3>
            <button
              onClick={fetchHistory}
              className="text-xs text-slate-500 hover:text-slate-800 flex items-center space-x-1"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${loadingHistory ? 'animate-spin' : ''}`} />
              <span>Refresh</span>
            </button>
          </div>

          <div className="overflow-x-auto">
            {history.length === 0 ? (
              <div className="p-8 text-center text-xs text-slate-400">
                No recent fueling records confirmed by this station account yet.
              </div>
            ) : (
              <table className="w-full text-xs text-left">
                <thead className="bg-slate-100 text-slate-600 font-semibold border-b border-slate-200">
                  <tr>
                    <th className="py-2.5 px-4">Ticket #</th>
                    <th className="py-2.5 px-4">Bus</th>
                    <th className="py-2.5 px-4">Driver</th>
                    <th className="py-2.5 px-4 text-right">Dispensed (L)</th>
                    <th className="py-2.5 px-4">Timestamp (IST)</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {history.map((h) => (
                    <tr key={h.id} className="hover:bg-slate-50/70">
                      <td className="py-2.5 px-4 font-mono font-bold text-slate-800">{h.ticket_number}</td>
                      <td className="py-2.5 px-4">{h.bus_number}</td>
                      <td className="py-2.5 px-4 text-slate-600">{h.driver_name}</td>
                      <td className="py-2.5 px-4 text-right font-bold text-emerald-700">{h.dispensed_litres} L</td>
                      <td className="py-2.5 px-4 font-mono text-slate-500">{h.dispensed_at_ist}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
        </div>

      </main>
    </div>
  );
}
