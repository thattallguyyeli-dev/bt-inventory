import { memo, useEffect, useMemo, useState, type ReactNode } from 'react'
import { useDraggable, useDroppable } from '@dnd-kit/core'
import { Lock, Package, ShieldOff } from 'lucide-react'
import {
  CATEGORY_COLOR,
  RARITY_RGB,
  dragGuard,
  fmtWeight,
  type DragData,
  type DropData,
  type InvItem,
  type ItemDef,
} from './types'

// Relative to web/build/index.html, so it keeps working if the resource folder is renamed.
const IMAGE_BASE = '../images/'

/**
 * Icon resolution, strictly in this order:
 *   1. item.metadata.image        (dynamic per-item icons: coloured bags, keycards)
 *   2. definition.image           (explicit override in shared/items.lua)
 *   3. <item name>.png / .webp    (automatic match by spawn name)
 * then default.png, then a Lucide <Package /> if even that is missing.
 */
export function imageCandidates(item: InvItem, def?: ItemDef): string[] {
  const out: string[] = []
  const push = (value?: unknown) => {
    if (typeof value !== 'string' || !value) return
    if (/^(https?:|nui:|data:)/i.test(value)) out.push(value)
    else if (/\.(png|webp|jpe?g|svg)$/i.test(value)) out.push(IMAGE_BASE + value)
    else out.push(`${IMAGE_BASE}${value}.png`, `${IMAGE_BASE}${value}.webp`)
  }
  push(item.metadata?.image)
  push(def?.image)
  push(item.name)
  // Explicit overrides like "phone_custom.png" still fall through to the automatic name match above.
  out.push(`${IMAGE_BASE}default.png`)
  return out.filter((v, i) => out.indexOf(v) === i)
}

function durabilityColor(pct: number): string {
  if (pct > 60) return '#4ade80'
  if (pct > 30) return '#facc15'
  return '#f87171'
}

interface VisualProps {
  item: InvItem
  def?: ItemDef
  hotkey?: number
  pinned?: boolean
  equipped?: boolean
  dim?: boolean
}

/** The card itself. Also used inside the drag overlay and the hotbar. */
export function ItemVisual({ item, def, hotkey, pinned, equipped, dim }: VisualProps) {
  const candidates = useMemo(() => imageCandidates(item, def), [item, def])
  const key = candidates.join('|')
  const [index, setIndex] = useState(0)
  useEffect(() => setIndex(0), [key])

  const rarity = def?.rarity ?? 'common'
  const durability = typeof item.metadata?.durability === 'number' ? Math.max(0, Math.min(100, item.metadata.durability)) : null
  const category = def?.category ?? 'misc'

  return (
    <div
      className={`slot chamfer group relative h-full w-full overflow-hidden ${pinned ? 'slot-pinned' : ''} ${
        dim ? 'opacity-25 grayscale' : ''
      }`}
      style={{ ['--rc' as string]: RARITY_RGB[rarity] }}
    >
      <div className="absolute bottom-1 left-0 top-1 w-[2px]" style={{ background: CATEGORY_COLOR[category] }} />

      <div className="absolute inset-0 flex items-center justify-center">
        {item.locked ? (
          <ShieldOff className="h-1/3 w-1/3 text-zinc-500" />
        ) : index < candidates.length ? (
          <img
            src={candidates[index]}
            alt=""
            draggable={false}
            onError={() => setIndex((i) => i + 1)}
            className="h-[68%] w-[68%] object-contain drop-shadow-[0_4px_6px_rgba(0,0,0,0.6)] transition-transform duration-150 group-hover:scale-105"
          />
        ) : (
          <Package className="h-[46%] w-[46%] text-zinc-400 drop-shadow-[0_4px_6px_rgba(0,0,0,0.6)] transition-transform duration-150 group-hover:scale-105" />
        )}
      </div>

      {hotkey !== undefined && (
        <span className="absolute left-1.5 top-0.5 text-[10px] font-semibold tabular-nums text-accent/90">{hotkey}</span>
      )}
      {pinned && <Lock className="absolute left-1.5 top-1 h-2.5 w-2.5 text-accent" />}
      {!item.locked && item.weight > 0 && (
        <span className="absolute right-1.5 top-0.5 text-[9px] tabular-nums text-zinc-400">{fmtWeight(item.weight)}</span>
      )}
      {!item.locked && item.count > 1 && (
        <span className="absolute bottom-1 right-1.5 text-[11px] font-semibold tabular-nums text-white">×{item.count}</span>
      )}
      {equipped && <span className="absolute bottom-1 left-2 h-1.5 w-1.5 rounded-full bg-accent" />}

      {durability !== null && !item.locked && (
        <div className="absolute inset-x-0 bottom-0 h-[3px] bg-white/10">
          <div className="h-full" style={{ width: `${durability}%`, background: durabilityColor(durability) }} />
        </div>
      )}
    </div>
  )
}

export interface SlotProps {
  invId: string
  slot: number
  item?: InvItem
  def?: ItemDef
  hotkey?: number
  pinned?: boolean
  dim?: boolean
  readOnly?: boolean
  placeholder?: ReactNode
  caption?: string
  onQuick?: (invId: string, item: InvItem) => void
  onUse?: (invId: string, item: InvItem) => void
  onContext?: (e: React.MouseEvent, invId: string, item: InvItem) => void
  onHover?: (hover: { x: number; y: number; item: InvItem; def?: ItemDef } | null) => void
}

function ItemSlotBase({
  invId,
  slot,
  item,
  def,
  hotkey,
  pinned,
  dim,
  readOnly,
  placeholder,
  caption,
  onQuick,
  onUse,
  onContext,
  onHover,
}: SlotProps) {
  const id = `${invId}:${slot}`
  const dragData: DragData | undefined = item ? { invId, slot, item } : undefined
  const dropData: DropData = { invId, slot }

  const drag = useDraggable({ id, data: dragData, disabled: !item || !!item.locked || !!readOnly })
  const drop = useDroppable({ id, data: dropData, disabled: !!readOnly })

  const setRefs = (el: HTMLElement | null) => {
    drag.setNodeRef(el)
    drop.setNodeRef(el)
  }

  const handleClick = (e: React.MouseEvent) => {
    if (performance.now() - dragGuard.last < 200) return
    if (e.shiftKey && item && !item.locked) onQuick?.(invId, item)
  }

  return (
    <div
      ref={setRefs}
      {...drag.listeners}
      {...drag.attributes}
      tabIndex={-1}
      onClick={handleClick}
      onDoubleClick={() => item && !item.locked && onUse?.(invId, item)}
      onContextMenu={(e) => {
        e.preventDefault()
        if (item) onContext?.(e, invId, item)
      }}
      onMouseEnter={(e) => item && onHover?.({ x: e.clientX, y: e.clientY, item, def })}
      onMouseMove={(e) => item && onHover?.({ x: e.clientX, y: e.clientY, item, def })}
      onMouseLeave={() => onHover?.(null)}
      className={`relative outline-none ${drag.isDragging ? 'opacity-30' : ''}`}
      style={{ width: 'var(--cell)', height: 'var(--cell)' }}
    >
      {item ? (
        <ItemVisual item={item} def={def} hotkey={hotkey} pinned={pinned} dim={dim} />
      ) : (
        <div className={`slot-empty chamfer relative h-full w-full ${drop.isOver ? 'slot-over' : ''}`}>
          {hotkey !== undefined && (
            <span className="absolute left-1.5 top-0.5 text-[10px] font-semibold tabular-nums text-zinc-600">{hotkey}</span>
          )}
          {placeholder && (
            <div className="absolute inset-0 flex flex-col items-center justify-center gap-0.5 text-zinc-600">
              {placeholder}
              {caption && <span className="text-[9px] leading-none text-zinc-500">{caption}</span>}
            </div>
          )}
        </div>
      )}
      {item && drop.isOver && !drag.isDragging && <div className="slot-over chamfer pointer-events-none absolute inset-0 bg-transparent" />}
    </div>
  )
}

export const ItemSlot = memo(ItemSlotBase)
