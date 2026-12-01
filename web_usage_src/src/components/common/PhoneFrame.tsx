import React, { useState, useEffect } from 'react'
import { Wifi, Battery, Smartphone } from 'lucide-react'

interface PhoneFrameProps {
  children: React.ReactNode
  phoneFrameMode: boolean
  onToggleFrame?: () => void
}

export const PhoneFrame: React.FC<PhoneFrameProps> = ({
  children,
  phoneFrameMode,
  onToggleFrame,
}) => {
  const [timeStr, setTimeStr] = useState('9:41')

  useEffect(() => {
    const update = () => {
      const now = new Date()
      const hrs = now.getHours()
      const mins = now.getMinutes()
      setTimeStr(`${hrs % 12 || 12}:${mins < 10 ? '0' : ''}${mins}`)
    }
    update()
    const timer = setInterval(update, 30000)
    return () => clearInterval(timer)
  }, [])

  if (phoneFrameMode) {
    return (
      <div className="min-h-screen bg-[#030707] flex flex-col items-center justify-start sm:py-6 relative overflow-x-hidden ambient-mesh selection:bg-teal-500/20 text-[#F4FFFD]">
        <div className="hidden sm:block absolute top-12 left-1/2 -translate-x-[360px] w-96 h-96 rounded-full bg-teal-500/[0.12] blur-3xl pointer-events-none" />
        <div className="hidden sm:block absolute top-48 left-1/2 translate-x-[120px] w-[420px] h-[420px] rounded-full bg-emerald-500/[0.08] blur-3xl pointer-events-none" />

        {onToggleFrame && (
          <div className="hidden sm:flex fixed top-4 right-4 z-50 items-center gap-2 bg-[#051211]/90 backdrop-blur-xl px-3.5 py-1.5 rounded-full border border-teal-500/20 shadow-lg text-xs font-semibold text-slate-300">
            <Smartphone size={14} className="text-[#19E6C8]" />
            <span>Device:</span>
            <button
              onClick={onToggleFrame}
              className="px-2.5 py-0.5 rounded-full text-[11px] font-bold bg-[#19E6C8] text-[#030707] shadow-sm transition-all hover:brightness-105"
            >
              Phone Mockup (Switch to Laptop)
            </button>
          </div>
        )}

        <div className="w-full max-w-[430px] flex flex-col bg-[#051211] text-[#F4FFFD] min-h-screen sm:min-h-[92vh] sm:max-h-[92vh] sm:rounded-[48px] phone-shadow-bezel sm:border-[10px] sm:border-[#0a1d1b] sm:ring-1 sm:ring-teal-500/20 relative overflow-hidden transition-all">
          <div className="sticky top-0 z-40 bg-[#051211]/95 backdrop-blur-xl px-6 pt-3 pb-1.5 flex items-center justify-between text-xs font-semibold select-none text-slate-200 border-b border-teal-500/10">
            <span className="font-bold tracking-tight">{timeStr}</span>

            <div className="w-20 h-4 bg-black rounded-full flex items-center justify-center border border-white/10 shadow-inner">
              <div className="w-2 h-2 rounded-full bg-slate-900 border border-slate-700 ml-6" />
            </div>

            <div className="flex items-center gap-1.5 text-slate-300">
              <span className="text-[10px] tracking-wider font-extrabold text-[#19E6C8]">5G</span>
              <Wifi size={13} strokeWidth={2.4} />
              <Battery size={15} strokeWidth={2.4} className="text-[#19E6C8]" />
            </div>
          </div>

          <div className="flex-1 overflow-y-auto flex flex-col relative no-scrollbar">{children}</div>

          <div className="shrink-0 py-2.5 flex justify-center bg-[#051211]/90 backdrop-blur-xl select-none">
            <div className="w-32 h-1 bg-teal-500/25 rounded-full" />
          </div>
        </div>
      </div>
    )
  }

  return (
    <div className="min-h-screen bg-[#030707] text-[#F4FFFD] flex flex-col relative overflow-x-hidden ambient-mesh selection:bg-teal-500/20">
      <div className="hidden lg:block absolute top-12 left-1/4 w-[500px] h-[500px] rounded-full bg-teal-500/[0.08] blur-3xl pointer-events-none" />
      <div className="hidden lg:block absolute top-64 right-1/4 w-[550px] h-[550px] rounded-full bg-emerald-500/[0.06] blur-3xl pointer-events-none" />

      <div className="w-full max-w-7xl mx-auto px-2 sm:px-6 lg:px-8 py-2 sm:py-4 flex-1 flex flex-col">
        {children}
      </div>
    </div>
  )
}
