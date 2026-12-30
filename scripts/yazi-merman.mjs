import { readFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { detectMermaidDiagram } from './detect.js'
import { prepareDiagram } from './markdown.js'

// Merman 不识别 ER 图；将关系两端的基数按源、目标顺序放在连线标签里。
function erFlowchart(source) {
  const lines = source.split(/\r?\n/).map(line => line.trim()).filter(line => line && !line.startsWith('%%'))
  if (lines[0] !== 'erDiagram') return
  const count = { '||': '1', '|o': '0..1', 'o|': '0..1', '}o': '0..*', 'o{': '0..*', '}|': '1..*', '|{': '1..*' }
  const edges = lines.slice(1).map(line => {
    const match = /^(\w+)\s+(\|\||\|o|\}o|\}\|)(--|\.\.)(\|\||o\||o\{|\|\{)\s+(\w+)\s*:\s*(?:"([^"|]+)"|([^"|]+))$/.exec(line)
    if (!match) throw new Error(`Unsupported ER syntax: ${line}`)
    const [, from, left, link, right, to, quoted, label] = match
    const relation = `${count[left]} ${quoted ?? label} ${count[right]}`
    return link === '--' ? `${from} ---|${relation}| ${to}` : `${from} -. ${relation} .- ${to}`
  })
  return ['flowchart TB', ...edges].join('\n')
}

function previewColors(theme) {
  const config = process.env.XDG_CONFIG_HOME || join(homedir(), '.config')
  try {
    return JSON.parse(readFileSync(join(config, 'yazi/mermaid-palette.json'), 'utf8'))
  } catch {
    return theme === 'light'
      ? { primary: '#24292f', muted: '#687681', secondary: '#12695e', group: '#6541a5', text: '#24292f', request: '#12695e', response: '#934c17' }
      : { group: '#b69ce3' }
  }
}

const [, , width, theme, path] = process.argv
try {
  const raw = readFileSync(path, 'utf8')
  const er = erFlowchart(raw)
  const source = er ?? raw
  const kind = detectMermaidDiagram(source)
  if (!kind) throw new Error('Unsupported Mermaid diagram')
  const colors = previewColors(theme)
  // ER 关系的基数和标签共用一条连线；压缩布局会让分支绕线穿过标签。
  const columns = er ? undefined : Math.min(120, Math.max(1, Number(width)))
  const { text } = prepareDiagram(kind, source, { colors }, columns)
  const diagram = text.chunks.map(({ text: value, fg }) => {
    const clean = value.replace(/[\x00-\x09\x0b-\x1f\x7f-\x9f]/g, '')
    if (!fg) return clean
    const rgb = [fg.r, fg.g, fg.b].map(channel => Math.round(channel * 255))
    return `\x1b[38;2;${rgb.join(';')}m${clean}\x1b[0m`
  }).join('')
  console.log(diagram)
} catch (error) {
  console.error(`Merman: ${error.message}`)
  process.exitCode = 1
}
