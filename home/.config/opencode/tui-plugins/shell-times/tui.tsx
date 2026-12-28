import { Plugin } from "@opencode/plugin/tui"
import type { ShellInfo } from "@opencode/client"
import { useTerminalDimensions } from "@opentui/solid"
import { For, Show, createEffect, createMemo, createSignal, onCleanup } from "solid-js"
import { createHistory, duration } from "./history.mjs"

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
      createEffect(() => {
        for (const shell of running()) history.observe(shell)
        if (!running().length) return
        setNow(Date.now())
        const timer = setInterval(() => setNow(Date.now()), 1000)
        onCleanup(() => clearInterval(timer))
      })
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
            <text fg={context.theme.text.muted} flexShrink={0} wrapMode="none">
              {`${duration(props.shell.time, props.shell.status === "running" ? now() : 0)} · ${status()}`}
            </text>
            <text fg={context.theme.text.base} wrapMode="char">{props.shell.command}</text>
          </box>
        )
      }

      return (
        <box gap={1} paddingX={2} paddingY={1} flexDirection="column">
          <box flexDirection="row" justifyContent="space-between" flexShrink={0}>
            <text fg={context.theme.text.base}><b>Shell timings</b></text>
            <text fg={context.theme.text.muted} onMouseUp={() => context.ui.dialog.clear()}>Esc Close</text>
          </box>
          <Show when={running().length || recent().length}
            fallback={<text fg={context.theme.text.muted}>No shell commands observed in this session.</text>}>
            <scrollbox maxHeight={Math.max(1, Math.floor(dimensions().height * 0.7) - 3)}
              horizontalScrollbarOptions={{ visible: false }}>
              <For each={running()}>{(shell) => <Row shell={shell} />}</For>
              <For each={recent()}>{(shell) => <Row shell={shell} />}</For>
            </scrollbox>
          </Show>
        </box>
      )
    }

    return stop
  },
})
