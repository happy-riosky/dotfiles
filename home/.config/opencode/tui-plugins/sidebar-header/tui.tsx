import { Plugin } from "@opencode/plugin/tui"
import { ScrollBoxRenderable, type Renderable } from "@opentui/core"
import { For, Show, createEffect, createMemo, createSignal, onCleanup, onMount } from "solid-js"
import { elapsed, timeline, timelineDuration, timelineHeader, timelineHistory, truncateMiddle } from "./timeline.mjs"

const HEADER_ROWS = 2
const MODES = ["auto", "always", "hidden"] as const
type Mode = (typeof MODES)[number]
const MODE_LABELS: Record<Mode, string> = {
  auto: "auto",
  always: "always",
  hidden: "hide",
}

export default Plugin.define({
  id: "riosky.sidebar-header",
  setup(context) {
    const [sessionID, setSessionID] = createSignal<string>()
    const [sidebarVisible, setSidebarVisible] = createSignal(false)
    const [prefs, setPrefs] = context.storage.store("riosky.sidebar-header", {
      initial: { mode: "auto" as Mode },
    })
    const [timelinePrefs, setTimelinePrefs] = context.storage.store("timeline", {
      initial: { relative: false, sidebar: true },
    })
    const showSidebarTimeline = () => timelinePrefs.sidebar !== false
    const timelineScrollbar = () => ({
      showArrows: false,
      trackOptions: { foregroundColor: context.theme.border.base, backgroundColor: "transparent" },
    })

    function openTimeline() {
      const route = context.ui.router.current()
      if (route.type !== "session") return
      context.ui.dialog.show(() => <TimelineDialog sessionID={route.sessionID} />)
      context.ui.dialog.set({ size: "large", centered: true })
    }

    async function openTimelineSettings() {
      const choice = await context.ui.dialog.select<"on" | "off">({
        title: "Sidebar timeline",
        current: showSidebarTimeline() ? "on" : "off",
        options: [
          { title: "On", value: "on", description: "Show the timeline in the session sidebar" },
          { title: "Off", value: "off", description: "Hide the sidebar timeline; keep /timeline-full available" },
        ],
      })
      if (choice === undefined) return
      await setTimelinePrefs((draft) => { draft.sidebar = choice === "on" })
    }

    function applyMode(mode: Mode) {
      void setPrefs((draft) => {
        draft.mode = mode
      })
      context.ui.toast.show({ message: `header: ${MODE_LABELS[mode]}` })
    }

    async function chooseMode() {
      const mode = await context.ui.dialog.select<Mode>({
        title: "header",
        current: prefs.mode,
        options: MODES.map((mode) => ({ title: MODE_LABELS[mode], value: mode })),
      })
      if (mode) applyMode(mode)
    }

    context.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "sidebarHeader.cycle",
          title: "Cycle header mode",
          group: "Appearance",
          bind: "<leader>shift+h",
          run: () => applyMode(MODES[(MODES.indexOf(prefs.mode) + 1) % MODES.length]),
        },
        {
          id: "sidebarHeader.mode",
          title: "header",
          group: "Appearance",
          palette: true,
          run: chooseMode,
        },
        {
          id: "riosky.timeline.full",
          title: "Show full session timeline",
          group: "Session",
          palette: true,
          slash: { name: "timeline-full" },
          enabled: () => context.ui.router.current().type === "session",
          run: openTimeline,
        },
        {
          id: "riosky.timeline.settings",
          title: "Timeline settings",
          group: "Appearance",
          palette: true,
          run: openTimelineSettings,
        },
      ],
    }))

    function TimelineDialog(props: { sessionID: string }) {
      const [failed, setFailed] = createSignal(false)
      const history = context.data.session.message
      const messages = () => history.list(props.sessionID)
      const days = createMemo(() => timelineHistory(messages()))
      const more = () => history.more(props.sessionID)
      const loading = () => history.loading(props.sessionID)
      const running = () => context.data.session.status(props.sessionID) === "running"
      const now = timelineClock(() => timelinePrefs.relative || running())
      const metadata = createMemo(() => timelineHeader(
        messages(), now(), running(), context.data.session.get(props.sessionID)?.time.created,
      ))
      const controller = new AbortController()
      let scroll: ScrollBoxRenderable | undefined
      const height = () => Math.max(4, Math.floor(context.renderer.height * 0.7) - 1)
      onCleanup(() => controller.abort())

      async function loadOlder() {
        if (loading() || !more() || controller.signal.aborted) return
        setFailed(false)
        try {
          let before: { top: number; height: number } | undefined
          await history.loadMore(props.sessionID, {
            signal: controller.signal,
            beforePublish: () => {
              if (scroll) before = { top: scroll.scrollTop, height: scroll.scrollHeight }
            },
          })
          if (before) {
            await context.renderer.idle()
            if (!controller.signal.aborted && scroll) {
              scroll.scrollTop = before.top + scroll.scrollHeight - before.height
            }
          }
        } catch {
          if (!controller.signal.aborted) setFailed(true)
        }
      }

      function move(rows: number) {
        if (!scroll) return
        const atTop = scroll.scrollTop === 0
        scroll.scrollBy(rows)
        if (rows < 0 && atTop) void loadOlder()
      }

      context.keymap.layer(() => ({
        mode: "modal",
        commands: [
          { bind: "t", run: () => setTimelinePrefs((draft) => { draft.relative = !draft.relative }) },
          { bind: "up,k", run: () => move(-1) },
          { bind: "down,j", run: () => move(1) },
          { bind: "pageup", run: () => move(-height()) },
          { bind: "pagedown", run: () => move(height()) },
          { bind: "home", run: () => scroll?.scrollTo(0) },
          { bind: "end", run: () => scroll?.scrollTo(scroll.scrollHeight) },
        ],
      }))

      return (
        <box flexDirection="column" gap={1} paddingX={2} paddingY={1}>
          <box flexDirection="column">
            <text fg={context.theme.text.base}><b>Full session timeline</b></text>
            <Show when={metadata()}>
              <text fg={context.theme.text.muted} wrapMode="word">{metadata()}</text>
            </Show>
          </box>
          <scrollbox ref={(el) => { scroll = el }} height={height()} stickyScroll stickyStart="bottom"
            verticalScrollbarOptions={timelineScrollbar()}
            horizontalScrollbarOptions={{ visible: false }}
            onMouseScroll={(event) => {
              if (event.scroll?.direction === "up" && scroll?.scrollTop === 0) void loadOlder()
            }}
          >
            <Show when={days().length > 0} fallback={<text fg={context.theme.text.muted}>No messages to display</text>}>
              <For each={days()}>{(day) => (
                <box flexDirection="column" gap={1} paddingBottom={1}>
                  <text fg={context.theme.text.muted}>{day.date}</text>
                  <For each={day.rows}>{(row) => (
                    <box flexDirection="column">
                      <text fg={context.theme.text.muted} wrapMode="none" truncate>
                        <span style={{ fg: context.theme.syntax.type }}>{row.time}</span>
                        <span>{` · ${timelinePrefs.relative ? `${elapsed(row.created, now())} · ` : ""}${row.author}`}</span>
                      </text>
                      <text fg={context.theme.text.base} wrapMode="word">{row.content}</text>
                    </box>
                  )}</For>
                </box>
              )}</For>
            </Show>
          </scrollbox>
          <text fg={context.theme.text.muted} wrapMode="none" truncate>
            {`t Ages: ${timelinePrefs.relative ? "on" : "off"} · Esc Close${loading() ? " · Loading history…" : failed() ? " · Scroll up at top to retry" : more() ? " · Scroll up at top for older messages" : ""}`}
          </text>
        </box>
      )
    }

    function timelineClock(enabled: () => boolean) {
      const [now, setNow] = createSignal(Date.now())
      createEffect(() => {
        if (!enabled()) return
        setNow(Date.now())
        const timer = setInterval(() => setNow(Date.now()), 1000)
        onCleanup(() => clearInterval(timer))
      })
      return now
    }

    function durationLabel(id: string, messages: ReturnType<typeof context.data.session.message.list>, running: boolean, now: () => number) {
      const created = !running && context.data.session.message.more(id) ? context.data.session.get(id)?.time.created : undefined
      const duration = timelineDuration(messages, running ? now() : 0, running, created)
      return duration === undefined ? "" : ` · ${duration} ${running ? "elapsed" : "total"}`
    }

    function SessionProbe(props: { sessionID: string }) {
      createEffect(() => setSessionID(props.sessionID))
      onCleanup(() => {
        const id = props.sessionID
        setSessionID((current) => (current === id ? undefined : current))
      })
      return null
    }

    function SidebarTimeline(props: { sessionID: string }) {
      onMount(() => setSidebarVisible(true))
      onCleanup(() => setSidebarVisible(false))

      const messages = () => context.data.session.message.list(props.sessionID)
      const days = createMemo(() => timeline(messages()))
      const [width, setWidth] = createSignal(0)
      const [height, setHeight] = createSignal(0)
      const running = () => context.data.session.status(props.sessionID) === "running"
      const now = timelineClock(running)
      const duration = createMemo(() => durationLabel(props.sessionID, messages(), running(), now))

      function TimelineColumn() {
        let column: Renderable | undefined
        onMount(() => {
          const parents: Renderable[] = []
          for (let parent = column?.parent; parent; parent = parent.parent) {
            parents.push(parent)
            if (parent instanceof ScrollBoxRenderable) break
          }
          const host = parents.at(-1)
          if (!(host instanceof ScrollBoxRenderable)) return

          const measure = () => {
            if (!column) return
            // The host slot lives inside a scrollbox whose content has no flex height limit.
            setHeight(Math.max(0, host.y + host.height + host.scrollTop - column.y - 1))
          }
          let pending = -1
          const schedule = () => {
            if (pending !== -1) return
            pending = context.renderer.requestAnimationFrame(() => {
              pending = -1
              measure()
            })
          }
          for (const parent of parents) parent.on("resize", schedule)
          column?.on("resize", schedule)
          schedule()
          onCleanup(() => {
            for (const parent of parents) parent.off("resize", schedule)
            column?.off("resize", schedule)
            if (pending !== -1) context.renderer.cancelAnimationFrame(pending)
          })
        })

        return (
          <box flexDirection="column" flexShrink={0} ref={(el) => { column = el }}>
            <text flexShrink={0} fg={context.theme.text.base} wrapMode="none" truncate>
              <b>Timeline</b>
              <span style={{ fg: context.theme.text.muted }}>{duration()}</span>
            </text>
            <scrollbox height={height()} flexShrink={0} stickyScroll stickyStart="bottom"
              viewportOptions={{ onSizeChange() { setWidth(this.width) } }}
              verticalScrollbarOptions={timelineScrollbar()}
              horizontalScrollbarOptions={{ visible: false }}
            >
              <For each={days()}>{(day) => (
                <box flexDirection="column">
                  <text fg={context.theme.text.muted}>{day.date}</text>
                  <For each={day.rows}>{(row) => (
                    <box flexDirection="column">
                      <text fg={context.theme.text.muted} wrapMode="none" truncate>
                        <span style={{ fg: context.theme.text.base }}>{row.time}</span>
                        <span>{` · ${running() ? `${elapsed(row.created, now())} · ` : ""}${row.author}`}</span>
                      </text>
                      <text fg={context.theme.text.muted} wrapMode="none" truncate height={1}>
                        {truncateMiddle(row.summary, width(), Bun.stringWidth)}
                      </text>
                    </box>
                  )}</For>
                </box>
              )}</For>
            </scrollbox>
          </box>
        )
      }

      return <Show when={showSidebarTimeline() && days().length > 0}><TimelineColumn /></Show>
    }

    function HeaderBar() {
      const location = () => context.location ?? context.data.location.default()
      const session = () => {
        const id = sessionID()
        return id ? context.data.session.get(id) : undefined
      }
      const title = () => session()?.title ?? "Untitled session"
      const selectedModel = () => {
        const sessionModel = session()?.model
        if (sessionModel) {
          return {
            providerID: sessionModel.providerID,
            modelID: sessionModel.id,
            variant: sessionModel.variant,
          }
        }
        return context.ui.model.current()
      }
      const model = () => {
        const selected = selectedModel()
        if (!selected) return undefined
        const info = context.data.location.model
          .list(location())
          ?.find((item) => item.id === selected.modelID && item.providerID === selected.providerID)
        return `${selected.providerID}/${info?.name ?? selected.modelID}`
      }
      const variant = () => selectedModel()?.variant
      const agent = () => session()?.agent
      const colors = () => ({
        page: context.theme.background.base,
        background: context.theme.background.raised.high,
        accent: context.theme.hue.accent[200],
        text: context.theme.text.base,
        muted: context.theme.text.muted,
      })

      function HeaderContent() {
        let header: Renderable | undefined
        let main: Renderable | undefined

        onMount(() => {
          const parent = header?.parent
          if (!parent) return
          main = parent.getChildren().find((child) => child !== header && child.width > 0 && child.height > 0)
          if (main) main.paddingTop = HEADER_ROWS
        })
        onCleanup(() => {
          if (main) main.paddingTop = 0
        })

        return (
          <box
            ref={(el) => {
              header = el
            }}
            position="absolute"
            top={0}
            left={0}
            right={0}
            height={HEADER_ROWS}
            zIndex={100}
            flexDirection="column"
            overflow="hidden"
            backgroundColor={colors().page}
          >
            <box height={1} flexDirection="row" overflow="hidden" backgroundColor={colors().background}>
              <box width={1} height={1} flexShrink={0} backgroundColor={colors().accent} />
              <box flexGrow={1} paddingLeft={1} paddingRight={2} overflow="hidden">
                <text fg={colors().text} wrapMode="none">
                  <b>{title()}</b>
                  <span style={{ fg: colors().muted }}>  ·  </span>
                  <Show when={model()}>
                    <span>{model()}</span>
                  </Show>
                  <Show when={variant()}>
                    <span style={{ fg: colors().muted }}> [{variant()}]</span>
                  </Show>
                  <Show when={agent()}>
                    <span style={{ fg: colors().muted }}> [{agent()}]</span>
                  </Show>
                </text>
              </box>
            </box>
            <box height={1} backgroundColor={colors().page} />
          </box>
        )
      }

      const visible = () =>
        Boolean(sessionID()) &&
        (prefs.mode === "always" || (prefs.mode === "auto" && !sidebarVisible()))

      return <Show when={visible()}>{<HeaderContent />}</Show>
    }

    const dispose = [
      context.ui.slot({
        append: "session.composer.top",
        render: (input) => <SessionProbe sessionID={input.sessionID} />,
      }),
      context.ui.slot({
        append: "sidebar.content",
        render: (input) => <SidebarTimeline sessionID={input.sessionID} />,
      }),
      context.ui.slot({
        append: "app",
        render: () => <HeaderBar />,
      }),
    ]

    return () => dispose.forEach((unregister) => unregister())
  },
})
