import { Plugin } from "@opencode/plugin/tui"
import type { Renderable } from "@opentui/core"
import { Show, createEffect, createSignal, onCleanup, onMount } from "solid-js"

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
      ],
    }))

    function SessionProbe(props: { sessionID: string }) {
      createEffect(() => setSessionID(props.sessionID))
      onCleanup(() => {
        const id = props.sessionID
        setSessionID((current) => (current === id ? undefined : current))
      })
      return null
    }

    function SidebarProbe() {
      onMount(() => setSidebarVisible(true))
      onCleanup(() => setSidebarVisible(false))
      return null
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

        // The sidebar draws its own title below the header, so the full-width overlay must stay one row
        // to leave that row visible and align the main content with it.
        const compact = () => sidebarVisible()
        const rows = () => (compact() ? 1 : HEADER_ROWS)

        onMount(() => {
          const parent = header?.parent
          if (!parent) return
          main = parent.getChildren().find((child) => child !== header && child.width > 0 && child.height > 0)
          if (main) main.paddingTop = rows()
        })
        createEffect(() => {
          if (main) main.paddingTop = rows()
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
            height={rows()}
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
            <Show when={!compact()}>
              <box height={1} backgroundColor={colors().page} />
            </Show>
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
        render: () => <SidebarProbe />,
      }),
      context.ui.slot({
        append: "app",
        render: () => <HeaderBar />,
      }),
    ]

    return () => dispose.forEach((unregister) => unregister())
  },
})
