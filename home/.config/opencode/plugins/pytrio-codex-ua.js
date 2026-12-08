import { Plugin } from "@opencode/plugin"

export default Plugin.define({
  id: "pytrio-codex-ua",
  async setup(ctx) {
    await ctx.session.hook(
      "model.request",
      (event) => {
        if (!event.model.id.startsWith("gpt-")) return
        // OpenCode replaces User-Agent from provider and model config.
        event.headers["User-Agent"] = "codex_cli_rs/0.55.0"
      },
      { providerID: "pytrio" },
    )
  },
})
