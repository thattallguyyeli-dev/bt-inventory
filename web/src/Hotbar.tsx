import { ItemVisual } from './ItemSlot'
import type { InventoryData, ItemDef } from './types'

interface Props {
  inv: InventoryData | null
  defs: Record<string, ItemDef>
  count: number
  equipped?: number
}

/** Bottom-centre strip that flashes when a hotbar key is used. */
export function Hotbar({ inv, defs, count, equipped }: Props) {
  const slots = Array.from({ length: count }, (_, i) => i + 1)
  return (
    <div className="pointer-events-none fixed bottom-6 left-1/2 flex -translate-x-1/2 gap-[6px]">
      {slots.map((slot) => {
        const item = inv?.items.find((i) => i.slot === slot)
        return (
          <div key={slot} className="relative" style={{ width: 'var(--cell)', height: 'var(--cell)' }}>
            {item ? (
              <ItemVisual item={item} def={defs[item.name]} hotkey={slot} equipped={equipped === slot} />
            ) : (
              <div className="slot-empty chamfer relative h-full w-full">
                <span className="absolute left-1.5 top-0.5 text-[10px] font-semibold tabular-nums text-zinc-600">{slot}</span>
              </div>
            )}
          </div>
        )
      })}
    </div>
  )
}
