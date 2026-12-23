/**
 * Reads the mobile app's Uzbek labels for the catalog and colour-analysis
 * values, read-only, from its sources: since M3 a label is a switch case in
 * Dart (`'id' => _l.key` or `member => l.key`) whose text is in the Uzbek
 * template `apps/mobile/lib/l10n/app_uz.arb`. A missing function, enum or
 * key throws, so a drift fails the test that reads it.
 */
import { readFileSync } from 'fs'
import path from 'path'

const lib = path.resolve(__dirname, '../../../mobile/lib')

/** A Dart source under apps/mobile/lib. */
export const readMobile = (file: string) => readFileSync(path.join(lib, file), 'utf8')

const arb = JSON.parse(readMobile('l10n/app_uz.arb')) as Record<string, unknown>

/** The Uzbek text of an ARB key. */
export function uzbek(key: string): string {
  const text = arb[key]
  if (typeof text !== 'string') throw new Error(`"${key}" is not a message of app_uz.arb`)
  return text
}

/** Text from `start` to the end of the switch that follows it (`};`). */
function switchBody(src: string, start: string): string {
  const i = src.indexOf(start)
  if (i < 0) throw new Error(`"${start}" not found`)
  const end = src.indexOf('};', i)
  if (end < 0) throw new Error(`no end of the switch after "${start}"`)
  return src.slice(i, end)
}

/** `static String <fn>(…) => switch (v) { 'id' => _l.key, … }` as id → Uzbek label. */
export function switchLabels(src: string, fn: string): Record<string, string> {
  const body = switchBody(src, `static String ${fn}(`)
  const out = Object.fromEntries([...body.matchAll(/'(\w+)' => _l\.(\w+),/g)].map((m) => [m[1], uzbek(m[2])]))
  if (Object.keys(out).length === 0) throw new Error(`no labels in ${fn}`)
  return out
}

/** Text of `enum <name> {` up to the enum's own closing brace (its body nests braces). */
function enumBody(src: string, name: string): string {
  const i = src.indexOf(`enum ${name} {`)
  if (i < 0) throw new Error(`"enum ${name}" not found`)
  let depth = 0
  for (let j = src.indexOf('{', i); j < src.length; j++) {
    if (src[j] === '{') depth++
    else if (src[j] === '}' && --depth === 0) return src.slice(i, j + 1)
  }
  throw new Error(`"enum ${name}" has no end`)
}

/**
 * An option enum: members `member('wire'[, Color(0xAARRGGBB)])` and its
 * `String get label` switch (`member => l.key`), as wire id, Uzbek label and
 * swatch (lower-case RGB) when it has one.
 */
export function enumLabels(src: string, name: string): { id: string; label: string; hex?: string }[] {
  const body = enumBody(src, name)
  const labelStart = body.indexOf('String get label')
  if (labelStart < 0) throw new Error(`${name} has no label`)
  const keys = Object.fromEntries(
    [...switchBody(body, 'String get label').matchAll(/(\w+) => l\.(\w+),/g)].map((m) => [m[1], m[2]]),
  )
  const members = [...body.slice(0, labelStart).matchAll(/(\w+)\('(\w+)'(?:, Color\(0x[0-9A-Fa-f]{2}([0-9A-Fa-f]{6})\))?\)/g)]
  if (members.length === 0) throw new Error(`${name} has no members`)
  return members.map(([, member, id, hex]) => {
    if (!keys[member]) throw new Error(`${name}.${member} has no label`)
    return { id, label: uzbek(keys[member]), hex: hex?.toLowerCase() }
  })
}
