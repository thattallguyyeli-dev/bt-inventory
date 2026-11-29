import { useEffect, useRef } from 'react'

const w = window as unknown as { GetParentResourceName?: () => string }
export const isFiveM = typeof w.GetParentResourceName === 'function'
const resource = isFiveM ? w.GetParentResourceName!() : 'bt-inventory'

/** POST to a client NUI callback. Resolves null when running outside FiveM or on failure. */
export async function post<T = any>(event: string, data: unknown = {}): Promise<T | null> {
  try {
    const res = await fetch(`https://${resource}/${event}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    })
    return (await res.json()) as T
  } catch {
    return null
  }
}

/** Subscribe to SendNUIMessage({ action, data }) from the client script. */
export function useNuiMessage(handler: (action: string, data: any) => void) {
  const ref = useRef(handler)
  ref.current = handler
  useEffect(() => {
    const fn = (e: MessageEvent) => {
      const m = e.data
      if (m && typeof m.action === 'string') ref.current(m.action, m.data)
    }
    window.addEventListener('message', fn)
    return () => window.removeEventListener('message', fn)
  }, [])
}

let audio: AudioContext | null = null
const tones = {
  pick: [520, 0.05],
  drop: [330, 0.07],
  click: [440, 0.03],
  error: [160, 0.12],
} as const

/** Tiny synthesized UI sounds, so no audio assets are needed. */
export function playSound(kind: keyof typeof tones, enabled: boolean) {
  if (!enabled) return
  try {
    audio = audio ?? new AudioContext()
    const [freq, dur] = tones[kind]
    const osc = audio.createOscillator()
    const gain = audio.createGain()
    osc.type = 'triangle'
    osc.frequency.value = freq
    gain.gain.setValueAtTime(0.06, audio.currentTime)
    gain.gain.exponentialRampToValueAtTime(0.0001, audio.currentTime + dur)
    osc.connect(gain).connect(audio.destination)
    osc.start()
    osc.stop(audio.currentTime + dur)
  } catch {
    /* audio is optional */
  }
}
