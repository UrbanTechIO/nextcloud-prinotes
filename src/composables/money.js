/**
 * Money blocks, shared with the Android app. Saved in the note as
 *   "money": { "<id>": { "name", "currency", "start", "entries": [ {"id","date","desc","cents","out"} ] } }
 * and in the text as an embed `{ "money": "<id>" }`. Amounts are whole cents so sums are exact.
 */

/** The largest amount accepted (in cents). */
export const MAX_CENTS = 100000000000000

/** A typed amount ("1,250.50") as cents; null unless it is plain, not negative, with at most two decimals. */
export function parseAmount(text) {
  const m = /^(\d{1,12})(?:\.(\d{1,2}))?$/.exec(String(text ?? '').trim().replace(/,/g, ''))
  if (!m) return null
  const cents = Number(m[1]) * 100 + Number((m[2] ?? '').padEnd(2, '0'))
  return cents <= MAX_CENTS ? cents : null
}

/** 125050 becomes "1,250.50", 24500 becomes "245". */
export function formatCents(cents) {
  const v = Math.abs(cents)
  const whole = String(Math.floor(v / 100)).replace(/\B(?=(\d{3})+(?!\d))/g, ',')
  const rest = v % 100
  return `${cents < 0 ? '-' : ''}${whole}${rest === 0 ? '' : '.' + String(rest).padStart(2, '0')}`
}

export function balanceCents(block) {
  return block.entries.reduce((sum, e) => sum + (e.out ? -e.cents : e.cents), block.start)
}

/** A block read from a note, keeping what makes sense. */
export function cleanBlock(raw) {
  const r = raw && typeof raw === 'object' ? raw : {}
  const entries = []
  for (const e of Array.isArray(r.entries) ? r.entries : []) {
    if (!e || typeof e.id !== 'string' || typeof e.cents !== 'number' || e.cents < 0 || e.cents > MAX_CENTS) continue
    entries.push({
      id: e.id,
      date: typeof e.date === 'string' ? e.date : '',
      desc: typeof e.desc === 'string' ? e.desc : '',
      cents: Math.round(e.cents),
      out: e.out !== false,
    })
  }
  return {
    name: typeof r.name === 'string' ? r.name : 'Money',
    currency: typeof r.currency === 'string' ? r.currency : '',
    start: typeof r.start === 'number' && Math.abs(r.start) <= MAX_CENTS ? Math.round(r.start) : 0,
    entries,
  }
}

/** The block with [entry] added, or replaced when a line with its id is there. */
export function withEntry(block, entry) {
  const known = block.entries.some((e) => e.id === entry.id)
  return { ...block, entries: known ? block.entries.map((e) => (e.id === entry.id ? entry : e)) : [...block.entries, entry] }
}

export function withoutEntry(block, id) {
  return { ...block, entries: block.entries.filter((e) => e.id !== id) }
}

export function newEntryId() {
  const bytes = new Uint8Array(6)
  globalThis.crypto.getRandomValues(bytes)
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('')
}

export function dateText(d) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']

/** "2026-11-28" shown as "28 Nov". */
export function shortDate(date) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(date))
  return m && MONTHS[Number(m[2]) - 1] ? `${Number(m[3])} ${MONTHS[Number(m[2]) - 1]}` : ''
}
