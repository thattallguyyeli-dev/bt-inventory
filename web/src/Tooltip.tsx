import { X } from 'lucide-react'
import { CATEGORY_COLOR, RARITY_RGB, fmtWeight, itemLabel, type InvItem, type ItemDef } from './types'

const HIDDEN = new Set(['image', 'container', 'cweight', 'label', 'description', 'durability', 'weight'])

function formatValue(v: unknown): string {
  if (v === null || v === undefined) return '—'
  if (typeof v === 'object') return JSON.stringify(v)
  return String(v)
}

function Rarity({ def }: { def?: ItemDef }) {
  const rarity = def?.rarity ?? 'common'
  return (
    <span className="text-[11px] capitalize" style={{ color: `rgb(${RARITY_RGB[rarity]})` }}>
      {rarity}
    </span>
  )
}

interface TipProps {
  x: number
  y: number
  item: InvItem
  def?: ItemDef
  labels: Record<string, string>
}

export function Tooltip({ x, y, item, def, labels }: TipProps) {
  const left = Math.min(x + 18, window.innerWidth - 260)
  const top = Math.min(y + 18, window.innerHeight - 200)

  if (item.locked) {
    return (
      <div className="panel chamfer pointer-events-none fixed z-50 w-[220px] p-3" style={{ left, top }}>
        <div className="text-[13px] font-semibold text-zinc-200">Protected item</div>
        <div className="mt-1 text-[12px] text-zinc-500">This item can’t be taken.</div>
      </div>
    )
  }

  const description = (item.metadata?.description as string | undefined) ?? def?.description
  const durability = typeof item.metadata?.durability === 'number' ? Math.round(item.metadata.durability) : null
  const fields = Object.entries(item.metadata ?? {}).filter(([k, v]) => labels[k] && v !== undefined && !HIDDEN.has(k))

  return (
    <div className="panel chamfer pointer-events-none fixed z-50 w-[240px] p-3 shadow-[0_8px_30px_rgba(0,0,0,0.6)]" style={{ left, top }}>
      <div className="flex items-baseline justify-between gap-2">
        <span className="text-[14px] font-semibold text-white">{itemLabel(item, def)}</span>
        <Rarity def={def} />
      </div>
      {description && <p className="mt-1 text-[12px] leading-snug text-zinc-400">{description}</p>}
      <dl className="mt-2 space-y-0.5 text-[12px]">
        <Row k="Weight" v={fmtWeight(item.weight)} />
        {item.count > 1 && <Row k="Amount" v={`×${item.count}`} />}
        {durability !== null && <Row k="Condition" v={`${durability}%`} />}
        {fields.map(([k, v]) => (
          <Row key={k} k={labels[k]} v={formatValue(v)} />
        ))}
      </dl>
    </div>
  )
}

function Row({ k, v }: { k: string; v: string }) {
  return (
    <div className="flex justify-between gap-3">
      <dt className="text-zinc-500">{k}</dt>
      <dd className="text-right tabular-nums text-zinc-200">{v}</dd>
    </div>
  )
}

interface InspectProps {
  item: InvItem
  def?: ItemDef
  labels: Record<string, string>
  onClose: () => void
}

export function InspectModal({ item, def, labels, onClose }: InspectProps) {
  const description = (item.metadata?.description as string | undefined) ?? def?.description
  const entries = Object.entries(item.metadata ?? {}).filter(([k]) => k !== 'image' && k !== 'cweight' && k !== 'label' && k !== 'description')
  const category = def?.category ?? 'misc'

  return (
    <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/50" onMouseDown={onClose}>
      <div className="panel chamfer-lg w-[340px] p-5" onMouseDown={(e) => e.stopPropagation()}>
        <div className="flex items-start justify-between">
          <div>
            <h3 className="text-[17px] font-semibold text-white">{itemLabel(item, def)}</h3>
            <div className="mt-0.5 flex items-center gap-2 text-[12px]">
              <Rarity def={def} />
              <span className="inline-flex items-center gap-1 capitalize text-zinc-400">
                <span className="h-1.5 w-1.5" style={{ background: CATEGORY_COLOR[category] }} />
                {category}
              </span>
            </div>
          </div>
          <button className="text-zinc-500 hover:text-white" onClick={onClose} aria-label="Close">
            <X size={16} />
          </button>
        </div>
        {description && <p className="mt-3 text-[13px] leading-snug text-zinc-300">{description}</p>}
        <dl className="mt-3 space-y-1 border-t border-white/10 pt-3 text-[12px]">
          <Row k="Spawn name" v={item.name} />
          <Row k="Weight" v={fmtWeight(item.weight)} />
          <Row k="Amount" v={String(item.count)} />
          {entries.map(([k, v]) => (
            <Row key={k} k={labels[k] ?? k} v={formatValue(v)} />
          ))}
        </dl>
      </div>
    </div>
  )
}
