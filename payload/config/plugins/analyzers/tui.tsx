/** @jsxImportSource @opentui/solid */

export const id = "analyzers"

const ANALYZERS = [
  { name: "Roslynator", detail: "RCS \u00b7 auto-build" },
  { name: "StyleCop", detail: "SA \u00b7 auto-build" },
  { name: "SonarLint", detail: "S \u00b7 auto-build" },
  { name: "Review", detail: "/review \u00b7 agent" },
]

export default {
  id,
  setup(ctx) {
    return ctx.ui.slot({
      append: "sidebar.content",
      render: () => (
        <box flexDirection="column">
          <box flexDirection="row" gap={1}>
            <text fg={ctx.theme.text.base}>
              <b>Tool Profesional</b>
            </text>
          </box>
          {ANALYZERS.map((item) => (
            <box flexDirection="row" gap={1}>
              <text flexShrink={0} fg={ctx.theme.text.feedback.success.base}>
                {"\u25cf"}
              </text>
              <text fg={ctx.theme.text.base}>{item.name}</text>
              <text fg={ctx.theme.text.muted}>{item.detail}</text>
            </box>
          ))}
        </box>
      ),
    })
  },
}
