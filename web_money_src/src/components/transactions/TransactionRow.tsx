import React from 'react';
import { ArrowRight, Layers, Trash2, CheckSquare, Square } from 'lucide-react';
import { Record } from '../../types/money';
import { useMoney } from '../../context/MoneyContext';
import { DynamicIcon } from '../common/IconHelper';
import { formatInr } from '../../utils/currency';
import { formatTransactionDateTime } from '../../utils/dateUtils';

interface TransactionRowProps {
  record: Record;
  isSelectMode: boolean;
  isSelected: boolean;
  onToggleSelect: (id: string) => void;
  onLongPress: (id: string) => void;
}

export const TransactionRow: React.FC<TransactionRowProps> = ({
  record,
  isSelectMode,
  isSelected,
  onToggleSelect,
  onLongPress,
}) => {
  const { categories, wallets, budgets, openAddRecord, deleteRecord, settings } = useMoney();

  const category = categories.find((c) => c.id === record.categoryId);
  const wallet = wallets.find((w) => w.id === record.walletId);
  const toWallet = record.toWalletId ? wallets.find((w) => w.id === record.toWalletId) : null;

  const { timeStr } = formatTransactionDateTime(record.dateTime);

  const opts = {
    showDecimals: settings.showDecimals,
    useInternationalGrouping: settings.numberGrouping === 'intl',
  };

  const isStruckOutReturn = record.type === 'expense' && !!record.isReturn && !!record.isReturned;
  const isPendingReturn = record.type === 'expense' && !!record.isReturn && !record.isReturned;

  // Color and symbol per type
  let amountText = '';
  let amountColor = '';

  if (record.type === 'income') {
    amountText = `+${formatInr(record.amountPaise, opts)}`;
    amountColor = 'text-[#19E6C8] text-glow-teal';
  } else if (record.type === 'expense') {
    amountText = `-${formatInr(record.amountPaise, opts)}`;
    amountColor = isStruckOutReturn ? 'text-[#94B5B0] line-through' : 'text-[#FF6B6B] text-glow-coral';
  } else {
    // Transfer
    amountText = formatInr(record.amountPaise, opts);
    amountColor = 'text-[#38BDF8]';
  }

  const handleRowClick = () => {
    if (isSelectMode) {
      onToggleSelect(record.id);
    } else {
      openAddRecord({ recordToEdit: record });
    }
  };

  return (
    <div
      onClick={handleRowClick}
      onContextMenu={(e) => {
        e.preventDefault();
        onLongPress(record.id);
      }}
      className={`group relative flex items-center justify-between px-4 py-3.5 hover:bg-teal-950/20 active:bg-teal-950/40 cursor-pointer transition-colors border-b border-teal-500/10 select-none ${
        isSelected ? 'bg-teal-500/10' : ''
      } ${isStruckOutReturn ? 'opacity-60' : ''}`}
    >
      {/* Left: Checkbox (if select mode) + Category Icon + Info */}
      <div className="flex items-center gap-3 min-w-0 pr-3">
        {isSelectMode && (
          <button
            type="button"
            onClick={(e) => {
              e.stopPropagation();
              onToggleSelect(record.id);
            }}
            className="text-[#19E6C8] p-0.5"
            aria-label="Select transaction"
          >
            {isSelected ? (
              <CheckSquare className="w-5 h-5 fill-[#19E6C8] text-black" />
            ) : (
              <Square className="w-5 h-5 text-[#5B7B76]" />
            )}
          </button>
        )}

        {/* Glowing Category Icon Tile */}
        <div
          className="w-10 h-10 rounded-2xl flex items-center justify-center shrink-0 shadow-sm border"
          style={{
            backgroundColor:
              record.type === 'transfer' ? 'rgba(56, 189, 248, 0.12)' : `${category?.color || '#19E6C8'}18`,
            borderColor:
              record.type === 'transfer' ? 'rgba(56, 189, 248, 0.4)' : `${category?.color || '#19E6C8'}40`,
            boxShadow: `0 0 12px ${
              record.type === 'transfer' ? 'rgba(56, 189, 248, 0.2)' : `${category?.color || '#19E6C8'}25`
            }`,
          }}
        >
          {record.type === 'transfer' ? (
            <ArrowRight className="w-4 h-4 text-[#38BDF8]" />
          ) : (
            <DynamicIcon
              name={category?.icon || 'CircleHelp'}
              className="w-4 h-4"
              color={category?.color || '#19E6C8'}
            />
          )}
        </div>

        {/* Description & Wallet Details */}
        <div className="flex flex-col min-w-0">
          <div className="flex items-center gap-1.5">
            <span className={`text-sm font-semibold text-[#F4FFFD] truncate ${isStruckOutReturn ? 'line-through text-[#94B5B0]' : ''}`}>
              {record.type === 'transfer'
                ? `Transfer: ${wallet?.name || 'Wallet'} → ${toWallet?.name || 'Wallet'}`
                : record.description}
            </span>

            {isPendingReturn && (
              <span className="px-1.5 py-0.5 rounded-md bg-amber-500/15 text-amber-300 border border-amber-500/30 text-[10px] font-bold font-mono shrink-0">
                Return
              </span>
            )}
            {isStruckOutReturn && (
              <span className="px-1.5 py-0.5 rounded-md bg-emerald-500/15 text-emerald-300 border border-emerald-500/30 text-[10px] font-bold font-mono shrink-0">
                Returned
              </span>
            )}
            {record.splitLines && record.splitLines.length > 0 && (
              <span title="Split transaction" className="text-purple-400">
                <Layers className="w-3.5 h-3.5" />
              </span>
            )}
          </div>

          <div className="flex items-center gap-1.5 text-xs text-[#94B5B0] mt-0.5 flex-wrap">
            <span>{wallet?.name || 'Wallet'}</span>
            {record.feePaise ? (
              <span className="text-[10px] text-amber-400 font-medium font-mono">
                (Fee: {formatInr(record.feePaise, opts)})
              </span>
            ) : null}
            {record.budgetIds && record.budgetIds.length > 0 && (
              <>
                <span className="text-[#5B7B76]">•</span>
                <span className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md bg-emerald-500/15 text-emerald-300 border border-emerald-500/25 text-[10px] font-medium font-mono">
                  {record.budgetIds
                    .map((bId) => budgets.find((b) => b.id === bId)?.name)
                    .filter(Boolean)
                    .join(', ')}
                </span>
              </>
            )}
          </div>
        </div>
      </div>

      {/* Right: Amount & Time + Swipe Delete Shortcut */}
      <div className="flex items-center gap-2 shrink-0">
        <div className="flex flex-col items-end">
          <span className={`text-sm sm:text-base font-bold font-display tracking-tight font-mono ${amountColor}`}>
            {amountText}
          </span>
          <span className="text-[11px] text-[#5B7B76] mt-0.5 font-mono">{timeStr}</span>
        </div>

        {/* Quick Delete button on hover for desktop */}
        {!isSelectMode && (
          <button
            onClick={(e) => {
              e.stopPropagation();
              deleteRecord(record.id, true);
            }}
            className="opacity-0 group-hover:opacity-100 p-1.5 rounded-lg text-[#5B7B76] hover:text-[#FF6B6B] hover:bg-teal-950/40 transition-all ml-1 cursor-pointer"
            title="Delete record"
            aria-label="Delete record"
          >
            <Trash2 className="w-4 h-4" />
          </button>
        )}
      </div>
    </div>
  );
};
