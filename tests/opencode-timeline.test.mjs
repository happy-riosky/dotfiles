import assert from "node:assert/strict"
import { test } from "node:test"
import { elapsed, latestHumanInput, timeline, timelineDuration, timelineHeader, timelineHistory, truncateMiddle } from "../home/.config/opencode/tui-plugins/session-timeline/timeline.mjs"

process.env.TZ = "Asia/Shanghai"

test("dialog header shows local start time and total, plus current-turn elapsed only while running", () => {
  const started = Date.parse("2026-12-25T01:00:00Z")
  const messages = [message("user", "2026-12-25T01:01:00Z")]
  const now = Date.parse("2026-12-25T01:02:05Z")
  assert.equal(timelineHeader(messages, now, true, started),
    "Started 2026-12-25 09:00:00 · Total 2m5s · Elapsed 1m5s")
  assert.equal(timelineHeader(messages, now, false, started),
    "Started 2026-12-25 09:00:00 · Total 1m")
})

function message(type, time, fields = {}) {
  return { type, time: { created: Date.parse(time) }, ...fields }
}

test("shows local creation times to the second, grouped by local date", () => {
  const messages = [
    message("assistant", "2026-12-25T16:00:08Z", {
      content: [{ type: "text", text: "  Done.\nAll checks passed.  " }],
    }),
    message("user", "2026-12-25T15:59:07Z", { text: "Check the install" }),
  ]
  assert.deepEqual(timeline(messages), [
    { date: "2026-12-25", rows: [{ created: messages[1].time.created, time: "23:59:07", author: "human", summary: "Check the install" }] },
    { date: "2026-12-26", rows: [{ created: messages[0].time.created, time: "00:00:08", author: "agent", summary: "Done. All checks passed." }] },
  ])
})

test("shows each node's age against the same clock when requested", () => {
  const at = "2026-12-25T01:02:03Z"
  const now = Date.parse(at) + 1000 * (60 * 63 + 5)
  const messages = [
    message("user", at, { text: "Check the install" }),
    message("assistant", "2026-12-25T02:05:04Z", { content: [{ type: "text", text: "Done" }] }),
  ]
  const rows = timeline(messages)[0].rows
  assert.deepEqual(rows.map((row) => elapsed(row.created, now)), ["1h3m ago", "4s ago"])
  assert.equal(elapsed(rows[1].created, now + 1000), "5s ago")
})

test("formats elapsed time without zero-valued trailing units or negative ages", () => {
  assert.equal(elapsed(0, -1000), "0s ago")
  assert.equal(elapsed(0, 60_000), "1m ago")
  assert.equal(elapsed(0, 3_600_000), "1h ago")
  assert.equal(elapsed(0, 86_400_000 + 3_600_000), "1d1h ago")
})

test("measures the current turn from the most recent human input, not the latest agent reply", () => {
  const latest = "2026-12-25T01:02:03Z"
  const reply = message("assistant", "2026-12-25T01:02:04Z")
  assert.equal(latestHumanInput([
    message("user", latest, { text: "", files: [{}] }),
    reply,
    message("user", "2026-12-25T01:01:00Z", { text: "Earlier" }),
  ]), Date.parse(latest))
  assert.equal(latestHumanInput([reply]), undefined)
})

test("shows total session duration when the agent is idle", () => {
  const messages = [
    message("user", "2026-12-25T01:00:00Z", { text: "Start" }),
    { type: "assistant", time: { created: Date.parse("2026-12-25T01:12:00Z"), completed: Date.parse("2026-12-25T02:03:04Z") } },
  ]
  const now = Date.parse("2026-12-25T02:20:00Z")
  assert.equal(timelineDuration(messages, now, false), "1h3m")
  assert.equal(timelineDuration(messages, now, true), "1h20m")
  assert.equal(timelineDuration(messages.slice(1), now, false, messages[0].time.created), "1h3m")
  assert.equal(timelineDuration([], Date.now(), false), undefined)
})

test("truncates in the middle by terminal columns without splitting graphemes", () => {
  const width = (text) => [...text].reduce((sum, char) =>
    sum + (/\p{Mark}/u.test(char) ? 0 : /[\p{Script=Han}\p{Emoji_Presentation}]/u.test(char) ? 2 : 1), 0)
  assert.equal(truncateMiddle("abcdefghi", 5, width), "ab…hi")
  assert.equal(truncateMiddle("你好世界再见", 5, width), "你…见")
  assert.equal(truncateMiddle("e\u0301abcdef🙂", 5, width), "e\u0301a…🙂")
  assert.equal(truncateMiddle("你好", 4, width), "你好")
  assert.equal(truncateMiddle("hello", 1, width), "…")
  assert.equal(truncateMiddle("hello", 0, width), "")
})

test("leaves out tool-only turns and other non-chat events", () => {
  const at = "2026-12-25T01:02:03Z"
  assert.deepEqual(timeline([
    message("agent-selected", at),
    message("assistant", at, { content: [{ type: "tool" }, { type: "reasoning", text: "Hidden" }] }),
  ]), [])
  assert.deepEqual(timeline(undefined), [])
})

test("keeps attachment-only prompts and updates as assistant text arrives", () => {
  const at = "2026-12-25T01:02:03Z"
  const prompt = message("user", at, { text: "", files: [{}] })
  const reply = message("assistant", at, { content: [] })
  assert.deepEqual(timeline([prompt, reply])[0].rows.map((row) => row.summary), ["Attachment"])
  reply.content = [{ type: "reasoning", text: "Hidden" }, { type: "text", text: "Hello" }, { type: "text", text: "world" }]
  assert.deepEqual(timeline([prompt, reply])[0].rows.map((row) => row.summary), ["Attachment", "Hello world"])
})

test("detailed history preserves message line breaks and groups by local date", () => {
  const older = message("user", "2026-12-24T01:02:03Z", { id: "a", text: "First\n\n  paragraph" })
  const reply = message("assistant", "2026-12-25T01:02:03Z", {
    id: "b", content: [{ type: "text", text: "New\ntext" }, { type: "tool" }, { type: "text", text: "Last" }],
  })
  const days = timelineHistory([reply, older])
  assert.deepEqual(days.map((day) => day.date), ["2026-12-24", "2026-12-25"])
  assert.deepEqual(days.flatMap((day) => day.rows.map(({ id, content }) => [id, content])), [
    ["a", "First\n\n  paragraph"], ["b", "New\ntext\n\nLast"],
  ])
})
