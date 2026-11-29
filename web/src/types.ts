export type Rarity = 'common' | 'uncommon' | 'rare' | 'epic' | 'contraband'
export type Category = 'weapons' | 'food' | 'tools' | 'illegal' | 'misc'

export interface ItemDef {
  name: string
  label: string
  weight: number
  stack: boolean
  description?: string
  image?: string
  rarity: Rarity
  category: Category
  stealable: boolean
  durability?: boolean
  utility?: string
  container?: boolean
  close?: boolean
}

export interface InvItem {
  slot: number
  name: string
  count: number
  weight: number
  metadata?: Record<string, any>
  locked?: boolean
  price?: number
}

export interface InventoryData {
  id: string
  type: string
  label: string
  slots: number
  maxWeight: number
  weight: number
  items: InvItem[]
  locks?: number[]
  sortable?: boolean
}

export interface UtilityConfig {
  key: string
  label: string
  icon: string
  slot: number
}

export interface UiConfig {
  slotBase: number
  utility: UtilityConfig[]
  hotbarSlots: number
  categories: { key: Category; label: string }[]
  groundSlots: number
  presets: {
    defaultAccent: string
    defaultOpacity: number
    defaultBlur: number
    defaultDensity: Density
    sounds: boolean
    densities: Record<Density, number>
    accents: { name: string; hex: string }[]
  }
}

export type Density = 'compact' | 'normal' | 'large'

export interface UISettings {
  accent: string
  opacity: number
  blur: number
  density: Density
  sounds: boolean
}

export interface OpenPayload {
  left: InventoryData
  right?: InventoryData
  cash?: number
  playerId?: number
  name?: string
}

export interface ApiResult {
  ok: boolean
  err?: string
  left?: InventoryData
  right?: InventoryData
  cash?: number
}

export interface DragData {
  invId: string
  slot: number
  item: InvItem
}

export interface DropData {
  invId: string
  slot: number
}

export type DragMode = 'full' | 'half' | 'custom'

/** Rarity glow colours as space-separated RGB triplets (used by the --rc CSS variable). */
export const RARITY_RGB: Record<Rarity, string> = {
  common: '161 161 170',
  uncommon: '74 222 128',
  rare: '56 189 248',
  epic: '192 132 252',
  contraband: '248 113 113',
}

export const CATEGORY_COLOR: Record<Category, string> = {
  weapons: '#fbbf24',
  food: '#a3e635',
  tools: '#38bdf8',
  illegal: '#e879f9',
  misc: '#71717a',
}

/** Set by the drag context so a click that ends a drag is not read as a shift-click. */
export const dragGuard = { last: 0 }

export function fmtWeight(grams: number): string {
  if (grams >= 1000) return `${(grams / 1000).toFixed(grams % 1000 === 0 ? 0 : 1)}kg`
  return `${Math.round(grams)}g`
}

export function hexToRgb(hex: string): string {
  const m = /^#?([0-9a-f]{6})$/i.exec(hex.trim())
  if (!m) return '125 211 252'
  const n = parseInt(m[1], 16)
  return `${(n >> 16) & 255} ${(n >> 8) & 255} ${n & 255}`
}

export function itemLabel(item: InvItem, def?: ItemDef): string {
  return (item.metadata?.label as string | undefined) ?? def?.label ?? item.name
}
