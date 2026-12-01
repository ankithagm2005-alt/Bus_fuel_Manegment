// Lightweight browser helper for Html5Qrcode camera and image scanning
window.gmuQr = {
  _scanner: null,

  getCameras: async function () {
    if (typeof Html5Qrcode === "undefined") return JSON.stringify([]);
    try {
      const devs = await Html5Qrcode.getCameras();
      return JSON.stringify(devs || []);
    } catch (e) {
      return JSON.stringify([]);
    }
  },

  startCamera: async function (elementId, cameraId, onSuccess, onError) {
    await window.gmuQr.stopCamera();
    if (typeof Html5Qrcode === "undefined") {
      onError("QR scanner library not loaded.");
      return;
    }
    try {
      const scanner = new Html5Qrcode(elementId, {
        formatsToSupport: [Html5QrcodeSupportedFormats.QR_CODE],
        verbose: false
      });
      window.gmuQr._scanner = scanner;

      let target = cameraId;
      if (!target) {
        try {
          const list = await Html5Qrcode.getCameras();
          if (list && list.length > 0) {
            const back = list.find(c => /back|rear|environment/i.test(c.label));
            target = back ? back.id : list[0].id;
          } else {
            target = { facingMode: "environment" };
          }
        } catch (_) {
          target = { facingMode: "environment" };
        }
      }

      await scanner.start(
        target,
        { fps: 12, qrbox: { width: 220, height: 220 } },
        (decodedText) => {
          window.gmuQr.stopCamera();
          onSuccess(decodedText);
        },
        () => {}
      );
    } catch (err) {
      const msg = (err && (err.message || String(err))) || "Failed to start camera.";
      onError(msg);
    }
  },

  stopCamera: async function () {
    const s = window.gmuQr._scanner;
    if (s) {
      try {
        if (s.getState() === Html5QrcodeScannerState.SCANNING) {
          await s.stop();
        }
        s.clear();
      } catch (_) {}
      window.gmuQr._scanner = null;
    }
  },

  scanFileBytes: async function (uint8Array, filename) {
    if (typeof Html5Qrcode === "undefined") {
      throw new Error("QR scanner library not loaded.");
    }
    const blob = new Blob([uint8Array]);
    const file = new File([blob], filename || "qr.png");
    const scanner = new Html5Qrcode("qr-file-dummy", false);
    const decoded = await scanner.scanFile(file, false);
    scanner.clear();
    return decoded;
  }
};
