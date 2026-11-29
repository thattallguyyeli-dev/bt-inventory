import { RotateCcw, X } from 'lucide-react'
import type { Density, UISettings, UiConfig } from './types'

const KEY = 'bt-inventory:settings'

export function loadSettings(defaults: UISettings): UISettings {
  try {
    const raw = localStorage.getItem(KEY)
    if (!raw) return defaults
    return { ...defaults, ...(JSON.parse(raw) as Partial<UISettings>) }
  } catch {
    return defaults
  }
}

export function saveSettings(settings: UISettings) {
  try {
    localStorage.setItem(KEY, JSON.stringify(settings))
  } catch {
    /* storage can be unavailable; settings then last for the session */
  }
}

export function defaultSettings(presets: UiConfig['presets'] | undefined): UISettings {
  return {
    accent: presets?.defaultAccent ?? '#7dd3fc',
    opacity: presets?.defaultOpacity ?? 0.88,
    blur: presets?.defaultBlur ?? 14,
    density: presets?.defaultDensity ?? 'normal',
    sounds: presets?.sounds ?? true,
  }
}

interface Props {
  settings: UISettings
  presets: UiConfig['presets'] | undefined
  onChange: (s: UISettings) => void
  onReset: () => void
  onClose: () => void
}

const densities: Density[] = ['compact', 'normal', 'large']

export function SettingsModal({ settings, presets, onChange, onReset, onClose }: Props) {
  const set = <K extends keyof UISettings>(key: K, value: UISettings[K]) => onChange({ ...settings, [key]: value })

  return (
    <div className="absolute inset-0 z-40 flex items-center justify-center bg-black/50" onMouseDown={onClose}>
      <div className="panel chamfer-lg w-[360px] p-5" onMouseDown={(e) => e.stopPropagation()}>
        <div className="mb-4 flex items-center justify-between">
          <h3 className="text-[16px] font-semibold text-white">Interface</h3>
          <div className="flex items-center gap-3">
            <button className="text-zinc-500 hover:text-white" onClick={onReset} title="Reset to defaults" aria-label="Reset to defaults">
              <RotateCcw size={15} />
            </button>
            <button className="text-zinc-500 hover:text-white" onClick={onClose} aria-label="Close">
              <X size={16} />
            </button>
          </div>
        </div>

        <Field label="Accent color">
          <div className="flex flex-wrap items-center gap-2">
            {(presets?.accents ?? []).map((a) => (
              <button
                key={a.hex}
                title={a.name}
                aria-label={a.name}
                onClick={() => set('accent', a.hex)}
                className={`h-6 w-6 ${settings.accent.toLowerCase() === a.hex.toLowerCase() ? 'ring-2 ring-white' : 'ring-1 ring-white/15'}`}
                style={{ background: a.hex }}
              />
            ))}
            <input
              type="color"
              value={settings.accent}
              onChange={(e) => set('accent', e.target.value)}
              className="h-6 w-8 cursor-pointer bg-transparent"
              aria-label="Custom accent color"
            />
          </div>
        </Field>

        <Field label={`Panel opacity — ${Math.round(settings.opacity * 100)}%`}>
          <input
            type="range"
            min={0.4}
            max={1}
            step={0.02}
            value={settings.opacity}
            onChange={(e) => set('opacity', Number(e.target.value))}
            className="w-full accent-[rgb(var(--accent))]"
          />
        </Field>

        <Field label={`Background blur — ${settings.blur}px`}>
          <input
            type="range"
            min={0}
            max={30}
            step={1}
            value={settings.blur}
            onChange={(e) => set('blur', Number(e.target.value))}
            className="w-full accent-[rgb(var(--accent))]"
          />
        </Field>

        <Field label="Grid density">
          <div className="flex gap-2">
            {densities.map((d) => (
              <button
                key={d}
                onClick={() => set('density', d)}
                className={`btn flex-1 justify-center capitalize ${settings.density === d ? '!bg-accent/25 !text-white !shadow-[inset_0_0_0_1px_rgb(var(--accent))]' : ''}`}
              >
                {d}
              </button>
            ))}
          </div>
        </Field>

        <label className="mt-1 flex cursor-pointer items-center justify-between text-[13px] text-zinc-300">
          Interface sounds
          <input
            type="checkbox"
            checked={settings.sounds}
            onChange={(e) => set('sounds', e.target.checked)}
            className="h-4 w-4 accent-[rgb(var(--accent))]"
          />
        </label>
      </div>
    </div>
  )
}

function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="mb-4">
      <div className="mb-1.5 text-[12px] text-zinc-400">{label}</div>
      {children}
    </div>
  )
}
