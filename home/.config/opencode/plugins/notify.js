import { existsSync } from "node:fs"

export const NotifyPlugin = async ({ $, client }) => {
  if (process.platform !== "darwin") return {}
  const muted = () =>
    existsSync(`${process.env.XDG_STATE_HOME ?? `${process.env.HOME}/.local/state`}/opencode/notify-muted`)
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
      const res = await client.session.get({ path: { id: sessionID } })
      return res.data
    } catch {
      return undefined
    }
  }
  const send = async (group, message, sessionTitle) => {
    if (muted()) return
    const titleArgs = sessionTitle ? ["-title", sessionTitle, "-subtitle", "opencode"] : ["-title", "opencode"]
    try {
      await $`terminal-notifier -group ${group} ${titleArgs} -message ${message} ${activate}`
    } catch {
      await $`osascript -e 'display notification ${JSON.stringify(message)} with title "opencode"'`.catch(() => {})
    }
  }
  return {
    event: async ({ event }) => {
      if (event.type === "session.idle") {
        const session = await getSession(event.properties.sessionID)
        if (session?.parentID) return
        await send("opencode-finished", "Round finished", session?.title)
      } else if (event.type === "permission.asked") {
        const session = await getSession(event.properties.sessionID)
        const p = event.properties
        const hints = { external_directory: "Access outside workspace" }
        const hint = hints[p.permission] ?? p.permission ?? "Authorization needed"
        const detail = p.patterns?.length ? `: ${p.patterns.join(", ")}` : ""
        await send("opencode-permission", `${hint}${detail}`, session?.title)
      } else if (event.type === "message.part.updated") {
        const part = event.properties.part
        if (
          part?.type === "tool" &&
          part.tool === "question" &&
          (part.state?.status === "pending" || part.state?.status === "running")
        ) {
          if (!seenQuestions.has(part.callID)) {
            seenQuestions.add(part.callID)
            const session = await getSession(event.properties.sessionID)
            await send("opencode-question", "Question needs your answer", session?.title)
          }
        }
      }
    },
  }
}
