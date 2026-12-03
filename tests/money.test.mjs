// Run with: node --test tests/money.test.mjs
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { parseAmount, formatCents, balanceCents, cleanBlock, withEntry, withoutEntry, newEntryId, dateText, shortDate, MAX_CENTS } from '../src/composables/money.js'
import { buildNoteJson } from '../src/composables/noteContent.js'

const line = (id, cents, out = true) => ({ id, date: '2026-11-28', desc: 'x', cents, out })
const box = (entries = []) => ({ name: 'Cash box', currency: 'USD', start: 100000, entries })

test('typed amounts become cents, like on the phone', () => {
  assert.equal(parseAmount('245'), 24500)
  assert.equal(parseAmount('12.5'), 1250)
  assert.equal(parseAmount('12.05'), 1205)
  assert.equal(parseAmount('1,250.50'), 125050)
  assert.equal(parseAmount(' 80 '), 8000)
  assert.equal(parseAmount('0'), 0)
  for (const bad of ['', 'abc', '-5', '1.234', '1.2.3', '1e30', '99999999999999', '.', '12a', undefined]) {
    assert.equal(parseAmount(bad), null, String(bad))
  }
})

test('cents are shown the same way as on the phone', () => {
  assert.equal(formatCents(24500), '245')
  assert.equal(formatCents(1250), '12.50')
  assert.equal(formatCents(125050), '1,250.50')
  assert.equal(formatCents(100000000), '1,000,000')
  assert.equal(formatCents(-8000), '-80')
  assert.equal(formatCents(-5), '-0.05')
  assert.equal(formatCents(0), '0')
})

test('the balance is the start, minus out, plus in', () => {
  assert.equal(balanceCents(box([line('a', 24500), line('b', 5000, false), line('c', 1250)])), 100000 - 24500 + 5000 - 1250)
  assert.equal(balanceCents(box([line('a', 150000)])), -50000)
})

test('adding, editing and removing lines leaves the old block alone', () => {
  const b = box()
  const added = withEntry(b, line('a', 100))
  assert.equal(b.entries.length, 0)
  assert.equal(added.entries.length, 1)
  const edited = withEntry(added, line('a', 500))
  assert.equal(edited.entries.length, 1)
  assert.equal(edited.entries[0].cents, 500)
  assert.equal(withoutEntry(edited, 'a').entries.length, 0)
  assert.equal(withoutEntry(edited, 'zzz').entries.length, 1)
})

test('damaged data is read as far as it makes sense', () => {
  const b = cleanBlock({ name: 5, start: 'x', entries: [{ id: 'ok', cents: 100, out: true }, { cents: 100 }, { id: 'neg', cents: -3 }, 'junk'] })
  assert.equal(b.name, 'Money')
  assert.equal(b.currency, '')
  assert.equal(b.start, 0)
  assert.deepEqual(b.entries.map((e) => e.id), ['ok'])
  assert.equal(MAX_CENTS, 100000000000000)
  assert.equal(cleanBlock(undefined).entries.length, 0)
})

test('ids and dates', () => {
  assert.match(newEntryId(), /^[0-9a-f]{12}$/)
  assert.notEqual(newEntryId(), newEntryId())
  assert.equal(dateText(new Date(2026, 2, 7)), '2026-03-07')
  assert.equal(shortDate('2026-11-28'), '28 Nov')
  assert.equal(shortDate('nonsense'), '')
})

test('saving keeps the money blocks that are in the text and drops the rest', () => {
  const json = JSON.parse(buildNoteJson({
    delta: [{ insert: 'x\n' }, { insert: { money: 'm1' } }, { insert: '\n' }],
    images: {}, strokes: [],
    money: { m1: box(), gone: box() },
  }))
  assert.deepEqual(Object.keys(json.money), ['m1'])
  assert.equal('money' in JSON.parse(buildNoteJson({ delta: [{ insert: 'x\n' }], images: {}, strokes: [], money: { gone: box() } })), false)
})
