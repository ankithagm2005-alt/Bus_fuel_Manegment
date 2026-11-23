import React from 'react';
import { useAuth } from '../context/AuthContext';
import { Fuel, Menu, X, User } from 'lucide-react';

const Navbar = ({ onToggleSidebar, sidebarOpen }) => {
  const { user } = useAuth();
  const isDriver = user?.role === 'DRIVER';

  return (
    <header className="sticky top-0 z-40 shadow-md">
      {/* Main GM University Deep Maroon Header */}
      <div className="bg-[#541019] text-white border-b border-[#3d0910]">
        <div className="w-full px-4 sm:px-6 lg:px-8 h-16 flex items-center justify-between">
          <div className="flex items-center gap-2.5 sm:gap-3.5">
            {/* Mobile Hamburger Menu Toggle Button */}
            <button
              onClick={onToggleSidebar}
              className="lg:hidden p-2 rounded-lg text-[#f6d782] hover:bg-[#3d0910] hover:text-white transition focus:outline-none focus:ring-2 focus:ring-[#d8b15a]"
              aria-label="Toggle Navigation Drawer"
            >
              {sidebarOpen ? <X className="w-6 h-6" /> : <Menu className="w-6 h-6" />}
            </button>

            {/* Official GM University Crest & Branding */}
            <div className="flex items-center gap-2.5 sm:gap-3">
              <img
                src="/gmu_emblem.png"
                alt="GM University Crest"
                className="h-10 sm:h-12 w-auto object-contain shrink-0 drop-shadow-sm"
              />
              <div className="flex flex-col justify-center">
                <div className="flex items-center gap-2">
                  <h1 className="font-extrabold text-[#f6d782] text-base sm:text-lg tracking-wider font-serif uppercase leading-tight drop-shadow-sm truncate">
                    GM University
                  </h1>
                  <span className="hidden sm:inline-block text-[9px] bg-[#d8b15a]/20 text-[#f6d782] px-2 py-0.5 rounded font-bold tracking-widest uppercase border border-[#d8b15a]/30 shrink-0">
                    {isDriver ? 'Driver Portal' : 'Fleet Portal'}
                  </span>
                </div>
                <span className="text-[10px] sm:text-[11px] text-[#f6d782]/80 italic font-serif tracking-wider leading-tight">
                  Innovating Minds
                </span>
              </div>
            </div>
          </div>



          {/* Right User Status Badge */}
          <div className="flex items-center gap-2">
            {user && (
              <div className="flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-[#3d0910]/70 border border-[#d8b15a]/30 text-xs text-[#f6d782]">
                <User className="w-3.5 h-3.5 text-[#d8b15a]" />
                <span className="font-semibold max-w-[120px] truncate">{user.full_name || user.username}</span>
                <span className="text-[10px] bg-[#d8b15a] text-[#541019] px-1.5 py-0.2 rounded font-bold uppercase">
                  {user.role}
                </span>
              </div>
            )}
          </div>
        </div>
      </div>
    </header>
  );
};

export default Navbar;
