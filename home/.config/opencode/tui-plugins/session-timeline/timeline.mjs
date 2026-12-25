const clock = new Intl.DateTimeFormat("en-GB", { timeStyle: "medium", hourCycle: "h23" })
const calendar = new Intl.DateTimeFormat("sv-SE", { dateStyle: "short" })
const graphemes = new Intl.Segmenter(undefined, { granularity: "grapheme" })

export function truncateMiddle(text, columns, width) {
  if (width(text) <= columns) return text
  const available = columns - width("…")
  if (available < 0) return ""

  const parts = Array.from(graphemes.segment(text), ({ segment }) => segment)
  let start = ""
  let end = ""
  let left = Math.ceil(available / 2)
  let right = available - left
  for (const part of parts) {
    const size = width(part)
    if (size > left) break
    start += part
    left -= size
  }
  right += left
  for (let i = parts.length - 1; i >= 0; i--) {
    const part = parts[i]
    const size = width(part)
    if (size > right) break
    end = part + end
    right -= size
  }
  return `${start}…${end}`
}

export function elapsed(created, now) {
  const seconds = Math.max(0, Math.floor((now - created) / 1000))
  const days = Math.floor(seconds / 86400)
  const hours = Math.floor(seconds / 3600) % 24
  const minutes = Math.floor(seconds / 60) % 60
  if (days) return `${days}d${hours ? `${hours}h` : ""} ago`
  if (hours) return `${hours}h${minutes ? `${minutes}m` : ""} ago`
  if (minutes) return `${minutes}m${seconds % 60 ? `${seconds % 60}s` : ""} ago`
  return `${seconds}s ago`
}

export function latestHumanInput(messages = []) {
  let latest
  for (const message of messages) {
    if (message.type === "user" && (latest === undefined || message.time.created > latest)) {
      latest = message.time.created
    }
  }
  return latest
}

export function timelineDuration(messages = [], now, running, sessionCreated) {
  if (running) {
    const start = latestHumanInput(messages)
    return start === undefined ? undefined : elapsed(start, now).slice(0, -4)
  }
  let start = sessionCreated ?? Infinity
  let end = -Infinity
  for (const message of messages) {
    if (message.type !== "user" && message.type !== "assistant") continue
    start = Math.min(start, message.time.created)
    end = Math.max(end, message.time.completed ?? message.time.created)
  }
  return end === -Infinity ? undefined : elapsed(start, end).slice(0, -4)
}

export function timelineHeader(messages, now, running, started) {
  const fields = []
  if (started !== undefined) fields.push(`Started ${calendar.format(started)} ${clock.format(started)}`)
  const total = running && started !== undefined
    ? elapsed(started, now).slice(0, -4)
    : timelineDuration(messages, now, false, started)
  if (total !== undefined) fields.push(`Total ${total}`)
  const turn = running ? timelineDuration(messages, now, true) : undefined
  if (turn !== undefined) fields.push(`Elapsed ${turn}`)
  return fields.join(" · ")
}

export function timeline(messages = []) {
  return buildTimeline(messages, false)
}

export function timelineHistory(messages = []) {
  return buildTimeline(messages, true)
}

function buildTimeline(messages, detailed) {
  const groups = []
  for (const message of [...messages].sort((a, b) => a.time.created - b.time.created)) {
    let text
    if (message.type === "user") {
      text = message.text.trim() ? message.text : message.files?.length ? "Attachment" : ""
    } else if (message.type === "assistant") {
      text = message.content.filter((part) => part.type === "text").map((part) => part.text).join(detailed ? "\n\n" : " ")
    } else {
      continue
    }

    const summary = detailed ? text.trim() : text.replace(/\s+/g, " ").trim()
    if (!summary) continue

    const date = calendar.format(message.time.created)
    if (groups.at(-1)?.date !== date) groups.push({ date, rows: [] })
    groups.at(-1).rows.push({
      created: message.time.created,
      time: clock.format(message.time.created),
      author: message.type === "user" ? "human" : "agent",
      ...(detailed ? { id: message.id, content: text } : { summary }),
    })
  }
  return groups
}
