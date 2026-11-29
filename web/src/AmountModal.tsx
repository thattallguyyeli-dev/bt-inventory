import { useEffect, useRef, useState } from 'react'

interface Props {
  title: string
  confirmLabel: string
  max: number
  initial: number
  onConfirm: (amount: number) => void
  onClose: () => void
}

export function AmountModal({ title, confirmLabel, max, initial, onConfirm, onClose }: Props) {
  const [value, setValue] = useState(Math.max(1, Math.min(initial, max)))
  const input = useRef<HTMLInputElement>(null)

  useEffect(() => {
    input.current?.focus()
    input.current?.select()
  }, [])

  const clamp = (n: number) => Math.max(1, Math.min(max, Number.isFinite(n) ? Math.floor(n) : 1))

  return (
    <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/50" onMouseDown={onClose}>
      <div
        className="panel chamfer-lg w-[300px] p-4 shadow-[0_0_0_1px_rgba(255,255,255,0.08)]"
        onMouseDown={(e) => e.stopPropagation()}
        onKeyDown={(e) => {
          if (e.key === 'Enter') onConfirm(clamp(value))
          if (e.key === 'Escape') {
            e.stopPropagation()
            onClose()
          }
        }}
      >
        <div className="mb-3 flex items-baseline justify-between">
          <h3 className="text-[15px] font-semibold text-white">{title}</h3>
          <span className="text-[11px] tabular-nums text-zinc-500">max {max}</span>
        </div>
        <input
          type="range"
          min={1}
          max={max}
          value={value}
          onChange={(e) => setValue(clamp(Number(e.target.value)))}
          className="mb-3 w-full accent-[rgb(var(--accent))]"
        />
        <input
          ref={input}
          type="number"
          min={1}
          max={max}
          value={value}
          onChange={(e) => setValue(clamp(Number(e.target.value)))}
          className="mb-3 w-full bg-white/5 px-2 py-1.5 text-center text-[16px] tabular-nums text-white outline-none ring-1 ring-white/10 focus:ring-accent"
        />
        <div className="flex gap-2">
          <button className="btn flex-1 justify-center" onClick={() => setValue(clamp(max / 2))}>
            Half
          </button>
          <button className="btn flex-1 justify-center" onClick={() => setValue(max)}>
            All
          </button>
        </div>
        <div className="mt-3 flex gap-2">
          <button className="btn flex-1 justify-center" onClick={onClose}>
            Cancel
          </button>
          <button
            className="btn flex-1 justify-center !bg-accent/25 !text-white"
            onClick={() => onConfirm(clamp(value))}
          >
            {confirmLabel}
          </button>
        </div>
      </div>
    </div>
  )
}
