import React, { useState, useEffect } from 'react';
import api from '../api/client';
import { Bus as BusIcon, Plus, Edit2, CheckCircle, AlertCircle, RefreshCw, User, Gauge } from 'lucide-react';

const FleetManagement = () => {
  const [buses, setBuses] = useState([]);
  const [drivers, setDrivers] = useState([]);
  const [loading, setLoading] = useState(true);
  const [modalOpen, setModalOpen] = useState(false);
  const [editingBus, setEditingBus] = useState(null);
  const [errorMsg, setErrorMsg] = useState('');
  const [successMsg, setSuccessMsg] = useState('');

  const [formData, setFormData] = useState({
    bus_number: '',
    registration_number: '',
    model_name: '',
    fuel_tank_capacity: 150,
    fuel_type: 'DIESEL',
    current_odometer: 0,
    assigned_driver_id: '',
    status: 'ACTIVE',
    starting_point: '',
    ending_point: ''
  });

  const fetchData = async () => {
    setLoading(true);
    try {
      const [busRes, driverRes] = await Promise.all([
        api.get('/buses'),
        api.get('/users?role=DRIVER')
      ]);
      setBuses(busRes.data.buses || []);
      setDrivers(driverRes.data.users || []);
    } catch (err) {
      setErrorMsg('Failed to load fleet and driver data.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    fetchData();
  }, []);

  const openAddModal = () => {
    setEditingBus(null);
    setFormData({
      bus_number: '',
      registration_number: '',
      model_name: '',
      fuel_tank_capacity: 150,
      fuel_type: 'DIESEL',
      current_odometer: 0,
      assigned_driver_id: '',
      status: 'ACTIVE',
      starting_point: '',
      ending_point: ''
    });
    setModalOpen(true);
  };

  const openEditModal = (bus) => {
    setEditingBus(bus);
    setFormData({
      bus_number: bus.bus_number,
      registration_number: bus.registration_number,
      model_name: bus.model_name || '',
      fuel_tank_capacity: bus.fuel_tank_capacity,
      fuel_type: bus.fuel_type,
      current_odometer: bus.current_odometer,
      assigned_driver_id: bus.assigned_driver_id || '',
      status: bus.status,
      starting_point: bus.starting_point || '',
      ending_point: bus.ending_point || ''
    });
    setModalOpen(true);
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setErrorMsg('');
    try {
      const payload = {
        ...formData,
        fuel_tank_capacity: parseFloat(formData.fuel_tank_capacity),
        current_odometer: parseFloat(formData.current_odometer),
        assigned_driver_id: formData.assigned_driver_id ? parseInt(formData.assigned_driver_id) : null,
        starting_point: formData.starting_point?.trim() || null,
        ending_point: formData.ending_point?.trim() || null
      };

      if (editingBus) {
        await api.put(`/buses/${editingBus.id}`, payload);
        setSuccessMsg(`Bus ${formData.bus_number} updated successfully.`);
      } else {
        await api.post('/buses', payload);
        setSuccessMsg(`Bus ${formData.bus_number} registered successfully.`);
      }

      setModalOpen(false);
      fetchData();
    } catch (err) {
      setErrorMsg(err.response?.data?.error || 'Operation failed.');
    }
  };

  return (
    <div className="space-y-4 sm:space-y-5 max-w-7xl mx-auto">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 pb-1">
        <div>
          <h2 className="text-lg sm:text-xl md:text-2xl font-bold text-slate-900 font-serif">
            College Bus Fleet Inventory
          </h2>
          <p className="text-xs text-slate-500 mt-0.5">
            Configure buses, monitor fuel tank ratings, and manage permanent driver assignments
          </p>
        </div>
        <div className="flex items-center gap-2 self-start sm:self-auto w-full sm:w-auto">
          <button
            onClick={fetchData}
            disabled={loading}
            className="p-2 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 shadow-sm transition active:scale-[0.98]"
            title="Refresh Fleet"
          >
            <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin' : ''}`} />
          </button>
          <button
            onClick={openAddModal}
            className="flex-1 sm:flex-initial flex items-center justify-center gap-2 px-4 py-2 rounded-lg bg-[#541019] hover:bg-[#68131f] text-white text-xs font-bold shadow-sm transition active:scale-[0.98]"
          >
            <Plus className="w-4 h-4 text-[#d8b15a]" />
            <span>Add Vehicle</span>
          </button>
        </div>
      </div>

      {/* Notifications */}
      {errorMsg && (
        <div className="p-3 rounded-lg bg-rose-50 border border-rose-200 text-xs text-rose-700 flex items-center gap-2">
          <AlertCircle className="w-4 h-4 shrink-0" />
          <span>{errorMsg}</span>
        </div>
      )}
      {successMsg && (
        <div className="p-3 rounded-lg bg-emerald-50 border border-emerald-200 text-xs text-emerald-700 flex items-center gap-2">
          <CheckCircle className="w-4 h-4 shrink-0" />
          <span>{successMsg}</span>
        </div>
      )}

      {/* Fleet Register Container */}
      <div className="bg-white rounded-xl border border-slate-200 shadow-sm overflow-hidden">
        {/* Mobile View (< 768px) */}
        <div className="block md:hidden divide-y divide-slate-100">
          {loading ? (
            <div className="text-center py-10 text-xs text-slate-500">
              Loading bus fleet...
            </div>
          ) : buses.length === 0 ? (
            <div className="text-center py-10 text-xs text-slate-400 p-4">
              No buses configured. Tap "Add Vehicle" above.
            </div>
          ) : (
            buses.map((bus) => (
              <div key={bus.id} className="p-3.5 space-y-2.5 hover:bg-slate-50/70 transition">
                <div className="flex items-center justify-between gap-2">
                  <div className="flex items-center gap-2">
                    <div className="w-8 h-8 rounded-lg bg-[#541019]/10 text-[#541019] flex items-center justify-center">
                      <BusIcon className="w-4 h-4" />
                    </div>
                    <div>
                      <span className="font-bold text-slate-900 text-sm block">{bus.bus_number}</span>
                      <span className="text-[10px] text-slate-500 font-mono">{bus.registration_number}</span>
                    </div>
                  </div>

                  <div className="flex items-center gap-2">
                    <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                      bus.status === 'ACTIVE'
                        ? 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                        : 'bg-slate-100 text-slate-600'
                    }`}>
                      {bus.status}
                    </span>
                    <button
                      onClick={() => openEditModal(bus)}
                      className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-100 text-slate-600"
                      title="Edit Vehicle"
                    >
                      <Edit2 className="w-3.5 h-3.5" />
                    </button>
                  </div>
                </div>

                <div className="grid grid-cols-2 gap-2 text-xs bg-slate-50 p-2.5 rounded-lg border border-slate-100">
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Assigned Driver</span>
                    <span className="font-bold text-slate-800 block truncate">
                      {bus.assigned_driver_name || <span className="text-slate-400 italic font-normal">Unassigned</span>}
                    </span>
                  </div>
                  <div>
                    <span className="text-[10px] text-slate-400 block font-semibold">Tank / Fuel</span>
                    <span className="font-medium text-slate-700 block">
                      {bus.fuel_tank_capacity} L ({bus.fuel_type})
                    </span>
                  </div>
                </div>

                {(bus.starting_point || bus.ending_point) && (
                  <div className="text-[11px] text-slate-600 bg-slate-50 px-2.5 py-1.5 rounded-lg border border-slate-100 flex items-center gap-1.5">
                    <span className="font-semibold text-slate-500">Route:</span>
                    <span className="font-medium text-slate-800">{bus.starting_point || 'Start'}</span>
                    <span className="text-slate-400">&rarr;</span>
                    <span className="font-medium text-slate-800">{bus.ending_point || 'End'}</span>
                  </div>
                )}

                <div className="flex items-center justify-between text-xs text-slate-500 font-mono px-1">
                  <span className="flex items-center gap-1">
                    <Gauge className="w-3.5 h-3.5 text-slate-400" />
                    <span>Current Odometer:</span>
                  </span>
                  <span className="font-bold text-slate-900">
                    {bus.current_odometer.toLocaleString()} km
                  </span>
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
                <th className="py-3 px-4">Model & Fuel</th>
                <th className="py-3 px-4">Route</th>
                <th className="py-3 px-4">Tank Capacity</th>
                <th className="py-3 px-4">Odometer</th>
                <th className="py-3 px-4">Assigned Driver</th>
                <th className="py-3 px-4">Status</th>
                <th className="py-3 px-4 text-right">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {loading ? (
                <tr>
                  <td colSpan="9" className="text-center py-10 text-slate-500">
                    Loading bus fleet...
                  </td>
                </tr>
              ) : buses.length === 0 ? (
                <tr>
                  <td colSpan="9" className="text-center py-10 text-slate-400">
                    No buses configured in the college fleet yet. Click "Add Vehicle" above.
                  </td>
                </tr>
              ) : (
                buses.map((bus) => (
                  <tr key={bus.id} className="hover:bg-slate-50/70 transition">
                    <td className="py-3 px-4 font-bold text-slate-900">{bus.bus_number}</td>
                    <td className="py-3 px-4 font-mono font-semibold text-slate-700">
                      {bus.registration_number}
                    </td>
                    <td className="py-3 px-4">
                      <p className="font-medium text-slate-800">{bus.model_name || 'Standard Bus'}</p>
                      <p className="text-[10px] text-slate-500">{bus.fuel_type}</p>
                    </td>
                    <td className="py-3 px-4">
                      {bus.starting_point || bus.ending_point ? (
                        <div className="text-slate-800 font-medium text-xs">
                          <span>{bus.starting_point || 'Start'}</span>
                          <span className="text-slate-400 mx-1.5">&rarr;</span>
                          <span>{bus.ending_point || 'End'}</span>
                        </div>
                      ) : (
                        <span className="text-slate-400 italic">Not set</span>
                      )}
                    </td>
                    <td className="py-3 px-4 text-slate-700">{bus.fuel_tank_capacity} L</td>
                    <td className="py-3 px-4 font-mono font-semibold text-slate-900">
                      {bus.current_odometer.toLocaleString()} km
                    </td>
                    <td className="py-3 px-4">
                      {bus.assigned_driver_name ? (
                        <span className="font-semibold text-slate-800">{bus.assigned_driver_name}</span>
                      ) : (
                        <span className="text-slate-400 italic">Unassigned</span>
                      )}
                    </td>
                    <td className="py-3 px-4">
                      <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold ${
                        bus.status === 'ACTIVE'
                          ? 'bg-emerald-50 text-emerald-700 border border-emerald-200'
                          : 'bg-slate-100 text-slate-600'
                      }`}>
                        {bus.status}
                      </span>
                    </td>
                    <td className="py-3 px-4 text-right">
                      <button
                        onClick={() => openEditModal(bus)}
                        className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-100 text-slate-600 transition"
                        title="Edit Bus"
                      >
                        <Edit2 className="w-3.5 h-3.5" />
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Modal: Add/Edit Bus */}
      {modalOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-900/60 p-3 sm:p-4 backdrop-blur-xs">
          <div className="bg-white rounded-2xl max-w-md w-full p-5 sm:p-6 space-y-4 shadow-xl max-h-[90vh] overflow-y-auto">
            <h4 className="font-bold text-slate-900 text-base font-serif">
              {editingBus ? `Edit Bus: ${editingBus.bus_number}` : 'Register New College Bus'}
            </h4>

            <form onSubmit={handleSubmit} className="space-y-3 text-xs">
              <div>
                <label className="block font-semibold text-slate-700 mb-1">Bus Number / Label</label>
                <input
                  type="text"
                  required
                  placeholder="e.g., Bus #04"
                  value={formData.bus_number}
                  onChange={(e) => setFormData({ ...formData, bus_number: e.target.value })}
                  className="w-full px-3 py-2 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
                />
              </div>

              <div>
                <label className="block font-semibold text-slate-700 mb-1">Vehicle Registration Number</label>
                <input
                  type="text"
                  required
                  placeholder="e.g., KA-01-AB-1234"
                  value={formData.registration_number}
                  onChange={(e) => setFormData({ ...formData, registration_number: e.target.value.toUpperCase() })}
                  className="w-full px-3 py-2 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none font-mono"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="block font-semibold text-slate-700 mb-1">Tank Capacity (L)</label>
                  <input
                    type="number"
                    step="0.1"
                    required
                    value={formData.fuel_tank_capacity}
                    onChange={(e) => setFormData({ ...formData, fuel_tank_capacity: e.target.value })}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
                <div>
                  <label className="block font-semibold text-slate-700 mb-1">Current Odometer (km)</label>
                  <input
                    type="number"
                    step="0.1"
                    required
                    value={formData.current_odometer}
                    onChange={(e) => setFormData({ ...formData, current_odometer: e.target.value })}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
              </div>

              <div>
                <label className="block font-semibold text-slate-700 mb-1">Assign Regular Driver</label>
                <select
                  value={formData.assigned_driver_id}
                  onChange={(e) => setFormData({ ...formData, assigned_driver_id: e.target.value })}
                  className="w-full px-3 py-2 border border-slate-300 rounded-lg bg-white text-slate-800 focus:ring-2 focus:ring-[#541019] focus:outline-none"
                >
                  <option value="">No Driver Assigned (Unallocated)</option>
                  {drivers.map((d) => (
                    <option key={d.id} value={d.id}>
                      {d.full_name} ({d.username})
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label className="block font-semibold text-slate-700 mb-1">Vehicle Status</label>
                <select
                  value={formData.status}
                  onChange={(e) => setFormData({ ...formData, status: e.target.value })}
                  className="w-full px-3 py-2 border border-slate-300 rounded-lg bg-white text-slate-800 focus:ring-2 focus:ring-[#541019] focus:outline-none"
                >
                  <option value="ACTIVE">ACTIVE (In Service)</option>
                  <option value="MAINTENANCE">MAINTENANCE (Workshop)</option>
                  <option value="INACTIVE">INACTIVE (Decommissioned)</option>
                </select>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div>
                  <label className="block font-semibold text-slate-700 mb-1">Starting Point</label>
                  <input
                    type="text"
                    placeholder="e.g., Campus North Gate"
                    value={formData.starting_point}
                    onChange={(e) => setFormData({ ...formData, starting_point: e.target.value })}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
                <div>
                  <label className="block font-semibold text-slate-700 mb-1">Ending Point</label>
                  <input
                    type="text"
                    placeholder="e.g., City Central Depot"
                    value={formData.ending_point}
                    onChange={(e) => setFormData({ ...formData, ending_point: e.target.value })}
                    className="w-full px-3 py-2 border border-slate-300 rounded-lg focus:ring-2 focus:ring-[#541019] focus:outline-none"
                  />
                </div>
              </div>

              <div className="flex justify-end gap-2 pt-3 border-t border-slate-100">
                <button
                  type="button"
                  onClick={() => setModalOpen(false)}
                  className="px-4 py-2 border border-slate-300 rounded-lg hover:bg-slate-50 font-semibold text-slate-700"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="px-4 py-2 bg-[#541019] hover:bg-[#68131f] text-white rounded-lg font-bold shadow-sm"
                >
                  {editingBus ? 'Save Changes' : 'Register Vehicle'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

export default FleetManagement;
