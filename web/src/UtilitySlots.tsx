import { Backpack, Package, Radio, ShieldCheck, Smartphone, type LucideIcon } from 'lucide-react'
import { ItemSlot, type SlotProps } from './ItemSlot'
import type { InventoryData, ItemDef, UtilityConfig } from './types'

const ICONS: Record<string, LucideIcon> = { Smartphone, Radio, ShieldCheck, Backpack }

type Handlers = Pick<SlotProps, 'onQuick' | 'onUse' | 'onContext' | 'onHover'>

interface Props extends Handlers {
  inv: InventoryData
  defs: Record<string, ItemDef>
  slots: UtilityConfig[]
}

/** Side column of equipment slots. Items equip by being dropped into a matching slot. */
export function UtilitySlots({ inv, defs, slots, ...handlers }: Props) {
  return (
    <div className="flex flex-col gap-[6px]">
      {slots.map((u) => {
        const item = inv.items.find((i) => i.slot === u.slot)
        const Icon = ICONS[u.icon] ?? Package
        return (
          <ItemSlot
            key={u.key}
            invId={inv.id}
            slot={u.slot}
            item={item}
            def={item ? defs[item.name] : undefined}
            placeholder={<Icon size={18} strokeWidth={1.5} />}
            caption={u.label}
            {...handlers}
          />
        )
      })}
    </div>
  )
}
