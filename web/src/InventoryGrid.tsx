import { useMemo } from 'react'
import { ArrowDownAZ } from 'lucide-react'
import { ItemSlot, type SlotProps } from './ItemSlot'
import { fmtWeight, type Category, type InventoryData, type ItemDef } from './types'

type Handlers = Pick<SlotProps, 'onQuick' | 'onUse' | 'onContext' | 'onHover'>

interface GridProps extends Handlers {
  inv: InventoryData
  defs: Record<string, ItemDef>
  filter: Category | 'all'
  start?: number
  end?: number
  columns?: number
  hotkeys?: boolean
  readOnly?: boolean
}

/** Renders slots start..end of an inventory as a fixed-column grid. */
export function SlotGrid({ inv, defs, filter, start = 1, end, columns = 5, hotkeys, readOnly, ...handlers }: GridProps) {
  const last = end ?? inv.slots
  const bySlot = useMemo(() => new Map(inv.items.map((i) => [i.slot, i])), [inv.items])
  const pinned = useMemo(() => new Set(inv.locks ?? []), [inv.locks])

  const cells = []
  for (let slot = start; slot <= last; slot++) {
    const item = bySlot.get(slot)
    const def = item ? defs[item.name] : undefined
    const dim = filter !== 'all' && !!item && !item.locked && def?.category !== filter
    cells.push(
      <ItemSlot
        key={slot}
        invId={inv.id}
        slot={slot}
        item={item}
        def={def}
        hotkey={hotkeys ? slot : undefined}
        pinned={pinned.has(slot)}
        dim={dim}
        readOnly={readOnly}
        {...handlers}
      />,
    )
  }

  return (
    <div className="grid gap-[6px]" style={{ gridTemplateColumns: `repeat(${columns}, var(--cell))` }}>
      {cells}
    </div>
  )
}

export function WeightBar({ weight, max }: { weight: number; max: number }) {
  if (!max) return null
  const pct = Math.min(100, (weight / max) * 100)
  const color = pct > 90 ? '#f87171' : pct > 70 ? '#facc15' : 'rgb(var(--accent))'
  return (
    <div className="flex items-center gap-2">
      <div
        className="h-[6px] flex-1"
        style={{
          background: `linear-gradient(90deg, ${color} ${pct}%, rgb(255 255 255 / 0.08) ${pct}%)`,
          WebkitMaskImage: 'repeating-linear-gradient(90deg, #000 0 6px, transparent 6px 8px)',
          maskImage: 'repeating-linear-gradient(90deg, #000 0 6px, transparent 6px 8px)',
        }}
      />
      <span className="w-[96px] text-right text-[11px] tabular-nums text-zinc-400">
        {fmtWeight(weight)} / {fmtWeight(max)}
      </span>
    </div>
  )
}

interface HeaderProps {
  title: string
  subtitle?: string
  inv: InventoryData | null
  onSort?: () => void
}

export function InventoryHeader({ title, subtitle, inv, onSort }: HeaderProps) {
  return (
    <div className="mb-3">
      <div className="mb-2 flex items-center justify-between gap-3">
        <div className="flex min-w-0 items-center gap-2.5">
          <span className="h-4 w-[3px] bg-accent" />
          <h2 className="truncate text-[15px] font-semibold text-white">{title}</h2>
          {subtitle && <span className="truncate text-[12px] text-zinc-500">{subtitle}</span>}
        </div>
        {onSort && inv?.sortable && (
          <button className="btn chamfer" onClick={onSort} title="Merge stacks and sort by category">
            <ArrowDownAZ size={13} />
            Sort
          </button>
        )}
      </div>
      {inv && <WeightBar weight={inv.weight} max={inv.maxWeight} />}
    </div>
  )
}
