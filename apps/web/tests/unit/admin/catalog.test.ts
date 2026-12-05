import { readFileSync } from 'fs'
import path from 'path'
import { describe, expect, it } from 'vitest'
import { CATEGORY_LABELS, COLORS, OCCASION_LABELS } from '@/lib/admin/catalog'

// The statistics pages name and draw every catalog value the contract can send, as the catalog itself does.
const root = path.resolve(__dirname, '../../../../..')
const contract = JSON.parse(readFileSync(path.join(root, 'docs/api/openapi.json'), 'utf8'))
const catalog = JSON.parse(readFileSync(path.join(root, 'apps/api/internal/catalog/catalog.json'), 'utf8')) as Record<string, { id: string; label: string; hex?: string }[]>
const schemas = contract.components.schemas

describe('the catalog on the statistics pages', () => {
  it('categories in the catalog’s order, named as docs/plan/B8.md and the approved design name them', () => {
    expect(Object.keys(CATEGORY_LABELS)).toEqual(catalog.categories.map((c) => c.id))
    expect(Object.keys(CATEGORY_LABELS)).toEqual(schemas.AdminWardrobeCategory.properties.category.enum)
    expect(Object.values(CATEGORY_LABELS)).toEqual(['Ustki kiyim', 'Ko‘ylak / Rubashka', 'Shim', 'Ko‘ylak (ayol)', 'Oyoq kiyim', 'Sumka', 'Aksessuar'])
  })
  it('every colour with the catalog’s own name and swatch', () => {
    expect(Object.keys(COLORS)).toEqual(schemas.AdminWardrobeColor.properties.color.enum)
    expect(Object.entries(COLORS).map(([id, c]) => ({ id, label: c.label, hex: c.hex }))).toEqual(catalog.colors.map((c) => ({ id: c.id, label: c.label, hex: c.hex })))
  })
  it('occasions in the catalog’s order, every one the contract can send', () => {
    expect(Object.keys(OCCASION_LABELS)).toEqual(schemas.AdminOutfitOccasion.properties.occasion.enum)
    expect(Object.entries(OCCASION_LABELS).map(([id, label]) => ({ id, label }))).toEqual(catalog.occasions.map((c) => ({ id: c.id, label: c.label })))
  })
})
