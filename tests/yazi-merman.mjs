import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs'
import { homedir, tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'

const data = process.env.XDG_DATA_HOME || join(homedir(), '.local/share')
const preview = join(data, 'yazi/merman/preview.mjs')

function render(t, source, width, theme, palette) {
  const dir = mkdtempSync(join(tmpdir(), 'yazi-merman-'))
  t.after(() => rmSync(dir, { recursive: true }))
  const path = join(dir, 'diagram.mmd')
  writeFileSync(path, source)
  if (palette) {
    mkdirSync(join(dir, 'yazi'))
    writeFileSync(join(dir, 'yazi/mermaid-palette.json'), JSON.stringify(palette))
  }
  return execFileSync(process.execPath, ['--disable-warning=ExperimentalWarning', preview, width, theme, path], {
    encoding: 'utf8', env: { ...process.env, XDG_CONFIG_HOME: dir },
  })
}

test('ER branches keep their layout when the preview pane narrows', t => {
  const er = `erDiagram
    SOURCE_CURSOR ||--o{ DISCOVERY_RUN : schedules
    DISCOVERY_RUN ||--o{ CANDIDATE : produces
    CANDIDATE }o--o{ WORKSTREAM : tracks
    WORKSTREAM ||--o{ ATTEMPT : executes
    WORKSTREAM ||--o{ REVIEW : receives
    ATTEMPT }o--|| SESSION : uses
    WORKSTREAM ||--o{ EVENT : records`
  const plain = width => render(t, er, width, 'dark').replace(/\x1b\[[\d;]+m/g, '')
  const narrow = plain(50)
  assert.equal(narrow, plain(100))
  assert.match(narrow, /1 executes 0\.\.\*[^\n]*1 records 0\.\.\*/)
  assert.match(narrow, /0\.\.\* uses 1/)
})

const sequence = `sequenceDiagram
      participant O as Orchestrator
      participant OP as OpenCode Service
      O->>OP: Create Session
      OP-->>O: Session ID`

function sequenceColors(out) {
  const colorOf = label => out.match(new RegExp(`\\x1b\\[38;2;([\\d;]+)m[^\\x1b]*${label}`))?.[1]
  return ['Orchestrator', 'Create Session', 'Session ID'].map(colorOf)
}

for (const theme of ['light', 'dark']) {
  test(`${theme} sequence preview distinguishes requests, responses and participants`, t => {
    const colors = sequenceColors(render(t, sequence, 80, theme))
    assert.ok(colors.every(Boolean), 'expected ANSI foreground colors on all three labels')
    assert.equal(new Set(colors).size, 3, `expected distinct colors, got ${colors.join(' / ')}`)
  })
}

test('sequence preview uses tinty colors regardless of terminal light detection', t => {
  const palette = { primary: '#5c6a72', request: '#8da101', response: '#f57d26' }
  for (const theme of ['light', 'dark']) {
    assert.deepEqual(sequenceColors(render(t, sequence, 80, theme, palette)), ['92;106;114', '141;161;1', '245;125;38'])
  }
})
