import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react'

export interface MenuEntry {
  key: string
  label: string
  icon: ReactNode
  danger?: boolean
  disabled?: boolean
}

interface Props {
  x: number
  y: number
  entries: MenuEntry[]
  onSelect: (key: string) => void
  onClose: () => void
}

export function ContextMenu({ x, y, entries, onSelect, onClose }: Props) {
  const ref = useRef<HTMLDivElement>(null)
  const [pos, setPos] = useState({ x, y })

  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    const r = el.getBoundingClientRect()
    setPos({
      x: Math.min(x, window.innerWidth - r.width - 8),
      y: Math.min(y, window.innerHeight - r.height - 8),
    })
  }, [x, y])

  useEffect(() => {
    const down = (e: MouseEvent) => {
      if (!ref.current?.contains(e.target as Node)) onClose()
    }
    window.addEventListener('mousedown', down)
    return () => window.removeEventListener('mousedown', down)
  }, [onClose])

  return (
    <div
      ref={ref}
      className="panel chamfer fixed z-50 min-w-[168px] py-1 shadow-[0_8px_30px_rgba(0,0,0,0.6)]"
      style={{ left: pos.x, top: pos.y }}
      onContextMenu={(e) => e.preventDefault()}
    >
      {entries.map((entry) => (
        <button
          key={entry.key}
          disabled={entry.disabled}
          onClick={() => onSelect(entry.key)}
          className={`flex w-full items-center gap-2.5 px-3 py-1.5 text-left text-[13px] transition-colors disabled:cursor-not-allowed disabled:opacity-35 ${
            entry.danger ? 'text-red-300 hover:bg-red-500/15' : 'text-zinc-200 hover:bg-accent/15 hover:text-white'
          }`}
        >
          <span className="opacity-80">{entry.icon}</span>
          {entry.label}
        </button>
      ))}
    </div>
  )
}
