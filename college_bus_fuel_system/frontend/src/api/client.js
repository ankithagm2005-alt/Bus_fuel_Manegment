import axios from 'axios';

// Detect whether running in Capacitor or native Android WebView
export const isNativePlatform = () => {
  return typeof window !== 'undefined' && (
    Boolean(window.Capacitor?.isNativePlatform?.()) ||
    window.location.protocol === 'capacitor:' ||
    window.location.protocol === 'ionic:' ||
    window.location.protocol === 'file:' ||
    (window.location.hostname === 'localhost' && !window.location.port)
  );
};

export const getDefaultServerUrl = () => {
  return 'http://10.241.90.105:5000';
};

export const getServerUrl = () => {
  if (typeof window === 'undefined') return '';
  const stored = localStorage.getItem('gmu_server_url');
  if (stored) {
    if (stored.includes('trycloudflare') || stored.includes('172.21.') || stored.includes('192.168.')) {
      const updated = 'http://10.241.90.105:5000';
      localStorage.setItem('gmu_server_url', updated);
      return updated;
    }
    return stored.replace(/\/$/, '');
  }
  if (isNativePlatform()) {
    return getDefaultServerUrl();
  }
  return '';
};

export const setServerUrl = (url) => {
  if (!url || !url.trim()) {
    localStorage.removeItem('gmu_server_url');
  } else {
    localStorage.setItem('gmu_server_url', url.trim().replace(/\/$/, ''));
  }
};

export const getBaseUrl = () => {
  const server = getServerUrl();
  return server ? `${server}/api` : '/api';
};

const api = axios.create({
  baseURL: getBaseUrl(),
  timeout: 20000,
  headers: {
    'Content-Type': 'application/json',
  },
});

api.interceptors.request.use(
  (config) => {
    config.baseURL = getBaseUrl();
    const token = localStorage.getItem('college_fuel_token');
    if (token) {
      config.headers.Authorization = `Bearer ${token}`;
    }
    return config;
  },
  (error) => Promise.reject(error)
);

api.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error.response && error.response.status === 401) {
      const url = error.config ? error.config.url : '';
      if (!url.includes('/auth/login') && !url.includes('/auth/setup-status')) {
        localStorage.removeItem('college_fuel_token');
        localStorage.removeItem('college_fuel_user');
        if (window.location.pathname !== '/login' && window.location.pathname !== '/initial-setup') {
          window.location.href = '/login';
        }
      }
    }
    return Promise.reject(error);
  }
);

export default api;
