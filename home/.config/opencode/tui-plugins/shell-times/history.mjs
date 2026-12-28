const clock = new Intl.DateTimeFormat("en-GB", { timeStyle: "medium", hourCycle: "h23" })

export function createHistory() {
  const running = new Map()
  return {
    observe(shell) {
      const sessionID = shell.metadata.sessionID
      if (shell.status !== "running" || typeof sessionID !== "string") return
      running.set(shell.id, { id: shell.id, sessionID, command: shell.command, time: shell.time })
    },
    finish(event, completed) {
      const shell = running.get(event.id)
      if (!shell) return
      running.delete(event.id)
      return { ...shell, status: event.status, exit: event.exit, time: { ...shell.time, completed } }
    },
    forget(id) {
      running.delete(id)
    },
  }
}

export function duration(time, now) {
  const seconds = Math.floor(Math.max(0, (time.completed ?? now) - time.started) / 100) / 10
  if (seconds < 60) return `${seconds.toFixed(1)}s`
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor(seconds / 60) % 60
  return `${hours ? `${hours}h ` : ""}${minutes}m ${Math.floor(seconds % 60)}s`
}

export function startLabel(started) {
  return clock.format(started)
}
