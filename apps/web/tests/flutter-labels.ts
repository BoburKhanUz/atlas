/**
 * The Flutter app's Uzbek labels, read for the drift tests from the app's own
 * sources (read-only). Since M3 the Dart code maps each id to a localization
 * getter (`'outerwear' => _l.wardrobeCategoryOuterwear,` in a `switch`, or an
 * enum's `String get label` switch), and the text is in the template ARB file
 * apps/mobile/lib/l10n/app_uz.arb. A label here is that mapping joined with
 * app_uz.arb.
 *
 * The parsers are strict: a block that is not found, a switch arm they do not
 * understand, a getter missing from app_uz.arb, an enum value without a label
 * arm (or an arm without a value), or a block with no entries throws instead
 * of returning less.
 */
import { readFileSync } from 'fs'
import path from 'path'

const mobileLib = path.resolve(__dirname, '../../mobile/lib')

/** A Dart source under apps/mobile/lib. */
export const readMobile = (file: string): string => readFileSync(path.join(mobileLib, file), 'utf8')

let arbCache: Record<string, string> | undefined
/** The messages of app_uz.arb (key → Uzbek text), without the `@` metadata entries. */
export function uzArb(): Record<string, string> {
  if (!arbCache) {
    const raw = JSON.parse(readMobile('l10n/app_uz.arb')) as Record<string, unknown>
    arbCache = Object.fromEntries(Object.entries(raw).filter((e): e is [string, string] => !e[0].startsWith('@') && typeof e[1] === 'string'))
  }
  return arbCache
}

function arbText(key: string, where: string): string {
  const arb = uzArb()
  if (!Object.hasOwn(arb, key)) throw new Error(`${where}: "${key}" is not in app_uz.arb`)
  return arb[key]
}

/** Text of the first `{ … }` after `from` (these switches and enum bodies have no nested braces). */
function braceBody(src: string, from: number, what: string): string {
  const open = src.indexOf('{', from)
  if (from < 0 || open < 0) throw new Error(`${what} not found`)
  const close = src.indexOf('}', open)
  if (close < 0) throw new Error(`${what}: no closing brace`)
  return src.slice(open + 1, close)
}

/** The arms of a switch body (`pattern => value`), one per comma-terminated line. */
function arms(body: string, what: string): [string, string][] {
  const found = body
    .split('\n')
    .map((l) => l.trim())
    .filter((l) => l.length > 0)
    .map((l) => {
      const m = /^(.+?)\s*=>\s*(.+?),?$/.exec(l)
      if (!m) throw new Error(`${what}: unparsed line ${JSON.stringify(l)}`)
      return [m[1], m[2]] as [string, string]
    })
  return found
}

/** Fallback arms that map no catalog id (`_ => v`, `null => …`, `final other => other`). */
const FALLBACK = /^(?:_|null|final \w+)$/

function requireEntries<T>(entries: T[], what: string): T[] {
  if (entries.length === 0) throw new Error(`${what}: no entries parsed`)
  return entries
}

/**
 * Labels of a `static String <fn>(…) => switch (v) { 'id' => _l.key, … }` in
 * `src`: id → Uzbek text from app_uz.arb.
 */
export function dartSwitchLabels(src: string, fn: string): Record<string, string> {
  const what = `switch of ${fn}()`
  const start = src.search(new RegExp(`static String\\?? ${fn}\\(`))
  const sw = start < 0 ? -1 : src.indexOf('switch (', start)
  const entries: [string, string][] = []
  for (const [pattern, value] of arms(braceBody(src, sw, what), what)) {
    if (FALLBACK.test(pattern)) continue
    const id = /^'(\w+)'$/.exec(pattern)
    const key = /^_l\.(\w+)$/.exec(value)
    if (!id || !key) throw new Error(`${what}: unexpected arm ${JSON.stringify(`${pattern} => ${value}`)}`)
    entries.push([id[1], arbText(key[1], what)])
  }
  return Object.fromEntries(requireEntries(entries, what))
}

/**
 * Values of `enum <name> { member('wire'[, Color(0xAARRGGBB)]), … }` with the
 * label its `String get label` switch maps each member to (from app_uz.arb).
 * `hex` is the swatch, lower-case RGB, when the value has one.
 */
export function dartEnumLabels(src: string, name: string): { id: string; label: string; hex?: string }[] {
  const what = `enum ${name}`
  const start = src.indexOf(`enum ${name} {`)
  if (start < 0) throw new Error(`${what} not found`)
  const next = src.indexOf('\nenum ', start + 1)
  const body = src.slice(start, next < 0 ? undefined : next)
  const values = [...body.slice(0, body.indexOf(';')).matchAll(/(\w+)\('(\w+)'(?:,\s*Color\(0x[0-9A-Fa-f]{2}([0-9A-Fa-f]{6})\))?\)/g)].map((m) => ({
    member: m[1],
    id: m[2],
    hex: m[3]?.toLowerCase(),
  }))
  requireEntries(values, what)

  const getter = body.indexOf('String get label {')
  const sw = getter < 0 ? -1 : body.indexOf('switch (this)', getter)
  const labelOf = new Map<string, string>()
  for (const [pattern, value] of arms(braceBody(body, sw, `${what}.label`), `${what}.label`)) {
    const key = /^l\.(\w+)$/.exec(value)
    if (!/^\w+$/.test(pattern) || !key) throw new Error(`${what}.label: unexpected arm ${JSON.stringify(`${pattern} => ${value}`)}`)
    labelOf.set(pattern, arbText(key[1], `${what}.label`))
  }
  const members = new Set(values.map((v) => v.member))
  const extra = [...labelOf.keys()].filter((m) => !members.has(m))
  if (extra.length > 0) throw new Error(`${what}.label: arms for unknown members ${extra.join(', ')}`)
  return values.map(({ member, id, hex }) => {
    const label = labelOf.get(member)
    if (label === undefined) throw new Error(`${what}.label: no arm for ${member}`)
    return { id, label, ...(hex === undefined ? {} : { hex }) }
  })
}
