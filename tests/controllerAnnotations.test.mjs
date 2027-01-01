// Nextcloud treats a controller action as admin-only unless it finds @NoAdminRequired. It reads docblock
// annotations only when each stands on its own line, so a one-line "/** @NoAdminRequired ... */" is ignored
// and every non-admin user gets 403 (issue #7).
import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, readdirSync } from 'node:fs'

const dir = new URL('../lib/Controller/', import.meta.url)

// The expression ControllerMethodReflector uses, for one annotation.
const recognised = /^[ \t]+\*[ \t]+@NoAdminRequired/m

// Every action of every controller, with the comment and attributes written directly above it.
function actions() {
  const out = []
  for (const file of readdirSync(dir).filter((f) => f.endsWith('.php'))) {
    const src = readFileSync(new URL(file, dir), 'utf8').replace(/\r\n/g, '\n')
    const re = /((?:[ \t]*\/\*\*(?:(?!\*\/)[\s\S])*\*\/\n)?(?:[ \t]*#\[[^\n]*\]\n)*)[ \t]*public function (\w+)/g
    for (const [, above, name] of src.matchAll(re)) {
      if (name !== '__construct') out.push({ id: `${file}::${name}`, above })
    }
  }
  return out
}

test('every controller action is open to normal users in a way Nextcloud can read', () => {
  const all = actions()
  assert.ok(all.length >= 40, `only found ${all.length} actions`)
  const adminOnly = all.filter((a) => !recognised.test(a.above) && !/#\[NoAdminRequired\]/.test(a.above)).map((a) => a.id)
  assert.deepEqual(adminOnly, [])
})
