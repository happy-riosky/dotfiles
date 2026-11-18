import { Plugin } from "@opencode/plugin/tui"
import { applyTheme, POLL_MS, productForChannel } from "./theme.js"

export default Plugin.define({
  id: "riosky.tinty-theme",
  setup(ctx) {
    const product = productForChannel(ctx.app.channel)
    const state = {}
    const tick = () => {
      try {
        applyTheme(product, state)
      } catch {
        // Theme following is optional; never take down the TUI for I/O errors.
      }
    }
    tick()
    const timer = setInterval(tick, POLL_MS)
    return () => clearInterval(timer)
  },
})
