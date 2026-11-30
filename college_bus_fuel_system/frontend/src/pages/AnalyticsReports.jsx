import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { useAuth } from '../context/AuthContext';
import { formatDateIST } from '../utils/dateUtils';
import { 
  BarChart, 
  Bar, 
  XAxis, 
  YAxis, 
  CartesianGrid, 
  Tooltip, 
  Legend, 
  ResponsiveContainer 
} from 'recharts';
import { 
  FileText, 
  Bus, 
  RefreshCw, 
  TrendingUp, 
  Fuel, 
  IndianRupee,
  Calendar,
  Gauge,
  ChevronLeft,
  ChevronRight,
  Download
} from 'lucide-react';

const AnalyticsReports = () => {
  const { token } = useAuth();
  const [period, setPeriod] = useState('monthly'); // 'weekly', 'monthly', 'yearly', 'custom'
  const [offset, setOffset] = useState(0);
  const [customStartDate, setCustomStartDate] = useState('');
  const [customEndDate, setCustomEndDate] = useState('');
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [downloadingPdf, setDownloadingPdf] = useState(false);

  const fetchAnalytics = async (selectedPeriod = period, selectedOffset = offset) => {
    setLoading(true);
    try {
      const params = selectedPeriod === 'custom' && customStartDate && customEndDate
        ? { period: 'monthly', start_date: customStartDate, end_date: customEndDate }
        : { period: selectedPeriod, offset: selectedOffset };
      const res = await api.get('/analytics/periodic-report', { params });
      setData(res.data);
    } catch (err) {
      console.error('Failed to load periodic analytics:', err);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (period !== 'custom' || (customStartDate && customEndDate)) {
      fetchAnalytics(period, offset);
    }
  }, [period, offset, customStartDate, customEndDate]);

  const handlePeriodChange = (newPeriod) => {
    setPeriod(newPeriod);
    setOffset(0);
  };

  const downloadPdf = async () => {
    setDownloadingPdf(true);
    try {
      const params = period === 'custom' && customStartDate && customEndDate
        ? { start_date: customStartDate, end_date: customEndDate }
        : { period, offset };
      const response = await api.get('/reports/fuel-pdf', {
        params,
        responseType: 'blob'
      });
      const blob = new Blob([response.data], { type: 'application/pdf' });
      const url = window.URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      const formattedPeriod = period.charAt(0).toUpperCase() + period.slice(1);
      const timestamp = formatDateIST(new Date());
      link.setAttribute('download', `GMU_Fuel_Report_${formattedPeriod}_${timestamp}.pdf`);
      document.body.appendChild(link);
      link.click();
      link.parentNode.removeChild(link);
      window.URL.revokeObjectURL(url);
    } catch (err) {
      console.error('Failed to download PDF report:', err);
      const queryParams = period === 'custom' && customStartDate && customEndDate
        ? `start_date=${encodeURIComponent(customStartDate)}&end_date=${encodeURIComponent(customEndDate)}`
        : `period=${encodeURIComponent(period)}&offset=${encodeURIComponent(offset)}`;
      const fallbackUrl = `/api/reports/fuel-pdf?token=${encodeURIComponent(token)}&${queryParams}`;
      window.open(fallbackUrl, '_blank');
    } finally {
      setDownloadingPdf(false);
    }
  };

  const summary = data?.summary || {};
  const rawTimeSeries = data?.time_series || [];
  const timeSeries = rawTimeSeries.map((item) => {
    const spendVal = Number(
      item.spend !== undefined && item.spend !== null
        ? item.spend
        : item.total_cost !== undefined && item.total_cost !== null
        ? item.total_cost
        : item.approved_cost || 0
    );
    const litresVal = Number(
      item.litres !== undefined && item.litres !== null
        ? item.litres
        : item.fuel_litres !== undefined && item.fuel_litres !== null
        ? item.fuel_litres
        : item.approved_litres || 0
    );
    return {
      ...item,
      spend: spendVal,
      litres: litresVal,
      total_cost: spendVal,
      fuel_litres: litresVal,
      displayLabel: item.short_label || item.label || item.date
    };
  });
  const busBreakdown = data?.bus_wise || [];

  return (
    <div className="space-y-4 sm:space-y-6 max-w-7xl mx-auto">
      {/* Header and Controls */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pb-1">
        <div>
          <h2 className="text-lg sm:text-xl md:text-2xl font-bold text-slate-900 font-serif">
            Analytics & Fuel Reports
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Fuel consumption trends, institutional expenditure, and bus fleet performance
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2 self-start sm:self-auto w-full sm:w-auto">
          <button
            onClick={() => fetchAnalytics(period)}
            disabled={loading}
            className="p-2 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition disabled:opacity-50"
            title="Refresh Data"
          >
            <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
          </button>
          <button
            onClick={downloadPdf}
            disabled={downloadingPdf}
            className="flex-1 sm:flex-initial flex items-center justify-center gap-2 px-3.5 py-2 rounded-lg bg-[#541019] hover:bg-[#68131f] text-white text-xs font-bold shadow-sm transition disabled:opacity-60 active:scale-[0.98]"
            title={`Download ${period.charAt(0).toUpperCase() + period.slice(1)} PDF Report`}
          >
            {downloadingPdf ? (
              <RefreshCw className="w-4 h-4 text-[#f6d782] animate-spin" />
            ) : (
              <FileText className="w-4 h-4 text-[#f6d782]" />
            )}
            <span>{downloadingPdf ? 'Generating PDF...' : 'Download PDF Report'}</span>
          </button>
        </div>
      </div>

      {/* Period Selector Tabs: Week / Month / Year & Period Navigation */}
      <div className="bg-white rounded-xl border border-slate-200 p-2.5 sm:p-3 shadow-sm flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2.5">
        <div className="flex items-center bg-slate-100 p-1 rounded-lg w-full sm:w-auto">
          {[
            { id: 'weekly', label: 'Weekly' },
            { id: 'monthly', label: 'Monthly' },
            { id: 'yearly', label: 'Yearly' },
            { id: 'custom', label: 'Custom Range' }
          ].map((tab) => (
            <button
              key={tab.id}
              onClick={() => handlePeriodChange(tab.id)}
              className={`flex-1 sm:flex-initial px-3 sm:px-4 py-1.5 rounded-md text-xs font-bold transition-all text-center ${
                period === tab.id
                  ? 'bg-[#541019] text-[#f6d782] shadow-sm'
                  : 'text-slate-600 hover:text-slate-900 hover:bg-slate-200/60'
              }`}
            >
              {tab.label}
            </button>
          ))}
        </div>

        {period === 'custom' ? (
          <div className="flex items-center gap-2 flex-wrap">
            <div className="flex items-center gap-1 text-xs">
              <span className="font-semibold text-slate-600">From:</span>
              <input
                type="date"
                value={customStartDate}
                onChange={(e) => setCustomStartDate(e.target.value)}
                className="px-2 py-1 border border-slate-300 rounded-md text-xs bg-white text-slate-800 focus:outline-none focus:ring-1 focus:ring-[#541019]"
              />
            </div>
            <div className="flex items-center gap-1 text-xs">
              <span className="font-semibold text-slate-600">To:</span>
              <input
                type="date"
                value={customEndDate}
                onChange={(e) => setCustomEndDate(e.target.value)}
                className="px-2 py-1 border border-slate-300 rounded-md text-xs bg-white text-slate-800 focus:outline-none focus:ring-1 focus:ring-[#541019]"
              />
            </div>
          </div>
        ) : (
          <div className="flex items-center gap-1.5 self-start sm:self-auto flex-wrap">
            <button
              onClick={() => setOffset(prev => prev - 1)}
              className="p-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition flex items-center justify-center min-h-[34px] min-w-[34px]"
              title="Previous Period"
            >
              <ChevronLeft className="w-4 h-4" />
            </button>

            <div className="flex items-center gap-2 px-3 py-1.5 rounded-lg bg-[#fdf2f4] border border-[#fad0d6] text-[#541019] text-xs font-bold truncate max-w-full min-h-[34px]">
              <Calendar className="w-3.5 h-3.5 text-[#68131f] shrink-0" />
              <span className="truncate">{data?.range_label || 'Loading date range...'}</span>
            </div>

            <button
              onClick={() => setOffset(prev => prev + 1)}
              className="p-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 text-xs font-semibold shadow-sm transition flex items-center justify-center min-h-[34px] min-w-[34px]"
              title="Next Period"
            >
              <ChevronRight className="w-4 h-4" />
            </button>

            {offset !== 0 && (
              <button
                onClick={() => setOffset(0)}
                className="px-2.5 py-1 rounded-lg text-[11px] font-bold bg-slate-100 hover:bg-slate-200 text-slate-700 transition min-h-[34px]"
                title="Return to Current Anchor Period"
              >
                Reset
              </button>
            )}
          </div>
        )}
      </div>

      {/* 4 Summary Metric Cards */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-2.5 sm:gap-4">
        {/* Total Spend */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Total Spend</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-[#fdf2f4] text-[#541019] flex items-center justify-center">
              <IndianRupee className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-slate-900 font-mono truncate">
            ₹{Number(summary.total_expenditure || summary.total_spend_all || 0).toLocaleString('en-IN', { maximumFractionDigits: 0 })}
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Approved fuel spend</p>
        </div>

        {/* Total Volume */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Fuel Issued</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-emerald-50 text-emerald-700 flex items-center justify-center">
              <Fuel className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-slate-900 font-mono truncate">
            {Number(summary.total_fuel_issued || summary.total_fuel_consumption || 0).toLocaleString('en-IN', { maximumFractionDigits: 1 })} L
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Total volume consumed</p>
        </div>

        {/* Buses Served */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Buses Served</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-blue-50 text-blue-700 flex items-center justify-center">
              <Bus className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-slate-900 font-mono">
            {summary.buses_served || 0} Buses
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">{summary.total_requests || 0} fill-up logs</p>
        </div>

        {/* Average Rate */}
        <div className="bg-white p-3.5 sm:p-4 rounded-xl border border-slate-200 shadow-sm">
          <div className="flex items-center justify-between text-slate-500 mb-1">
            <span className="text-[10px] sm:text-[11px] font-bold uppercase tracking-wider">Average Rate</span>
            <div className="w-7 h-7 sm:w-8 sm:h-8 rounded-lg bg-amber-50 text-amber-700 flex items-center justify-center">
              <TrendingUp className="w-3.5 h-3.5 sm:w-4 sm:h-4" />
            </div>
          </div>
          <div className="text-lg sm:text-xl font-extrabold text-slate-900 font-mono truncate">
            ₹{Number(summary.average_rate || 0).toFixed(2)} / L
          </div>
          <p className="text-[10px] sm:text-[11px] text-slate-400 mt-0.5 truncate">Average Diesel price</p>
        </div>
      </div>

      {/* Side-by-Side Responsive Charts */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 sm:gap-6">
        {/* Chart 1: Expenditure Trend */}
        <div className="bg-white rounded-xl border border-slate-200 p-4 sm:p-5 shadow-sm space-y-3 min-w-0 overflow-hidden">
          <div className="flex items-center justify-between">
            <h3 className="font-bold text-xs sm:text-sm text-slate-800 flex items-center gap-2">
              <span className="w-2.5 h-2.5 rounded-full bg-[#541019]"></span>
              <span>Expenditure Distribution (₹)</span>
            </h3>
            <span className="text-[11px] font-mono text-slate-400 uppercase">
              {period} Trend
            </span>
          </div>

          <div className="h-56 sm:h-64 w-full min-w-0">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={timeSeries} margin={{ top: 15, right: 15, left: 0, bottom: 5 }}>
                <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#f1f5f9" />
                <XAxis 
                  dataKey="displayLabel" 
                  tick={{ fontSize: 10, fill: '#64748b' }} 
                  axisLine={{ stroke: '#e2e8f0' }} 
                  tickLine={false} 
                />
                <YAxis 
                  tick={{ fontSize: 10, fill: '#64748b' }} 
                  axisLine={false} 
                  tickLine={false}
                  tickFormatter={(val) => val >= 1000 ? `₹${(val / 1000).toFixed(0)}k` : `₹${val}`}
                  width={45}
                />
                <Tooltip
                  labelFormatter={(label, payload) => {
                    if (payload && payload.length > 0 && payload[0].payload) {
                      return payload[0].payload.label || label;
                    }
                    return label;
                  }}
                  formatter={(val) => [`₹${Number(val).toLocaleString('en-IN')}`, 'Expenditure']}
                  contentStyle={{ backgroundColor: '#ffffff', borderRadius: '8px', border: '1px solid #e2e8f0', fontSize: '11px', boxShadow: '0 4px 6px -1px rgb(0 0 0 / 0.1)' }}
                />
                <Bar 
                  dataKey="spend" 
                  fill="#541019" 
                  radius={[4, 4, 0, 0]} 
                  name="Spend (₹)" 
                  minPointSize={4}
                />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>

        {/* Chart 2: Volume Trend */}
        <div className="bg-white rounded-xl border border-slate-200 p-4 sm:p-5 shadow-sm space-y-3 min-w-0 overflow-hidden">
          <div className="flex items-center justify-between">
            <h3 className="font-bold text-xs sm:text-sm text-slate-800 flex items-center gap-2">
              <span className="w-2.5 h-2.5 rounded-full bg-emerald-600"></span>
              <span>Volume Dispensed (Litres)</span>
            </h3>
            <span className="text-[11px] font-mono text-slate-400 uppercase">
              {period} Trend
            </span>
          </div>

          <div className="h-56 sm:h-64 w-full min-w-0">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={timeSeries} margin={{ top: 15, right: 15, left: 0, bottom: 5 }}>
                <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#f1f5f9" />
                <XAxis 
                  dataKey="displayLabel" 
                  tick={{ fontSize: 10, fill: '#64748b' }} 
                  axisLine={{ stroke: '#e2e8f0' }} 
                  tickLine={false} 
                />
                <YAxis 
                  tick={{ fontSize: 10, fill: '#64748b' }} 
                  axisLine={false} 
                  tickLine={false}
                  tickFormatter={(val) => `${val}L`}
                  width={40}
                />
                <Tooltip
                  labelFormatter={(label, payload) => {
                    if (payload && payload.length > 0 && payload[0].payload) {
                      return payload[0].payload.label || label;
                    }
                    return label;
                  }}
                  formatter={(val) => [`${Number(val).toFixed(1)} L`, 'Fuel Volume']}
                  contentStyle={{ backgroundColor: '#ffffff', borderRadius: '8px', border: '1px solid #e2e8f0', fontSize: '11px', boxShadow: '0 4px 6px -1px rgb(0 0 0 / 0.1)' }}
                />
                <Bar 
                  dataKey="litres" 
                  fill="#059669" 
                  radius={[4, 4, 0, 0]} 
                  name="Litres (L)" 
                  minPointSize={4}
                />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>
      </div>

      {/* Bus-Wise Breakdown Table */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        <div className="p-3.5 sm:p-4 border-b border-slate-100 flex items-center justify-between">
          <h3 className="text-xs font-bold uppercase tracking-wider text-slate-700 flex items-center gap-2">
            <Bus className="w-4 h-4 text-[#541019]" />
            <span>Bus Fleet Consumption Breakdown</span>
          </h3>
          <span className="text-[11px] text-slate-400 font-mono">
            {busBreakdown.length} Active Buses
          </span>
        </div>

        {/* Mobile View for Bus Breakdown (< 768px) */}
        <div className="block md:hidden divide-y divide-slate-100">
          {busBreakdown.length === 0 ? (
            <div className="text-center py-8 text-xs text-slate-400">
              No fuel entries recorded during this period.
            </div>
          ) : (
            busBreakdown.map((bus) => (
              <div key={bus.bus_id} className="p-3.5 space-y-2">
                <div className="flex items-center justify-between">
                  <span className="font-bold text-slate-900 text-xs">{bus.bus_number}</span>
                  <span className="font-mono text-[10px] text-slate-500">{bus.registration_number}</span>
                </div>
                <div className="grid grid-cols-3 gap-2 bg-slate-50 p-2 rounded-lg border border-slate-100 text-center text-xs">
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Litres</span>
                    <span className="font-bold text-slate-900 font-mono">{Number(bus.total_litres || 0).toFixed(1)} L</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Spend</span>
                    <span className="font-bold text-[#541019] font-mono">₹{Number(bus.total_cost || bus.approved_cost || bus.total_spend || 0).toLocaleString('en-IN')}</span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Avg km/L</span>
                    <span className="font-bold text-emerald-800 font-mono">{bus.average_kmpl ? `${bus.average_kmpl}` : '—'}</span>
                  </div>
                </div>
              </div>
            ))
          )}
        </div>

        {/* Desktop Table (>= 768px) */}
        <div className="hidden md:block overflow-x-auto">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="bg-slate-50 border-b border-slate-200 text-slate-600 uppercase text-[11px] font-bold">
                <th className="py-3 px-4">Bus Label</th>
                <th className="py-3 px-4">Registration #</th>
                <th className="py-3 px-4">Model</th>
                <th className="py-3 px-4">Total Fuel</th>
                <th className="py-3 px-4">Total Spend</th>
                <th className="py-3 px-4">Logs Count</th>
                <th className="py-3 px-4 text-right">Avg Economy</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {busBreakdown.length === 0 ? (
                <tr>
                  <td colSpan="7" className="text-center py-8 text-slate-400">
                    No fuel entries recorded during this period.
                  </td>
                </tr>
              ) : (
                busBreakdown.map((bus) => (
                  <tr key={bus.bus_id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 font-bold text-slate-900">{bus.bus_number}</td>
                    <td className="py-3 px-4 font-mono text-slate-600">{bus.registration_number}</td>
                    <td className="py-3 px-4 text-slate-600">{bus.model_name || 'Heavy Bus'}</td>
                    <td className="py-3 px-4 font-bold font-mono text-slate-900">
                      {Number(bus.total_litres || 0).toLocaleString('en-IN', { maximumFractionDigits: 1 })} L
                    </td>
                    <td className="py-3 px-4 font-bold font-mono text-[#541019]">
                      ₹{Number(bus.total_cost || bus.approved_cost || bus.total_spend || 0).toLocaleString('en-IN', { minimumFractionDigits: 2 })}
                    </td>
                    <td className="py-3 px-4 font-mono text-slate-600">{bus.requests_count}</td>
                    <td className="py-3 px-4 text-right font-mono font-bold text-emerald-800">
                      {bus.average_kmpl ? `${bus.average_kmpl} km/L` : '—'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};

export default AnalyticsReports;
