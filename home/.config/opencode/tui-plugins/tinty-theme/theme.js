// Follow tinty with a fixed v2 theme name. OpenCode v2 rediscovers custom
// themes on SIGUSR2; emit the local event when this client's scheme changes.
// OCV has separate config/data roots but shares this code.

import fs from "node:fs"
import path from "node:path"

export const POLL_MS = 3000
export const THEME_NAME = "tinty-current"
const PREFIX = "tinty-"
const DEFAULT_ACCENT = "0a"

const configRoot = () => process.env.XDG_CONFIG_HOME || `${process.env.HOME}/.config`
const dataRoot = () => process.env.XDG_DATA_HOME || `${process.env.HOME}/.local/share`

// OCV's compiled channel is "ocv"; official OpenCode and development builds
// use the official config root. Keeping generated themes separate prevents
// the two CLIs from rewriting each other's runtime files.
export function productForChannel(channel) {
  return channel === "ocv" ? "ocv" : "opencode"
}

export function parseSchemeId(id) {
  const match = /^(base16|base24|tinted8)-(.+)$/.exec(String(id || "").trim())
  return match ? { system: match[1], slug: match[2] } : undefined
}

export function parseAccentSlot(raw) {
  const slot = String(raw || "").trim().toLowerCase()
  return /^0[89a-f]$/.test(slot) ? slot : DEFAULT_ACCENT
}

// Only used to identify legacy generated files for cleanup. v2 always selects
// THEME_NAME and reloads its contents when the scheme or accent changes.
export function themeNameFor(parsed, accent = DEFAULT_ACCENT) {
  const slug = String(parsed.slug).toLowerCase().replace(/[^a-z0-9-]+/g, "-")
  return `${PREFIX}${parsed.system}-${slug}-a${accent}`
}

export function parsePalette(yaml) {
  const palette = {}
  for (const match of String(yaml).matchAll(/^\s*base([0-9a-fA-F]{2})\s*:\s*["']?#([0-9a-fA-F]{6})["']?/gm)) {
    palette[`base${match[1].toLowerCase()}`] = `#${match[2].toLowerCase()}`
  }
  return Object.keys(palette).length === 16 ? palette : undefined
}

// Map base16 onto OpenCode's v1-compatible theme document. dark/light carry
// the same colors; diff backgrounds are pre-blended opaque for stable glyphs.
export function buildTheme(palette, accent = DEFAULT_ACCENT) {
  const c = (key) => palette[key]
  const anchor = c(`base${accent}`)
  const luminance = (key) => {
    const h = palette[key].slice(1)
    const part = (i) => Number.parseInt(h.slice(i, i + 2), 16)
    return (2126 * part(0) + 7152 * part(2) + 722 * part(4)) / 10000
  }
  const alpha = luminance("base00") >= 128 ? 0.15 : 0.6
  const mix = (baseKey, accentKey, blend) => {
    const b = palette[baseKey].slice(1)
    const x = palette[accentKey].slice(1)
    const part = (i) =>
      Math.round(Number.parseInt(x.slice(i, i + 2), 16) * blend + Number.parseInt(b.slice(i, i + 2), 16) * (1 - blend))
        .toString(16)
        .padStart(2, "0")
    return `#${part(0)}${part(2)}${part(4)}`
  }
  const pair = (value) => ({ dark: value, light: value })
  const entries = {
    primary: c("base0d"),
    // Agent badges must remain scheme-yellow regardless of the accent slot.
    secondary: c("base0a"),
    accent: anchor,
    error: c("base08"),
    warning: c("base09"),
    success: c("base0b"),
    info: c("base0c"),
    text: c("base05"),
    textMuted: c("base04"),
    background: c("base00"),
    backgroundPanel: c("base01"),
    backgroundElement: c("base02"),
    border: c("base02"),
    borderActive: c("base04"),
    borderSubtle: c("base01"),
    diffAdded: c("base0b"),
    diffRemoved: c("base08"),
    diffContext: c("base04"),
    diffHunkHeader: c("base0d"),
    diffHighlightAdded: c("base0b"),
    diffHighlightRemoved: c("base08"),
    diffAddedBg: mix("base00", "base0b", alpha),
    diffRemovedBg: mix("base00", "base08", alpha),
    diffContextBg: c("base01"),
    diffLineNumber: c("base04"),
    diffAddedLineNumberBg: mix("base01", "base0b", alpha),
    diffRemovedLineNumberBg: mix("base01", "base08", alpha),
    markdownText: c("base05"),
    markdownHeading: c("base0e"),
    markdownLink: c("base0d"),
    markdownLinkText: c("base0c"),
    markdownCode: c("base0b"),
    markdownBlockQuote: anchor,
    markdownEmph: anchor,
    markdownStrong: c("base09"),
    markdownHorizontalRule: c("base04"),
    markdownListItem: c("base0d"),
    markdownListEnumeration: c("base0c"),
    markdownImage: c("base0d"),
    markdownImageText: c("base0c"),
    markdownCodeBlock: c("base05"),
    syntaxComment: c("base04"),
    syntaxKeyword: c("base0e"),
    syntaxFunction: c("base0d"),
    syntaxVariable: c("base08"),
    syntaxString: c("base0b"),
    syntaxNumber: c("base09"),
    syntaxType: c("base0a"),
    syntaxOperator: c("base0c"),
    syntaxPunctuation: c("base05"),
  }
  return {
    $schema: "https://opencode.ai/theme.json",
    theme: Object.fromEntries(Object.entries(entries).map(([key, value]) => [key, pair(value)])),
  }
}

// Cleanup predicate for legacy per-scheme/accent files. The exact-slot tail
// keeps sibling schemes such as tango and tango-adapted intact.
export function isStaleThemeFile(base, currentFile, file) {
  if (!file.endsWith(".json")) return false
  const stem = file.slice(0, -5)
  if (stem === base) return true
  if (!stem.startsWith(`${base}-a`)) return false
  return file !== currentFile && /^0[89a-f]$/.test(stem.slice(base.length + 2))
}

function readSchemeTheme() {
  const dataDir = `${dataRoot()}/tinted-theming/tinty`
  let id
  try {
    id = fs.readFileSync(path.join(dataDir, "current_scheme"), "utf8")
  } catch {
    return undefined
  }
  const parsed = parseSchemeId(id)
  if (!parsed) return undefined
  let yaml
  try {
    yaml = fs.readFileSync(path.join(dataDir, "repos", "schemes", parsed.system, `${parsed.slug}.yaml`), "utf8")
  } catch {
    return undefined
  }
  let accent = DEFAULT_ACCENT
  try {
    accent = parseAccentSlot(fs.readFileSync(`${configRoot()}/tinted-theming/tinty/accent-slot`, "utf8"))
  } catch {}
  const palette = parsePalette(yaml)
  return palette
    ? { id: id.trim(), name: themeNameFor(parsed, accent), theme: buildTheme(palette, accent) }
    : undefined
}

function writeIfChanged(file, text) {
  try {
    if (fs.readFileSync(file, "utf8") === text) return
  } catch {}
  fs.mkdirSync(path.dirname(file), { recursive: true })
  fs.writeFileSync(file, text)
}

export function applyTheme(product, state = {}) {
  const scheme = readSchemeTheme()
  let key
  let text
  if (scheme) {
    key = scheme.name
    text = `${JSON.stringify(scheme.theme, null, 2)}\n`
  } else {
    // A generated fallback keeps tinty optional without selecting a missing
    // theme on fresh installations or writing through a managed symlink.
    key = "catppuccin-frappe-yellow"
    try {
      text = fs.readFileSync(`${configRoot()}/opencode/themes/${key}.json`, "utf8")
    } catch {
      return false
    }
  }

  const activeConfigDir = process.env.OPENCODE_CONFIG_DIR || `${configRoot()}/${product}`
  const themesDir = `${activeConfigDir}/themes`
  const changed = state.applied !== key
  writeIfChanged(path.join(themesDir, `${THEME_NAME}.json`), text)
  state.applied = key
  // Each client tracks its own scheme: another client may already have written
  // the shared file, but this client still needs to rediscover its contents.
  // Emit locally so OCV builds without this listener are not terminated.
  if (changed) process.emit("SIGUSR2")

  if (scheme) {
    const base = scheme.name.slice(0, -4)
    try {
      for (const file of fs.readdirSync(themesDir)) {
        if (isStaleThemeFile(base, "", file)) fs.rmSync(path.join(themesDir, file), { force: true })
      }
    } catch {}
  }
  return true
}
