/**
 * The catalog's vocabularies as the statistics pages name and draw them
 * (apps/api/internal/catalog/catalog.json; the contract lists the same ids,
 * tests/unit/admin/catalog.test.ts checks that none is missing). Categories
 * are named as docs/plan/B8.md and the approved design name them.
 */
export const CATEGORY_LABELS = {
  outerwear: 'Ustki kiyim',
  shirt: 'Ko‘ylak / Rubashka',
  pants: 'Shim',
  dress: 'Ko‘ylak (ayol)',
  shoes: 'Oyoq kiyim',
  bag: 'Sumka',
  accessory: 'Aksessuar',
} as const
export type Category = keyof typeof CATEGORY_LABELS

/** Each catalog colour's name and swatch (the catalog's own hex). */
export const COLORS = {
  white: { label: 'Oq', hex: '#FFFFFF' },
  black: { label: 'Qora', hex: '#111111' },
  beige: { label: 'Bej', hex: '#E8DCC8' },
  gray: { label: 'Kulrang', hex: '#9CA3AF' },
  navy: { label: 'Ko‘k (navy)', hex: '#1E3A5F' },
  blue: { label: 'Ko‘k', hex: '#3B82F6' },
  light_blue: { label: 'Och ko‘k', hex: '#A5C9E8' },
  green: { label: 'Yashil', hex: '#22C55E' },
  olive: { label: 'Zaytun', hex: '#6B7F3C' },
  khaki: { label: 'Xaki', hex: '#BDB76B' },
  brown: { label: 'Jigarron', hex: '#7B4B2A' },
  tan: { label: 'Sarg‘ish-jigarron', hex: '#D2B48C' },
  red: { label: 'Qizil', hex: '#EF4444' },
  burgundy: { label: 'Bordo', hex: '#7E1D2A' },
  pink: { label: 'Pushti', hex: '#F9A8C9' },
  orange: { label: 'To‘q sariq', hex: '#F97316' },
  yellow: { label: 'Sariq', hex: '#FACC15' },
  purple: { label: 'Binafsha', hex: '#8B5CF6' },
  teal: { label: 'Zavorq (teal)', hex: '#0F766E' },
  cream: { label: 'Krem', hex: '#F5F0E1' },
  ivory: { label: 'Och krem', hex: '#FFFFF0' },
  rust: { label: 'Zang (rust)', hex: '#B7410E' },
  mustard: { label: 'Xantal', hex: '#D4A017' },
} as const
export type CatalogColor = keyof typeof COLORS

/** The occasions an outfit can be asked for, in the catalog's order. */
export const OCCASION_LABELS = { work: 'Ish', wedding: 'To‘y', date: 'Uchrashuv', travel: 'Sayohat', casual: 'Kundalik', other: 'Boshqa' } as const
export type Occasion = keyof typeof OCCASION_LABELS
