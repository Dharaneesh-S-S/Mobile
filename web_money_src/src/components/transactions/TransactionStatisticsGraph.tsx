import React, { useMemo } from 'react';
import {
  BarChart,
  Bar,
  XAxis,
  YAxis,
  Tooltip,
  ResponsiveContainer,
} from 'recharts';
import { BarChart3 } from 'lucide-react';
import { useMoney } from '../../context/MoneyContext';
import { formatCompactInr, formatInr } from '../../utils/currency';

export const TransactionStatisticsGraph: React.FC = () => {
  const {
    filteredRecords,
    periodIncome,
    periodExpense,
    periodNet,
  } = useMoney();

  // 1. Group daily cash flow data (Income vs Expense)
  const dailyData = useMemo(() => {
    const dayMap = new Map<
      string,
      {
        dayKey: string;
        dayLabel: string;
        fullDateStr: string;
        income: number;
        expense: number;
        net: number;
      }
    >();

    // Process all filtered records for current period
    for (const r of filteredRecords) {
      if (!r.dateTime) continue;
      const d = new Date(r.dateTime);
      if (isNaN(d.getTime())) continue;

      const y = d.getFullYear();
      const m = String(d.getMonth() + 1).padStart(2, '0');
      const dayNum = String(d.getDate()).padStart(2, '0');
      const dayKey = `${y}-${m}-${dayNum}`;
      const dayLabel = `${d.getDate()}/${d.getMonth() + 1}`;
      const fullDateStr = d.toLocaleDateString('en-IN', {
        weekday: 'short',
        day: 'numeric',
        month: 'short',
      });

      if (!dayMap.has(dayKey)) {
        dayMap.set(dayKey, {
          dayKey,
          dayLabel,
          fullDateStr,
          income: 0,
          expense: 0,
          net: 0,
        });
      }

      const item = dayMap.get(dayKey)!;
      if (r.type === 'income') {
        const val = r.amountPaise / 100;
        item.income += val;
        item.net += val;
      } else if (r.type === 'expense') {
        const val = r.amountPaise / 100;
        item.expense += val;
        item.net -= val;
      } else if (r.type === 'transfer' && r.feePaise) {
        const val = r.feePaise / 100;
        item.expense += val;
        item.net -= val;
      }
    }

    return Array.from(dayMap.values()).sort((a, b) =>
      a.dayKey.localeCompare(b.dayKey)
    );
  }, [filteredRecords]);

  const hasData = filteredRecords.length > 0;

  return (
    <div className="mx-2 md:mx-0 mb-4 p-4 sm:p-5 rounded-3xl bg-[#061817]/85 border border-teal-500/20 backdrop-blur-2xl shadow-[0_15px_35px_rgba(0,0,0,0.5)] select-none transition-all">
      {/* Header with Title & Active Days */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 mb-4 pb-3 border-b border-teal-500/15">
        <div className="flex items-center gap-2.5">
          <div className="w-8 h-8 rounded-xl bg-teal-500/15 border border-teal-500/30 flex items-center justify-center text-[#19E6C8] shadow-[0_0_12px_rgba(25,230,200,0.3)]">
            <BarChart3 className="w-4 h-4" />
          </div>
          <div>
            <h3 className="text-xs sm:text-sm font-bold text-white font-display tracking-tight flex items-center gap-2">
              Cash Flow
              <span className="text-[10px] font-mono font-medium px-2 py-0.5 rounded-full bg-teal-500/10 text-[#19E6C8] border border-teal-500/25">
                {dailyData.length} Active Days
              </span>
            </h3>
            <p className="text-[10px] text-[#94B5B0] -mt-0.5">
              Daily income vs. expense cash flow
            </p>
          </div>
        </div>
      </div>

      {/* Main Graph Body */}
      {!hasData ? (
        <div className="py-12 flex flex-col items-center justify-center text-center text-[#5B7B76]">
          <BarChart3 className="w-8 h-8 mb-2 opacity-40 text-[#19E6C8]" />
          <span className="text-xs font-semibold text-[#94B5B0]">
            No transaction activity in this period
          </span>
          <span className="text-[10px] text-[#5B7B76] mt-0.5">
            Add a record to visualize your daily statistics and cash flow
          </span>
        </div>
      ) : (
        <div>
          {/* Legend and Summary row */}
          <div className="flex items-center justify-between text-[11px] mb-2 px-1">
            <div className="flex items-center gap-4">
              <div className="flex items-center gap-1.5">
                <span className="w-2.5 h-2.5 rounded-sm bg-[#10B981] shadow-[0_0_6px_#10B981]" />
                <span className="text-[#94B5B0] text-[10px]">Income</span>
                <span className="font-bold text-emerald-400 font-mono text-[10px]">
                  +{formatInr(periodIncome, { showDecimals: false })}
                </span>
              </div>
              <div className="flex items-center gap-1.5">
                <span className="w-2.5 h-2.5 rounded-sm bg-[#EF4444] shadow-[0_0_6px_#EF4444]" />
                <span className="text-[#94B5B0] text-[10px]">Expense</span>
                <span className="font-bold text-red-400 font-mono text-[10px]">
                  {periodExpense > 0 ? `-${formatInr(periodExpense, { showDecimals: false })}` : '₹0'}
                </span>
              </div>
            </div>

            <div className="text-[10px] text-[#94B5B0] hidden sm:block">
              Net Flow:{' '}
              <span
                className={`font-bold font-mono ${
                  periodNet >= 0 ? 'text-[#19E6C8]' : 'text-red-400'
                }`}
              >
                {formatInr(periodNet, { showDecimals: false })}
              </span>
            </div>
          </div>

          {/* Recharts Bar Chart: Dual Bar (Income vs Expense per day) */}
          <div className="w-full h-48 sm:h-52">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart
                data={dailyData}
                margin={{ top: 8, right: 8, left: -20, bottom: 0 }}
                barGap={2}
                barCategoryGap="20%"
              >
                <XAxis
                  dataKey="dayLabel"
                  stroke="#5B7B76"
                  fontSize={10}
                  tickLine={false}
                  axisLine={{ stroke: '#0e2624' }}
                />
                <YAxis
                  stroke="#5B7B76"
                  fontSize={10}
                  tickLine={false}
                  axisLine={false}
                  tickFormatter={(val) => `₹${formatCompactInr(val * 100, 'short')}`}
                />
                <Tooltip
                  content={({ active, payload }) => {
                    if (active && payload && payload.length) {
                      const data = payload[0].payload;
                      return (
                        <div className="p-2.5 rounded-xl bg-[#030807] border border-teal-500/30 shadow-2xl text-xs font-sans">
                          <p className="font-bold text-white mb-1.5 border-b border-teal-500/20 pb-1">
                            {data.fullDateStr}
                          </p>
                          <div className="space-y-1">
                            <div className="flex items-center justify-between gap-4">
                              <span className="text-[#94B5B0] flex items-center gap-1.5">
                                <span className="w-2 h-2 rounded-full bg-[#10B981]" />
                                Income:
                              </span>
                              <span className="font-bold text-emerald-400 font-mono">
                                +₹{Math.round(data.income).toLocaleString('en-IN')}
                              </span>
                            </div>
                            <div className="flex items-center justify-between gap-4">
                              <span className="text-[#94B5B0] flex items-center gap-1.5">
                                <span className="w-2 h-2 rounded-full bg-[#EF4444]" />
                                Expense:
                              </span>
                              <span className="font-bold text-red-400 font-mono">
                                -₹{Math.round(data.expense).toLocaleString('en-IN')}
                              </span>
                            </div>
                            <div className="flex items-center justify-between gap-4 border-t border-teal-500/15 pt-1">
                              <span className="text-white font-medium">Net:</span>
                              <span
                                className={`font-bold font-mono ${
                                  data.net >= 0 ? 'text-[#19E6C8]' : 'text-red-400'
                                }`}
                              >
                                {data.net >= 0 ? '+' : ''}₹
                                {Math.round(data.net).toLocaleString('en-IN')}
                              </span>
                            </div>
                          </div>
                        </div>
                      );
                    }
                    return null;
                  }}
                />
                <Bar
                  dataKey="income"
                  name="Income"
                  fill="#10B981"
                  radius={[4, 4, 0, 0]}
                  maxBarSize={24}
                />
                <Bar
                  dataKey="expense"
                  name="Expense"
                  fill="#EF4444"
                  radius={[4, 4, 0, 0]}
                  maxBarSize={24}
                />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>
      )}
    </div>
  );
};
