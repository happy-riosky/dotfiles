import assert from "node:assert/strict"
import { test } from "node:test"
import { createHistory, duration, startLabel } from "../home/.config/opencode/tui-plugins/shell-times/history.mjs"

function shell(id, sessionID = "ses_a") {
  return { id, command: "sleep 5\nprintf done", metadata: { sessionID }, status: "running", time: { started: 1000 } }
}

test("running elapsed time increases and completed elapsed time stays fixed", () => {
  const history = createHistory()
  const command = shell("sh_a")
  history.observe(command)
  assert.equal(duration(command.time, 2000), "1.0s")
  assert.equal(duration(command.time, 5000), "4.0s")
  const finished = history.finish({ id: command.id, status: "exited", exit: 0 }, 6123)
  assert.equal(duration(finished.time, 9000), "5.1s")
  assert.equal(duration(finished.time, 11000), "5.1s")
  assert.equal(finished.status, "exited")
})

test("terminal events preserve status, exit code, and session ownership", () => {
  const history = createHistory()
  for (const [status, exit] of [["exited", 2], ["timeout", undefined], ["killed", undefined]]) {
    history.observe(shell(status, "ses_b"))
    const outcome = { id: status, status, exit }
    const row = history.finish(outcome, 2000)
    assert.equal(row.sessionID, "ses_b")
    assert.equal(row.status, status)
    assert.equal(row.exit, exit)
    assert.equal(history.finish(outcome, 3000), undefined)
  }
  history.observe(shell("sh_without_session", null))
  assert.equal(history.finish({ id: "sh_without_session", status: "exited" }, 2000), undefined)
  history.observe(shell("sh_removed"))
  history.forget("sh_removed")
  assert.equal(history.finish({ id: "sh_removed", status: "exited" }, 2000), undefined)
})

test("elapsed time handles clock skew and long commands", () => {
  assert.equal(duration({ started: 1000 }, 900), "0.0s")
  assert.equal(duration({ started: 0 }, 61999), "1m 1s")
  assert.equal(duration({ started: 0 }, 3661000), "1h 1m 1s")
})

test("start labels show the local start time in 24-hour format", () => {
  const started = new Date(2026, 11, 28, 13, 24, 5).getTime()
  assert.equal(startLabel(started), "13:24:05")
})
