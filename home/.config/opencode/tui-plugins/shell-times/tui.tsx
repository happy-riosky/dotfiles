import { Plugin } from "@opencode/plugin/tui"
import type { ShellInfo } from "@opencode/client"
import type { ScrollBoxRenderable } from "@opentui/core"
import { useTerminalDimensions } from "@opentui/solid"
import { For, Show, createEffect, createMemo, createSignal, onCleanup } from "solid-js"
import { createHistory, duration, startLabel } from "./history.mjs"

const name = "riosky.shell-times"

export default Plugin.define({
  id: name,
  setup(context) {
    const history = createHistory()
    const [completed, setCompleted] = createSignal<NonNullable<ReturnType<typeof history.finish>>[]>([])
    const stop = context.data.listen(({ details: event }) => {
      if (event.type === "shell.created") history.observe(event.data.info)
      if (event.type === "shell.deleted") history.forget(event.data.id)
      if (event.type === "shell.exited") {
        const row = history.finish(event.data, event.created)
        if (row) setCompleted((rows) => [row, ...rows].slice(0, 50))
      }
    })

    context.ui.slot({
      append: "app",
      render: () => {
        context.keymap.layer(() => ({
          mode: "global",
          commands: [{
            id: name,
            title: "Show shell timings",
            group: "Session",
            palette: true,
            slash: { name: "shell-times" },
            enabled: () => context.ui.router.current().type === "session",
            run: () => {
              const route = context.ui.router.current()
              if (route.type !== "session") return
              context.ui.dialog.show(() => <ShellTimes sessionID={route.sessionID} />)
              context.ui.dialog.set({ size: "xlarge", centered: true })
            },
          }],
        }))
        return null
      },
    })

    function ShellTimes(props: { sessionID: string }) {
      const dimensions = useTerminalDimensions()
      const running = createMemo(() => context.data.shell.list(context.data.session.get(props.sessionID)?.location)
        .filter((shell) => shell.status === "running" && shell.metadata.sessionID === props.sessionID)
        .sort((a, b) => b.time.started - a.time.started))
      const recent = createMemo(() => completed().filter((shell) => shell.sessionID === props.sessionID))
      const [now, setNow] = createSignal(Date.now())
      const height = () => Math.max(1, Math.floor(dimensions().height * 0.7) - 3)
      let scroll: ScrollBoxRenderable | undefined

      createEffect(() => running().forEach(history.observe))
      createEffect(() => {
        if (!running().length) return
        setNow(Date.now())
        const timer = setInterval(() => setNow(Date.now()), 1000)
        onCleanup(() => clearInterval(timer))
      })

      context.keymap.layer(() => ({
        mode: "modal",
        commands: [
          { bind: "up,k", run: () => scroll?.scrollBy(-1) },
          { bind: "down,j", run: () => scroll?.scrollBy(1) },
          { bind: "pageup", run: () => scroll?.scrollBy(-height()) },
          { bind: "pagedown", run: () => scroll?.scrollBy(height()) },
          { bind: "home", run: () => scroll?.scrollTo(0) },
          { bind: "end", run: () => scroll?.scrollTo(scroll.scrollHeight) },
        ],
      }))

      function Row(props: { shell: Pick<ShellInfo, "status" | "exit" | "command" | "time"> }) {
        const status = () => {
          const { status, exit } = props.shell
          if (status === "running") return "Running"
          if (status === "timeout") return "Timed out"
          if (status === "killed") return "Killed"
          return exit === undefined ? "Exited" : `Exited (${exit})`
        }
        return (
          <box flexDirection="column" paddingRight={1} paddingBottom={1}>
            <text fg={context.theme.text.muted} wrapMode="none" truncate>
              <span style={{ fg: context.theme.syntax.type }}>{startLabel(props.shell.time.started)}</span>
              <span>{` · ${duration(props.shell.time, props.shell.status === "running" ? now() : 0)} · ${status()}`}</span>
            </text>
            <text fg={context.theme.text.base} wrapMode="char">{props.shell.command}</text>
          </box>
        )
      }

      return (
        <box gap={1} paddingX={2} paddingBottom={1} flexDirection="column">
          <text fg={context.theme.text.base}><b>Shell timings</b></text>
          <Show when={running().length || recent().length}
            fallback={<text fg={context.theme.text.muted}>No shell commands observed in this session.</text>}>
            <scrollbox ref={(el) => { scroll = el }} maxHeight={height()}
              verticalScrollbarOptions={{
                showArrows: false,
                trackOptions: { foregroundColor: context.theme.border.base, backgroundColor: "transparent" },
              }}
              horizontalScrollbarOptions={{ visible: false }}>
              <For each={running()}>{(shell) => <Row shell={shell} />}</For>
              <For each={recent()}>{(shell) => <Row shell={shell} />}</For>
            </scrollbox>
          </Show>
          <text fg={context.theme.text.muted} wrapMode="none" truncate>
            ↑↓ Scroll · Esc Close
          </text>
        </box>
      )
    }

    return stop
  },
})
