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
  X
} from 'lucide-react';

const Sidebar = ({ isOpen, onClose }) => {
  const { user, logout } = useAuth();
  const isAdmin = user?.role === 'ADMIN';
  const isVC = user?.role === 'VC';
  const isDriver = user?.role === 'DRIVER';

  const sections = isDriver
    ? [
        {
          title: 'DRIVER OPERATIONS',
          items: [
            { to: '/', label: 'Driver Dashboard', icon: LayoutDashboard, show: true },
            { to: '/bill-review', label: 'Bill Review', icon: ClipboardList, show: true },
            { to: '/my-bills', label: 'My Submitted Fuel Bills', icon: Fuel, show: true },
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
            { to: '/requests', label: 'Fuel Requests', icon: Fuel, show: true },
            { to: '/drivers', label: 'Driver Bills', icon: Users, show: isAdmin || isVC },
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
            { to: '/analytics', label: 'Analytics & Reports', icon: BarChart3, show: isAdmin || isVC },
            { to: '/audit', label: 'Audit Trail', icon: ClipboardList, show: isAdmin },
          ]
        }
      ];

  const renderNavContent = () => (
    <>
      <div className="space-y-5 overflow-y-auto flex-1 pr-1">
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

      {/* Menubar Bottom: Sign Out Button */}
      <div className="pt-3 border-t border-[#4a0d16] space-y-2 mt-4 shrink-0">
        <button
          onClick={() => {
            if (onClose) onClose();
            logout();
          }}
          className="w-full flex items-center justify-center gap-2 px-3 py-2.5 rounded-lg text-xs font-bold text-rose-100 hover:text-white bg-[#541019] hover:bg-[#68131f] border border-white/10 transition-all shadow-sm active:scale-[0.98]"
          title="Sign Out"
        >
          <LogOut className="w-3.5 h-3.5 text-[#d8b15a]" />
          <span>Sign Out</span>
        </button>

        <div className="text-[10px] text-rose-200/50 px-1 text-center">
          GM University Transport • v2.0
        </div>
      </div>
    </>
  );

  return (
    <>
      {/* Desktop Sidebar (Static on large screens) */}
      <aside className="hidden lg:flex w-64 bg-[#380a10] text-rose-100 h-full p-4 flex-col justify-between shrink-0 border-r border-[#26050a] shadow-inner overflow-hidden">
        {renderNavContent()}
      </aside>

      {/* Mobile Off-Canvas Drawer Backdrop */}
      {isOpen && (
        <div 
          onClick={onClose}
          className="fixed inset-0 bg-slate-900/60 backdrop-blur-xs z-50 lg:hidden transition-opacity"
          aria-hidden="true"
        />
      )}

      {/* Mobile Off-Canvas Drawer Menu */}
      <div 
        className={`fixed inset-y-0 left-0 z-50 w-72 max-w-[85vw] bg-[#380a10] text-rose-100 flex flex-col justify-between p-4 shadow-2xl transition-transform duration-300 ease-in-out lg:hidden ${
          isOpen ? 'translate-x-0' : '-translate-x-full'
        }`}
      >
        {/* Mobile Drawer Top Header with Close Button */}
        <div className="flex items-center justify-between pb-3 mb-2 border-b border-[#4a0d16]">
          <div className="flex items-center gap-2">
            <div className="w-7 h-7 rounded-lg bg-[#d8b15a] flex items-center justify-center shadow">
              <Fuel className="w-4 h-4 text-[#541019]" />
            </div>
            <span className="font-serif font-bold text-sm text-[#f6d782] tracking-wide uppercase">
              Navigation Menu
            </span>
          </div>
          <button
            onClick={onClose}
            className="p-1.5 rounded-lg text-rose-200 hover:text-white hover:bg-[#541019] transition"
            aria-label="Close menu"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {renderNavContent()}
      </div>
    </>
  );
};

export default Sidebar;
