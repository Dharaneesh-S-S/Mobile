import React from 'react'
import {
  HeartPulse,
  Award,
  LayoutDashboard,
  BarChart3,
  Zap,
  Clock,
  Smartphone,
  Laptop,
} from 'lucide-react'
import { NavigationTab } from './BottomNavigation'

interface HeaderProps {
  title?: string
  subtitle?: string
  currentTab?: NavigationTab
  onSelectTab?: (tab: NavigationTab) => void
  phoneFrameMode?: boolean
  onToggleFrame?: () => void
  onOpenGoals?: () => void
  isScrolled?: boolean
}

export const Header: React.FC<HeaderProps> = ({
  title = 'Digital Wellbeing',
  subtitle = 'Live Phone Census',
  currentTab = 'dashboard',
  onSelectTab,
  phoneFrameMode = false,
  onToggleFrame,
  onOpenGoals,
  isScrolled = false,
}) => {
  const desktopTabs: { id: NavigationTab; label: string; icon: React.ElementType }[] = [
    { id: 'dashboard', label: 'Dashboard', icon: LayoutDashboard },
    { id: 'insights', label: 'Insights', icon: BarChart3 },
    { id: 'focus', label: 'Focus Mode', icon: Zap },
    { id: 'timers', label: 'App Timers', icon: Clock },
    { id: 'goals', label: 'Goals', icon: Award },
  ]

  return (
    <header
      className={`sticky top-0 z-30 transition-all duration-200 px-3 sm:px-4 ${
        isScrolled
          ? 'bg-[#030707]/90 backdrop-blur-xl shadow-sm border-b border-teal-500/15 py-2.5 sm:py-3'
          : 'bg-transparent py-3 sm:py-4'
      }`}
    >
      <div className="flex items-center justify-between gap-3">
        {/* Brand & Title */}
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 rounded-2xl bg-[#19E6C8] text-[#030707] shadow-[0_0_20px_rgba(25,230,200,0.4)] flex items-center justify-center shrink-0">
            <HeartPulse size={22} strokeWidth={2.4} />
          </div>
          <div>
            <h1
              className={`font-display font-extrabold tracking-tight text-white transition-all ${
                isScrolled ? 'text-lg' : 'text-xl sm:text-2xl'
              }`}
            >
              {title}
            </h1>
            {!isScrolled && (
              <p className="text-xs font-semibold text-[#19E6C8] flex items-center gap-1">
                <span className="w-1.5 h-1.5 rounded-full bg-[#19E6C8] shadow-[0_0_8px_rgba(25,230,200,0.8)] animate-pulse" />
                {subtitle}
              </p>
            )}
          </div>
        </div>

        {/* Desktop Navigation Tabs */}
        {!phoneFrameMode && onSelectTab && (
          <nav className="hidden md:flex items-center gap-1 bg-[#051211]/90 p-1.5 rounded-full border border-teal-500/20 backdrop-blur-md">
            {desktopTabs.map((tab) => {
              const Icon = tab.icon
              const isActive = currentTab === tab.id
              return (
                <button
                  key={tab.id}
                  onClick={() => onSelectTab(tab.id)}
                  className={`flex items-center gap-2 px-3.5 py-1.5 rounded-full text-xs transition-all ${
                    isActive
                      ? 'bg-white text-[#04100F] shadow-[0_0_20px_rgba(255,255,255,0.22)] font-extrabold'
                      : 'text-slate-400 hover:text-white hover:bg-teal-500/10'
                  }`}
                >
                  <Icon size={14} strokeWidth={2.4} />
                  <span>{tab.label}</span>
                </button>
              )
            })}
          </nav>
        )}

        {/* Action Controls (Goals only — no Settings or Light/Dark toggles) */}
        <div className="flex items-center gap-1.5">
          {onToggleFrame && (
            <button
              onClick={onToggleFrame}
              className={`hidden sm:flex items-center gap-1.5 px-3 py-1.5 rounded-2xl text-xs font-bold transition-all border ${
                phoneFrameMode
                  ? 'bg-teal-500/15 text-[#19E6C8] border-teal-500/30 shadow-sm'
                  : 'text-slate-300 bg-[#051211] border-teal-500/20 hover:border-teal-500/40'
              }`}
              title="Toggle between full-width responsive view and phone mockup preview"
            >
              {phoneFrameMode ? <Smartphone size={14} /> : <Laptop size={14} />}
              <span>{phoneFrameMode ? 'Phone Frame' : 'Laptop View'}</span>
            </button>
          )}

          {onOpenGoals && (
            <button
              onClick={onOpenGoals}
              className="p-2 rounded-2xl text-[#19E6C8] hover:bg-teal-500/10 border border-transparent hover:border-teal-500/20 transition-all active:scale-95"
              title="Goals & Achievements"
              aria-label="Goals & Achievements"
            >
              <Award size={19} strokeWidth={2.2} />
            </button>
          )}
        </div>
      </div>
    </header>
  )
}
