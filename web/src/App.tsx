import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import {
  DndContext,
  DragOverlay,
  PointerSensor,
  pointerWithin,
  useSensor,
  useSensors,
  type DragEndEvent,
  type DragStartEvent,
} from '@dnd-kit/core'
import { Banknote, Eye, Hand, Lock, LockOpen, Scissors, Settings2, Trash2, Zap } from 'lucide-react'
import { InventoryHeader, SlotGrid } from './InventoryGrid'
import { UtilitySlots } from './UtilitySlots'
import { ItemVisual } from './ItemSlot'
import { ContextMenu, type MenuEntry } from './ContextMenu'
import { SettingsModal, defaultSettings, loadSettings, saveSettings } from './SettingsModal'
import { InspectModal, Tooltip } from './Tooltip'
import { AmountModal } from './AmountModal'
import { Hotbar } from './Hotbar'
import { playSound, post, useNuiMessage } from './nui'
import {
  dragGuard,
  hexToRgb,
  type ApiResult,
  type Category,
  type DragData,
  type DragMode,
  type DropData,
  type InvItem,
  type InventoryData,
  type ItemDef,
  type OpenPayload,
  type UISettings,
  type UiConfig,
} from './types'

interface ContextState {
  x: number
  y: number
  invId: string
  item: InvItem
}

interface AmountState {
  title: string
  confirmLabel: string
  max: number
  initial: number
  onConfirm: (n: number) => void
}

interface TipState {
  x: number
  y: number
  item: InvItem
  def?: ItemDef
}

const TYPE_LABEL: Record<string, string> = {
  ground: 'Nearby',
  drop: 'Ground pile',
  stash: 'Stash',
  container: 'Container',
  player: 'Search',
  trunk: 'Trunk',
  glovebox: 'Glovebox',
  shop: 'Shop',
}

export default function App() {
  const [visible, setVisible] = useState(false)
  const [defs, setDefs] = useState<Record<string, ItemDef>>({})
  const [cfg, setCfg] = useState<UiConfig | null>(null)
  const [labels, setLabels] = useState<Record<string, string>>({})
  const [left, setLeft] = useState<InventoryData | null>(null)
  const [right, setRight] = useState<InventoryData | null>(null)
  const [cash, setCash] = useState<number | undefined>()
  const [playerId, setPlayerId] = useState<number | undefined>()
  const [playerName, setPlayerName] = useState('Pockets')
  const [filter, setFilter] = useState<Category | 'all'>('all')
  const [ctx, setCtx] = useState<ContextState | null>(null)
  const [amount, setAmount] = useState<AmountState | null>(null)
  const [inspect, setInspect] = useState<InvItem | null>(null)
  const [showSettings, setShowSettings] = useState(false)
  const [tip, setTip] = useState<TipState | null>(null)
  const [toast, setToast] = useState<{ id: number; message: string; kind: string } | null>(null)
  const [hotbar, setHotbar] = useState<{ equipped?: number } | null>(null)
  const [active, setActive] = useState<DragData | null>(null)
  const [settings, setSettings] = useState<UISettings>(defaultSettings(undefined))

  const dragMode = useRef<DragMode>('full')
  const hotbarTimer = useRef<number>()
  const toastTimer = useRef<number>()
  const settingsRef = useRef(settings)
  settingsRef.current = settings

  const sensors = useSensors(useSensor(PointerSensor, { activationConstraint: { distance: 6 } }))

  /* ---------------------------------------------------------------- helpers */

  const showToast = useCallback((message: string, kind = 'error') => {
    window.clearTimeout(toastTimer.current)
    setToast({ id: Date.now(), message, kind })
    toastTimer.current = window.setTimeout(() => setToast(null), 2600)
    if (kind === 'error') playSound('error', settingsRef.current.sounds)
  }, [])

  const apply = useCallback(
    (r: ApiResult | null) => {
      if (!r) return
      if (r.left) {
        setLeft(r.left)
        setRight(r.right ?? null)
      }
      if (typeof r.cash === 'number') setCash(r.cash)
      if (!r.ok && r.err) showToast(r.err)
    },
    [showToast],
  )

  const resetOverlays = () => {
    setCtx(null)
    setAmount(null)
    setInspect(null)
    setShowSettings(false)
    setTip(null)
    setActive(null)
  }

  /* ---------------------------------------------------------- NUI messages */

  useNuiMessage((action, data) => {
    switch (action) {
      case 'open': {
        const p = data as OpenPayload
        resetOverlays()
        setLeft(p.left)
        setRight(p.right ?? null)
        setCash(p.cash)
        setPlayerId(p.playerId)
        if (p.name) setPlayerName(p.name)
        setHotbar(null)
        setVisible(true)
        playSound('click', settingsRef.current.sounds)
        break
      }
      case 'close':
        resetOverlays()
        setVisible(false)
        break
      case 'update': {
        const inv = data?.inventory as InventoryData | undefined
        if (!inv) break
        if (inv.id === 'player') setLeft(inv)
        else setRight((prev) => (prev && prev.id === inv.id ? inv : prev))
        break
      }
      case 'rightClosed':
        setRight((prev) => (prev && prev.id === data?.id ? null : prev))
        break
      case 'labels':
        setLabels(data ?? {})
        break
      case 'toast':
        showToast(data?.message ?? '', data?.kind ?? 'error')
        break
      case 'hotbar':
        window.clearTimeout(hotbarTimer.current)
        setHotbar({ equipped: data?.equipped ?? undefined })
        hotbarTimer.current = window.setTimeout(() => setHotbar(null), 3000)
        break
    }
  })

  useEffect(() => {
    let cancelled = false
    post<{ items: Record<string, ItemDef>; config: UiConfig; labels: Record<string, string>; player?: InventoryData }>(
      'ready',
    ).then((res) => {
      if (!res || cancelled) return
      setDefs(res.items ?? {})
      setCfg(res.config)
      setLabels(res.labels ?? {})
      if (res.player) setLeft(res.player)
      setSettings(loadSettings(defaultSettings(res.config?.presets)))
    })
    return () => {
      cancelled = true
    }
  }, [])

  /* -------------------------------------------------------------- settings */

  useEffect(() => {
    const root = document.documentElement.style
    root.setProperty('--accent', hexToRgb(settings.accent))
    root.setProperty('--panel-alpha', String(settings.opacity))
    root.setProperty('--blur', `${settings.blur}px`)
    const cell = cfg?.presets.densities[settings.density] ?? 66
    root.setProperty('--cell', `${cell}px`)
    saveSettings(settings)
  }, [settings, cfg])

  /* ------------------------------------------------------------- keyboard */

  useEffect(() => {
    if (!visible) return
    const onKey = (e: KeyboardEvent) => {
      if (e.key !== 'Escape' && e.key !== 'Tab') return
      e.preventDefault()
      if (ctx) return setCtx(null)
      if (amount) return setAmount(null)
      if (inspect) return setInspect(null)
      if (showSettings) return setShowSettings(false)
      post('close')
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [visible, ctx, amount, inspect, showSettings])

  /* --------------------------------------------------------------- actions */

  const groundInv = useMemo<InventoryData>(
    () => ({
      id: 'ground',
      type: 'ground',
      label: 'Ground',
      slots: cfg?.groundSlots ?? 30,
      maxWeight: 0,
      weight: 0,
      items: [],
    }),
    [cfg],
  )
  const rightInv = right ?? groundInv
  const slotBase = cfg?.slotBase ?? 100

  const sendMove = async (from: DragData, to: DropData, count: number) => {
    const r = await post<ApiResult>('move', {
      fromInv: from.invId,
      fromSlot: from.slot,
      toInv: to.invId,
      toSlot: to.slot,
      count,
    })
    apply(r)
    if (r?.ok) playSound('drop', settingsRef.current.sounds)
  }

  const onQuick = useCallback(
    async (invId: string, item: InvItem) => {
      const r = await post<ApiResult>('quick', { fromInv: invId, fromSlot: item.slot })
      apply(r)
      if (r?.ok) playSound('drop', settingsRef.current.sounds)
    },
    [apply],
  )

  const onUse = useCallback(async (_invId: string, item: InvItem) => {
    await post('use', { slot: item.slot })
  }, [])

  const onSort = async (invId: string) => {
    const r = await post<ApiResult>('sort', { invId })
    apply(r)
    if (r?.ok) playSound('click', settingsRef.current.sounds)
  }

  const onContext = useCallback((e: React.MouseEvent, invId: string, item: InvItem) => {
    setTip(null)
    setCtx({ x: e.clientX, y: e.clientY, invId, item })
  }, [])

  const onHover = useCallback((h: TipState | null) => setTip(h), [])

  const askAmount = (state: AmountState) => {
    setCtx(null)
    setAmount(state)
  }

  const runContext = async (key: string) => {
    if (!ctx || !left) return
    const { item, invId } = ctx
    const def = defs[item.name]
    setCtx(null)

    switch (key) {
      case 'use':
        await post('use', { slot: item.slot })
        break
      case 'inspect':
        setInspect(item)
        break
      case 'lock': {
        apply(await post<ApiResult>('lock', { slot: item.slot }))
        playSound('click', settingsRef.current.sounds)
        break
      }
      case 'split': {
        const used = new Set(left.items.map((i) => i.slot))
        let target = 0
        for (let s = 1; s <= left.slots; s++) {
          if (!used.has(s)) {
            target = s
            break
          }
        }
        if (!target) return showToast('Not enough free slots.')
        askAmount({
          title: `Split ${def?.label ?? item.name}`,
          confirmLabel: 'Split',
          max: item.count - 1,
          initial: Math.floor(item.count / 2),
          onConfirm: (n) => {
            setAmount(null)
            void sendMove({ invId, slot: item.slot, item }, { invId, slot: target }, n)
          },
        })
        break
      }
      case 'give':
      case 'drop': {
        const run = async (n: number) => {
          setAmount(null)
          apply(await post<ApiResult>(key, { slot: item.slot, count: n }))
        }
        if (item.count > 1 && def?.stack) {
          askAmount({
            title: key === 'give' ? `Give ${def?.label ?? item.name}` : `Drop ${def?.label ?? item.name}`,
            confirmLabel: key === 'give' ? 'Give' : 'Drop',
            max: item.count,
            initial: item.count,
            onConfirm: (n) => void run(n),
          })
        } else {
          await run(item.count)
        }
        break
      }
    }
  }

  const contextEntries = (): MenuEntry[] => {
    if (!ctx || !left) return []
    const { item, invId } = ctx
    const def = defs[item.name]
    const own = invId === 'player'
    const pinned = left.locks?.includes(item.slot) ?? false
    const equipment = item.slot > slotBase
    const inspectEntry: MenuEntry = { key: 'inspect', label: 'Inspect', icon: <Eye size={14} /> }
    if (!own || item.locked) return item.locked ? [] : [inspectEntry]
    return [
      { key: 'use', label: 'Use', icon: <Zap size={14} /> },
      { key: 'split', label: 'Split', icon: <Scissors size={14} />, disabled: item.count < 2 || !def?.stack || equipment },
      { key: 'give', label: 'Give', icon: <Hand size={14} />, disabled: pinned || equipment },
      { key: 'drop', label: 'Drop', icon: <Trash2 size={14} />, danger: true, disabled: pinned },
      {
        key: 'lock',
        label: pinned ? 'Unlock slot' : 'Lock slot',
        icon: pinned ? <LockOpen size={14} /> : <Lock size={14} />,
        disabled: equipment,
      },
      inspectEntry,
    ]
  }

  /* ------------------------------------------------------------ drag & drop */

  const onDragStart = (e: DragStartEvent) => {
    const data = e.active.data.current as DragData | undefined
    if (!data) return
    const ev = e.activatorEvent as MouseEvent
    const def = defs[data.item.name]
    const splittable = data.item.count > 1 && def?.stack
    dragMode.current = !splittable ? 'full' : ev.ctrlKey ? 'half' : ev.shiftKey ? 'custom' : 'full'
    setTip(null)
    setCtx(null)
    setActive(data)
    playSound('pick', settingsRef.current.sounds)
  }

  const onDragEnd = (e: DragEndEvent) => {
    dragGuard.last = performance.now()
    setActive(null)
    const from = e.active.data.current as DragData | undefined
    const to = e.over?.data.current as DropData | undefined
    if (!from || !to) return
    if (from.invId === to.invId && from.slot === to.slot) return

    const mode = dragMode.current
    if (mode === 'custom') {
      const def = defs[from.item.name]
      setAmount({
        title: `Move ${def?.label ?? from.item.name}`,
        confirmLabel: 'Move',
        max: from.item.count,
        initial: Math.floor(from.item.count / 2),
        onConfirm: (n) => {
          setAmount(null)
          void sendMove(from, to, n)
        },
      })
      return
    }
    const count = mode === 'half' ? Math.max(1, Math.floor(from.item.count / 2)) : from.item.count
    void sendMove(from, to, count)
  }

  /* ----------------------------------------------------------------- render */

  const hotbarCount = cfg?.hotbarSlots ?? 5
  const categories = cfg?.categories ?? []
  const handlers = { onQuick, onUse, onContext, onHover }

  return (
    <>
      {!visible && hotbar && left && <Hotbar inv={left} defs={defs} count={hotbarCount} equipped={hotbar.equipped} />}

      {visible && left && (
        <DndContext
          sensors={sensors}
          collisionDetection={pointerWithin}
          onDragStart={onDragStart}
          onDragEnd={onDragEnd}
          onDragCancel={() => {
            dragGuard.last = performance.now()
            setActive(null)
          }}
        >
          <div className="fixed inset-0 flex flex-col items-center justify-center gap-4">
            {/* Filter pills + settings */}
            <div className="flex items-center gap-2">
              {([{ key: 'all', label: 'All' }, ...categories] as { key: Category | 'all'; label: string }[]).map((c) => (
                <button
                  key={c.key}
                  onClick={() => setFilter(c.key)}
                  className={`btn tab chamfer px-3.5 ${filter === c.key ? 'tab-active' : ''}`}
                >
                  {c.label}
                </button>
              ))}
              <button className="btn tab chamfer ml-2" onClick={() => setShowSettings(true)} aria-label="Interface settings" title="Interface settings">
                <Settings2 size={14} />
              </button>
            </div>

            <div className="flex items-start gap-5">
              {/* Player panel */}
              <section className="panel chamfer-lg p-4">
                <div className="mb-3 flex items-center gap-2 text-[11px] text-zinc-400">
                  <span className="chamfer bg-white/5 px-2 py-0.5 tabular-nums">ID {playerId ?? '—'}</span>
                  {typeof cash === 'number' && (
                    <span className="chamfer inline-flex items-center gap-1 bg-white/5 px-2 py-0.5 tabular-nums text-zinc-200">
                      <Banknote size={12} className="text-accent" />${cash.toLocaleString()}
                    </span>
                  )}
                </div>
                <InventoryHeader title={playerName} subtitle="Pockets" inv={left} onSort={() => onSort('player')} />
                <div className="flex gap-4">
                  <div>
                    <SlotGrid inv={left} defs={defs} filter={filter} start={1} end={hotbarCount} hotkeys {...handlers} />
                    <div className="my-3 h-px bg-white/10" />
                    <div className="max-h-[52vh] overflow-y-auto pr-1">
                      <SlotGrid inv={left} defs={defs} filter={filter} start={hotbarCount + 1} {...handlers} />
                    </div>
                  </div>
                  {cfg && cfg.utility.length > 0 && (
                    <div className="border-l border-white/10 pl-4">
                      <UtilitySlots inv={left} defs={defs} slots={cfg.utility} {...handlers} />
                    </div>
                  )}
                </div>
              </section>

              {/* Secondary panel */}
              <section className="panel chamfer-lg p-4">
                <InventoryHeader
                  title={rightInv.label}
                  subtitle={TYPE_LABEL[rightInv.type] ?? rightInv.type}
                  inv={right}
                  onSort={right ? () => onSort(right.id) : undefined}
                />
                <div className="max-h-[62vh] overflow-y-auto pr-1">
                  <SlotGrid inv={rightInv} defs={defs} filter={filter} {...handlers} />
                </div>
              </section>
            </div>
          </div>

          <DragOverlay dropAnimation={null}>
            {active ? (
              <div className="chamfer" style={{ width: 'var(--cell)', height: 'var(--cell)' }}>
                <ItemVisual item={active.item} def={defs[active.item.name]} />
                {dragMode.current !== 'full' && (
                  <span className="absolute -right-1 -top-1 bg-accent px-1 text-[10px] font-bold text-zinc-950">
                    {dragMode.current === 'half' ? '½' : '#'}
                  </span>
                )}
              </div>
            ) : null}
          </DragOverlay>

          {tip && !active && !ctx && <Tooltip x={tip.x} y={tip.y} item={tip.item} def={tip.def} labels={labels} />}

          {ctx && <ContextMenu x={ctx.x} y={ctx.y} entries={contextEntries()} onSelect={runContext} onClose={() => setCtx(null)} />}

          {amount && (
            <AmountModal
              title={amount.title}
              confirmLabel={amount.confirmLabel}
              max={amount.max}
              initial={amount.initial}
              onConfirm={amount.onConfirm}
              onClose={() => setAmount(null)}
            />
          )}

          {inspect && <InspectModal item={inspect} def={defs[inspect.name]} labels={labels} onClose={() => setInspect(null)} />}

          {showSettings && (
            <SettingsModal
              settings={settings}
              presets={cfg?.presets}
              onChange={setSettings}
              onReset={() => setSettings(defaultSettings(cfg?.presets))}
              onClose={() => setShowSettings(false)}
            />
          )}
        </DndContext>
      )}

      {toast && (
        <div
          key={toast.id}
          className={`panel chamfer fixed left-1/2 top-6 -translate-x-1/2 px-4 py-2 text-[13px] ${
            toast.kind === 'error' ? 'text-red-200' : 'text-zinc-100'
          }`}
        >
          {toast.message}
        </div>
      )}
    </>
  )
}
