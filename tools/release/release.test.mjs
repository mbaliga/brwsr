import test from 'node:test'
import assert from 'node:assert/strict'
import { parse, problems, missingLine, cut, playNotes, readVersion } from './release.mjs'

const app = { slug: 'x', name: 'X', repo: 'a/x', code: ['app/'], platforms: [{ id: 'android', state: 'building', source: 's' }], roadmap: [], issues: [] }
const md = `# Changelog

## Unreleased

- A new thing.

## 1.1.0 (3) - 2026-02-01

- Two lines
  become one.

## 1.0.0 (2) - 2026-01-01

- First.
`
test('reads the changelog', () => {
  const { versions, bad } = parse(md)
  assert.deepEqual(bad, [])
  assert.deepEqual(versions.map((v) => v.version), [null, '1.1.0', '1.0.0'])
  assert.equal(versions[1].notes[0], 'Two lines become one.')
})
test('a clean repo has no problems', () => assert.deepEqual(problems(app, md, { version: '1.1.0', code: 3 }), []))
test('the app and the changelog must agree', () => assert.match(problems(app, md, { version: '1.1.0', code: 4 }).join(), /says 1\.1\.0 \(4\)/))
test('a version or a build number is never used twice', () => {
  assert.match(problems(app, md.replace('1.1.0 (3)', '1.0.0 (3)')).join(), /own version/)
  assert.match(problems(app, md.replace('1.1.0 (3)', '1.1.0 (2)')).join(), /build number/)
})
test('a heading that does not fit is named with its line', () => assert.match(problems(app, md.replace(' - 2026-02-01', '')).join(), /line 7/))
test('nothing to download means no link, and a link needs something behind it', () => {
  assert.match(problems({ ...app, platforms: [{ id: 'mac', state: 'building', source: 's', links: [{}] }] }, md).join(), /no link/)
  assert.match(problems({ ...app, platforms: [{ id: 'mac', state: 'testing', source: 's' }] }, md).join(), /needs a link/)
})
test('a change to the app needs a line, or a reason', () => {
  assert.match(missingLine(app, ['app/a.kt', 'app/b.kt'], ''), /and 1 more/)
  assert.equal(missingLine(app, ['app/a.kt', 'CHANGELOG.md'], ''), '')
  assert.equal(missingLine(app, ['README.md'], ''), '')
  assert.equal(missingLine(app, ['app/a.kt'], 'Tidy\n\nChangelog: none, only names changed'), '')
  assert.notEqual(missingLine(app, ['app/a.kt'], 'Changelog: none'), '')
})
test('cutting a version keeps an empty Unreleased on top', () => {
  const v = parse(cut(app, md, '1.2.0', 4, '2026-03-01')).versions
  assert.deepEqual(v.map((x) => [x.version, x.notes.length]), [[null, 0], ['1.2.0', 1], ['1.1.0', 1], ['1.0.0', 1]])
  assert.throws(() => cut(app, md, '1.1.0', 4, '2026-03-01'), /higher/)
  assert.throws(() => cut(app, md.replace('- A new thing.\n', ''), '1.2.0', 4, '2026-03-01'), /nothing/)
})
test('Play notes stop at 500 characters, on a whole line', () => { const s = playNotes(['a'.repeat(300), 'b'.repeat(150), 'c'.repeat(100)]); assert.equal(s.length, 451); assert.ok(!s.includes('c')) })
test('reads the version out of a Gradle file', () => assert.deepEqual(readVersion({ version: { file: 'f', name: 'versionName = "(.+?)"', code: 'versionCode = (\\d+)' } }, () => 'versionCode = 7\nversionName = "1.2.3"'), { version: '1.2.3', code: 7 }))
