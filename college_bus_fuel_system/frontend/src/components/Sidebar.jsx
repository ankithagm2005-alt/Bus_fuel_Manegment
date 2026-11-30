import React from 'react';
import { NavLink } from 'react-router-dom';
import { useAuth } from '../context/AuthContext';
import { 
  LayoutDashboard, 
  Fuel, 
  Bus, 
  Users, 
  UserCheck, 
  BarChart3, 
  ClipboardList, 
  LogOut,
  PlusCircle,
  X,
  Ticket
} from 'lucide-react';

const Sidebar = ({ isOpen, onClose }) => {
  const { user, logout } = useAuth();
  const isAdmin = user?.role === 'ADMIN';
  const isDriver = user?.role === 'DRIVER';

  const sections = isDriver
    ? [
        {
          title: 'DRIVER OPERATIONS',
          items: [
            { to: '/', label: 'Driver Dashboard', icon: LayoutDashboard, show: true },
            { to: '/raise-ticket', label: 'Raise Fuel Ticket', icon: Ticket, show: true },
            { to: '/submit-bill', label: 'Submit Fuel Bill', icon: PlusCircle, show: true },
            { to: '/my-bills', label: 'Fuel Receipts', icon: Fuel, show: true },
          ]
        }
      ]
    : [
        {
          title: 'OVERVIEW',
          items: [
            { to: '/', label: 'Dashboard', icon: LayoutDashboard, show: true },
          ]
        },
        {
          title: 'FUEL MANAGEMENT',
          items: [
            { to: '/tickets', label: 'Fuel Tickets', icon: Ticket, show: isAdmin },
            { to: '/requests', label: 'Fuel Requests', icon: Fuel, show: isAdmin },
            { to: '/drivers', label: 'Driver Bills', icon: Users, show: isAdmin },
          ]
        },
        {
          title: 'FLEET & ACCOUNTS',
          items: [
            { to: '/fleet', label: 'Fleet Management', icon: Bus, show: isAdmin },
            { to: '/users', label: 'User Accounts', icon: UserCheck, show: isAdmin },
          ]
        },
        {
          title: 'ANALYTICS & COMPLIANCE',
          items: [
            { to: '/analytics', label: 'Analytics & Reports', icon: BarChart3, show: isAdmin },
            { to: '/audit', label: 'Audit Trail', icon: ClipboardList, show: isAdmin },
          ]
        }
      ];

  const renderNavContent = () => (
    <>
      <div className="space-y-5 overflow-y-auto no-scrollbar flex-1 pr-1">
        {sections.map((section) => {
          const visibleItems = section.items.filter(item => item.show);
          if (visibleItems.length === 0) return null;

          return (
            <div key={section.title}>
              <p className="px-3 text-[10px] font-bold text-[#d8b15a] uppercase tracking-widest mb-1.5 opacity-90">
                {section.title}
              </p>
              <nav className="space-y-1">
                {visibleItems.map((item) => {
                  const Icon = item.icon;
                  return (
                    <NavLink
                      key={item.to}
                      to={item.to}
                      end={item.to === '/'}
                      onClick={onClose}
                      className={({ isActive }) =>
                        `flex items-center gap-3 px-3 py-2.5 rounded-lg text-xs font-semibold transition-all ${
                          isActive
                            ? 'bg-[#541019] text-[#f6d782] shadow-sm border-l-4 border-[#d8b15a] ring-1 ring-[#d8b15a]/20 translate-x-0.5'
                            : 'text-rose-100/75 hover:bg-[#4a0d16] hover:text-white'
                        }`
                      }
                    >
                      <Icon className="w-4 h-4 shrink-0 text-[#d8b15a]" />
                      <span>{item.label}</span>
                    </NavLink>
                  );
                })}
              </nav>
            </div>
          );
        })}
      </div>

      <div className="pt-4 border-t border-rose-900/40 mt-auto">
        <button
          onClick={logout}
          className="w-full flex items-center gap-3 px-3 py-2 rounded-lg text-xs font-semibold text-rose-200/80 hover:bg-[#4a0d16] hover:text-white transition"
        >
          <LogOut className="w-4 h-4 text-rose-300" />
          <span>Sign Out</span>
        </button>
      </div>
    </>
  );

  return (
    <>
      {isOpen && (
        <div
          className="fixed inset-0 bg-slate-900/60 z-40 md:hidden backdrop-blur-xs"
          onClick={onClose}
        />
      )}

      {/* Desktop Persistent Sidebar */}
      <aside className="w-64 bg-[#390b11] border-r border-rose-950/40 p-4 hidden md:flex flex-col shrink-0 text-white">
        {renderNavContent()}
      </aside>

      {/* Mobile Off-canvas Drawer */}
      <aside
        className={`fixed inset-y-0 left-0 w-72 max-w-[85vw] bg-[#390b11] z-50 p-4 flex flex-col transition-transform duration-200 ease-in-out md:hidden shadow-2xl text-white ${
          isOpen ? 'translate-x-0' : '-translate-x-full'
        }`}
      >
        <div className="flex items-center justify-between pb-3 border-b border-rose-900/40 mb-3">
          <span className="text-xs font-bold text-[#f6d782] tracking-wider uppercase">Menu</span>
          <button
            onClick={onClose}
            className="p-1 rounded-lg text-rose-200 hover:text-white hover:bg-rose-900/40"
          >
            <X className="w-5 h-5" />
          </button>
        </div>
        {renderNavContent()}
      </aside>
    </>
  );
};

export default Sidebar;
