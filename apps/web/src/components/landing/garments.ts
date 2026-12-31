/**
 * The six garments of the landing page's example wardrobe (docs/plan/W0.md):
 * cut out of the owner's wardrobe picture, on white, drawn with a multiply blend.
 */
export const GARMENTS = {
  coat: { src: '/landing/coat.webp', width: 442, height: 516 },
  knit: { src: '/landing/knit.webp', width: 438, height: 516 },
  trousers: { src: '/landing/trousers.webp', width: 304, height: 476 },
  boots: { src: '/landing/boots.webp', width: 522, height: 414 },
  shirt: { src: '/landing/shirt.webp', width: 438, height: 444 },
  bag: { src: '/landing/bag.webp', width: 464, height: 428 },
} as const

export type Garment = keyof typeof GARMENTS
export const GARMENT_KEYS = Object.keys(GARMENTS) as Garment[]

/** A garment on a square board: its left edge, top edge and width, in percent. */
export type Placed = readonly [garment: Garment, left: number, top: number, width: number]

export const HERO_LOOK: readonly Placed[] = [
  ['coat', 4, 5, 41],
  ['knit', 47, 6, 29],
  ['trousers', 77, 6.5, 20],
  ['boots', 47, 47, 41],
  ['bag', 7, 60, 30],
]

/** The three example days of "Olti kiyim, uch xil kun"; their words are `landing.try.days`. */
export const DAY_LOOKS = {
  work: [['coat', 3, 5, 45], ['shirt', 50, 6, 33], ['trousers', 74, 44, 22], ['bag', 6, 65, 27], ['boots', 37, 58, 35]],
  walk: [['knit', 6, 7, 50], ['trousers', 62, 8, 31], ['boots', 14, 66, 38]],
  meeting: [['shirt', 6, 7, 48], ['trousers', 61, 8, 32], ['bag', 8, 63, 32], ['boots', 49, 66, 37]],
} as const satisfies Record<string, readonly Placed[]>

export type Day = keyof typeof DAY_LOOKS
export const DAY_KEYS = Object.keys(DAY_LOOKS) as Day[]

/** The example week of the calendar card. */
export const WEEK = [
  ['mon', 5, 'coat', 'trousers'],
  ['tue', 6, 'shirt', 'trousers'],
  ['wed', 7, 'knit', 'boots'],
  ['thu', 8, 'coat', 'bag'],
  ['fri', 9, 'shirt', 'bag'],
  ['sat', 10, 'knit', 'trousers'],
  ['sun', 11, 'coat', 'boots'],
] as const satisfies readonly (readonly [string, number, Garment, Garment])[]
