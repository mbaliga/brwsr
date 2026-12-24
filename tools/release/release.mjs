#!/usr/bin/env node
// One release tool for every app. No dependencies. The same file sits in each app's repo: change it in
// mbaliga/asystemofcells/release-kit first, then copy it out.
//
//   node tools/release/release.mjs check [--base origin/main]   is the changelog, the version and app.json in order?
//   node tools/release/release.mjs cut 1.3.0                    turn "Unreleased" into 1.3.0 and raise the version and build number
//   node tools/release/release.mjs notes [1.3.0]                print one version's notes
//   node tools/release/release.mjs version                      print "1.3.0 50"
import fs from 'node:fs'
import path from 'node:path'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

export const STATES = ['released', 'testing', 'building', 'none']
const SEMVER = /^\d+\.\d+(\.\d+)?(-[0-9a-z.]+)?$/i, DAY = /^\d{4}-\d\d-\d\d$/

/* CHANGELOG.md: "## Unreleased", then "## 1.2.0 (49) - 2026-08-23", newest first, one "- " line per change. */
export function parse(md) {
  const out = [], bad = []
  let at = null
  for (const [n, line] of md.split(/\r?\n/).entries()) {
    const h = line.match(/^## +(.+?)\s*$/)
    if (h) {
      const m = h[1].match(/^(\S+) \((\d+)\) - (\S+)$/)
      if (/^unreleased$/i.test(h[1])) at = { version: null, notes: [] }
      else if (m && SEMVER.test(m[1]) && DAY.test(m[3])) at = { version: m[1], code: +m[2], date: m[3], notes: [] }
      else { bad.push(`line ${n + 1}: "${line}" should read "## 1.2.0 (49) - 2026-08-23" or "## Unreleased"`); at = null; continue }
      out.push(at)
    } else if (at && /^- /.test(line)) at.notes.push(line.slice(2).trim())
    else if (at && /^  +\S/.test(line) && at.notes.length) at.notes[at.notes.length - 1] += ' ' + line.trim()
    else if (at && line.trim()) bad.push(`line ${n + 1}: every change is one line that starts with "- "`)
  }
  return { versions: out, bad }
}

const bigger = (a, b) => { const p = (v) => v.split('-')[0].split('.').map(Number); const [x, y] = [p(a), p(b)]; for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0); return !a.includes('-') && b.includes('-') }

/* app.json "version": { file, name, code }: two patterns, each with the value in brackets. Leave it out if CI makes the number up. */
export function readVersion(app, read) {
  if (!app.version) return null
  const s = read(app.version.file), g = (re) => (s.match(new RegExp(re)) || [])[1]
  return { version: g(app.version.name), code: +g(app.version.code) }
}

export function problems(app, md, now) {
  const { versions, bad } = parse(md), rel = versions.filter((v) => v.version)
  if (versions[0]?.version !== null) bad.push('CHANGELOG.md starts with "## Unreleased", so the next change has a place to go')
  if (versions.filter((v) => !v.version).length > 1) bad.push('only one Unreleased part')
  for (const [i, v] of rel.entries()) {
    if (!v.notes.length) bad.push(`${v.version}: say what changed`)
    const older = rel[i + 1]; if (!older) continue
    if (!bigger(v.version, older.version)) bad.push(`${v.version} must be higher than ${older.version}. Every build people get has its own version`)
    if (v.code <= older.code) bad.push(`${v.version}: build number ${v.code} must be higher than ${older.code}`)
    if (v.date < older.date) bad.push(`${v.version}: dated before ${older.version}`)
  }
  for (const v of versions) for (const n of v.notes) if (/[\u2013\u2014]/.test(n)) bad.push(`"${n.slice(0, 40)}...": no long dashes`)
  if (now && rel[0] && (now.version !== rel[0].version || now.code !== rel[0].code)) bad.push(`the app says ${now.version} (${now.code}) and CHANGELOG.md says ${rel[0].version} (${rel[0].code})`)
  if (!app.slug || !app.name || !/^[\w.-]+\/[\w.-]+$/.test(app.repo || '')) bad.push('release/app.json needs slug, name and repo')
  if (app.next && rel.some((v) => v.version === app.next)) bad.push(`next is ${app.next}, which is already out`)
  for (const p of app.platforms || []) {
    if (!STATES.includes(p.state)) bad.push(`${p.id}: state is ${STATES.join(', ')}`)
    if (!p.source) bad.push(`${p.id}: say where this comes from ("source")`)
    if (['building', 'none'].includes(p.state) && (p.links || []).length) bad.push(`${p.id}: nothing to download yet, so no link`)
    if (['released', 'testing'].includes(p.state) && !(p.links || []).length) bad.push(`${p.id}: ${p.state} needs a link`)
  }
  for (const x of [...(app.roadmap || []), ...(app.issues || [])]) if (!x.title || !x.source) bad.push(`"${x.title}": needs a title and a source`)
  for (const x of app.issues || []) if (x.fixed && x.fixed !== 'next' && !rel.some((v) => v.version === x.fixed)) bad.push(`"${x.title}": fixed is "next" or a version in CHANGELOG.md`)
  return bad
}

/* A change to the app comes with a line in CHANGELOG.md, or a commit that says "Changelog: none, <why>". */
export function missingLine(app, files, messages) {
  const touched = files.filter((f) => (app.code || []).some((c) => f.startsWith(c)))
  if (!touched.length || files.includes('CHANGELOG.md') || /^changelog: none, \S/im.test(messages)) return ''
  return `${touched[0]}${touched.length > 1 ? ` and ${touched.length - 1} more` : ''} changed without a line under "Unreleased" in CHANGELOG.md. If people won't notice, put "Changelog: none, <why>" in the commit message.`
}

export function cut(app, md, version, code, date) {
  const { versions } = parse(md), next = versions[0], last = versions.find((v) => v.version)
  if (next?.version !== null || !next.notes.length) throw new Error('there is nothing under Unreleased to release')
  if (!SEMVER.test(version)) throw new Error('versions look like 1.3.0')
  if (last && !bigger(version, last.version)) throw new Error(`${version} must be higher than ${last.version}`)
  return md.replace(/^## +unreleased[ \t]*$/im, `## Unreleased\n\n## ${version} (${code}) - ${date}`)
}

/* Play takes 500 characters. Whole lines only. */
export const playNotes = (notes, max = 500) => { let s = ''; for (const n of notes) { const t = s ? s + '\n' + n : n; if (t.length > max) break; s = t } return s }

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..'), at = (f) => path.join(root, f), read = (f) => fs.readFileSync(at(f), 'utf8')
  const git = (...a) => execFileSync('git', a, { cwd: root, encoding: 'utf8' })
  const [cmd, ...rest] = process.argv.slice(2), stop = (m) => { console.error(m); process.exit(1) }
  const app = JSON.parse(read('release/app.json')), md = read('CHANGELOG.md'), now = readVersion(app, read)
  const rel = parse(md).versions.filter((v) => v.version)
  if (cmd === 'check') {
    const bad = problems(app, md, now), b = rest.indexOf('--base')
    if (b >= 0) {
      const from = git('merge-base', rest[b + 1], 'HEAD').trim()
      const m = missingLine(app, git('diff', '--name-only', from, 'HEAD').split('\n').filter(Boolean), git('log', '--format=%B', `${from}..HEAD`)); if (m) bad.push(m)
    }
    bad.forEach((m) => console.error((process.env.GITHUB_ACTIONS ? '::error::' : '') + m))
    if (bad.length) process.exit(1)
    console.log(`${app.name}: ${rel[0] ? `${rel[0].version} (${rel[0].code})` : 'no version out yet'}, ${parse(md).versions[0].notes.length} changes waiting for the next one`)
  } else if (cmd === 'cut') {
    const v = rest[0], code = rest[1] ? +rest[1] : Math.max(now?.code || 0, rel[0]?.code || 0) + 1, day = new Date().toISOString().slice(0, 10)
    let out; try { out = cut(app, md, v || '', code, day) } catch (e) { stop(e.message) }
    fs.writeFileSync(at('CHANGELOG.md'), out)
    if (app.version) {
      const f = app.version.file, swap = (s, re, to) => s.replace(new RegExp(re), (all, old) => all.replace(old, to))
      fs.writeFileSync(at(f), swap(swap(read(f), app.version.name, v), app.version.code, String(code)))
    }
    for (const x of app.issues || []) if (x.fixed === 'next') x.fixed = v
    if (app.next) delete app.next
    fs.writeFileSync(at('release/app.json'), JSON.stringify(app, null, 2) + '\n')
    const notes = parse(out).versions.find((x) => x.version === v).notes
    if (app.playNotes) { const f = path.join(app.playNotes, code + '.txt'); fs.mkdirSync(path.dirname(at(f)), { recursive: true }); fs.writeFileSync(at(f), playNotes(notes) + '\n'); if (playNotes(notes) !== notes.join('\n')) console.log(`${f}: Play takes 500 characters, so the last lines were left out. Shorten it by hand if one of them matters.`) }
    console.log(`${app.name} ${v} (${code}) is ready to review.`)
  } else if (cmd === 'notes') {
    const v = rest[0] ? rel.find((x) => x.version === rest[0]) : rel[0]; if (!v) stop('no such version in CHANGELOG.md')
    console.log(v.notes.map((n) => '- ' + n).join('\n'))
  } else if (cmd === 'version') { if (!rel[0]) stop('no version in CHANGELOG.md yet'); console.log(`${rel[0].version} ${rel[0].code}`) }
  else stop('check, cut, notes or version')
}
