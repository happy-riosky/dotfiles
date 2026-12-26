import { spawn } from "node:child_process"
import { readFileSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"
import { Plugin } from "@opencode/plugin"

// Settings → Alerts → Notifications writes attention.notifications in cli.json.
// Read it per event so toggling the setting applies without restarting the server.
function notificationsEnabled() {
  const configRoot = process.env.XDG_CONFIG_HOME || join(homedir(), ".config")
  try {
    const config = JSON.parse(readFileSync(join(configRoot, "opencode", "cli.json"), "utf8"))
    return config?.attention?.notifications === true
  } catch {
    return false
  }
}

function run(command, args) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { stdio: "ignore" })
    child.once("error", reject)
    child.once("exit", (code) => (code === 0 ? resolve() : reject(new Error(`${command} exited ${code}`))))
  })
}

export default Plugin.define({
  id: "riosky.notify",
  setup(ctx) {
    if (process.platform !== "darwin") return

    const bundle = {
      kitty: "net.kodelabs.kitty",
      WezTerm: "com.github.wez.wezterm",
      ghostty: "com.mitchellh.ghostty",
      alacritty: "org.alacritty",
      vscode: "com.microsoft.VSCode",
    }[process.env.TERM_PROGRAM] ?? (process.env.KITTY_WINDOW_ID ? "net.kodelabs.kitty" : undefined)
    const activate = bundle ? ["-activate", bundle] : []
    const seenQuestions = new Set()

    const getSession = async (sessionID) => {
      try {
        return await ctx.session.get({ sessionID })
      } catch {
        return undefined
      }
    }
    const send = async (group, message, sessionTitle) => {
      const titleArgs = sessionTitle
        ? ["-title", sessionTitle, "-subtitle", "opencode"]
        : ["-title", "opencode"]
      try {
        await run("terminal-notifier", ["-group", group, ...titleArgs, "-message", message, ...activate])
      } catch {
        await run("osascript", ["-e", `display notification ${JSON.stringify(message)} with title "opencode"`]).catch(() => {})
      }
    }
    const handle = async (event) => {
      if (!notificationsEnabled()) return
      const data = event.data
      const sessionID = data.sessionID
      if (
        event.type === "session.execution.succeeded" ||
        event.type === "session.execution.failed" ||
        event.type === "session.execution.interrupted"
      ) {
        const session = await getSession(sessionID)
        if (session?.parentID) return
        await send(`opencode-${sessionID}`, "Round finished", session?.title)
      } else if (event.type === "permission.asked") {
        const session = await getSession(sessionID)
        const hints = { external_directory: "Access outside workspace" }
        const hint = hints[data.action] ?? data.action ?? "Authorization needed"
        const detail = data.resources?.length ? `: ${data.resources.join(", ")}` : ""
        await send(`opencode-${sessionID}`, `${hint}${detail}`, session?.title)
      } else if (event.type === "session.tool.input.started" && data.name === "question") {
        if (seenQuestions.has(data.id)) return
        seenQuestions.add(data.id)
        const session = await getSession(sessionID)
        await send(`opencode-${sessionID}`, "Question needs your answer", session?.title)
      }
    }

    const controller = new AbortController()
    void (async () => {
      try {
        const events = ctx.event.subscribe({
          types: [
            "session.execution.succeeded",
            "session.execution.failed",
            "session.execution.interrupted",
            "permission.asked",
            "session.tool.input.started",
          ],
          signal: controller.signal,
        })
        for await (const event of events) await handle(event)
      } catch (error) {
        if (!controller.signal.aborted) console.error("[riosky.notify] event stream failed:", error)
      }
    })()
    return () => controller.abort()
  },
})
