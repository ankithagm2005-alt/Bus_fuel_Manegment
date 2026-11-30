import React from 'react';
import { useAuth } from '../context/AuthContext';
import { Menu, X, User } from 'lucide-react';

const Navbar = ({ onToggleSidebar, sidebarOpen }) => {
  const { user } = useAuth();
  const isDriver = user?.role === 'DRIVER';

  return (
    <header className="sticky top-0 z-40 shadow-md">
      {/* Main GM University Deep Maroon Header */}
      <div className="bg-[#541019] text-white border-b border-[#3d0910]">
        <div className="w-full px-2.5 sm:px-6 lg:px-8 h-16 flex items-center justify-between gap-2">
          {/* Left: Hamburger + Crest + University Branding */}
          <div className="flex items-center gap-1.5 sm:gap-3.5 min-w-0">
            {/* Mobile Hamburger Menu Toggle Button */}
            <button
              onClick={onToggleSidebar}
              className="lg:hidden p-1.5 sm:p-2 rounded-lg text-[#f6d782] hover:bg-[#3d0910] hover:text-white transition focus:outline-none focus:ring-2 focus:ring-[#d8b15a] shrink-0"
              aria-label="Toggle Navigation Drawer"
            >
              {sidebarOpen ? <X className="w-5 h-5 sm:w-6 sm:h-6" /> : <Menu className="w-5 h-5 sm:w-6 sm:h-6" />}
            </button>

            {/* Official GM University Crest & Branding */}
            <div className="flex items-center gap-1.5 sm:gap-3 min-w-0">
              <img
                src="/gmu_emblem.png"
                alt="GM University Crest"
                className="h-8 sm:h-12 w-auto object-contain shrink-0 drop-shadow-sm"
              />
              <div className="flex flex-col justify-center min-w-0">
                <div className="flex items-center gap-2">
                  <h1 className="font-extrabold text-[#f6d782] text-xs sm:text-lg tracking-wider font-serif uppercase leading-tight drop-shadow-sm truncate">
                    GM University
                  </h1>
                  <span className="hidden sm:inline-block text-[9px] bg-[#d8b15a]/20 text-[#f6d782] px-2 py-0.5 rounded font-bold tracking-widest uppercase border border-[#d8b15a]/30 shrink-0">
                    {isDriver ? 'Driver Portal' : 'Fleet Portal'}
                  </span>
                </div>
                <span className="text-[9px] sm:text-[11px] text-[#f6d782]/80 italic font-serif tracking-wider leading-tight truncate">
                  Innovating Minds
                </span>
              </div>
            </div>
          </div>

          {/* Right User Status Badge */}
          <div className="flex items-center shrink-0">
            {user && (
              <div className="flex items-center gap-1.5 sm:gap-2 px-2 sm:px-2.5 py-1 rounded-lg bg-[#3d0910]/70 border border-[#d8b15a]/30 text-[#f6d782]">
                <User className="w-3.5 h-3.5 text-[#d8b15a] shrink-0" />
                <div className="flex flex-col sm:flex-row sm:items-center items-end sm:gap-1.5 leading-tight">
                  <span className="font-semibold text-[11px] sm:text-xs max-w-[85px] sm:max-w-[140px] truncate text-right sm:text-left">
                    {user.full_name || user.username}
                  </span>
                  <span className="text-[8.5px] sm:text-[10px] bg-[#d8b15a] text-[#541019] px-1.5 py-0.5 rounded font-bold uppercase tracking-wider shrink-0 mt-0.5 sm:mt-0">
                    {user.role}
                  </span>
                </div>
              </div>
            )}
          </div>
        </div>
      </div>
    </header>
  );
};

export default Navbar;
