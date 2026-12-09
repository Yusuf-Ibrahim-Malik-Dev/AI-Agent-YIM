/** @jsxImportSource @opentui/solid */
import { createSignal, For, Show } from "solid-js"

export const id = "agent-tree"

const EVENT_TYPES = [
  "session.created",
  "session.renamed",
  "session.deleted",
  "session.status",
  "session.idle",
  "session.tool.called",
  "session.tool.success",
  "session.tool.failed",
]

function truncate(value, max) {
  const text = String(value ?? "").replace(/\s+/g, " ")
  return text.length > max ? text.slice(0, max - 1) + "\u2026" : text
}

export default {
  id,
  setup(ctx) {
    const autoOpen = ctx.options?.autoOpen === true
    const [rows, setRows] = createSignal([])
    const [total, setTotal] = createSignal(0)
    const [visible, setVisible] = createSignal(autoOpen)
    const disposers = []
    let timer

    const color = (tone) => {
      if (tone === "busy") return ctx.theme.text.feedback.warning.base
      if (tone === "error") return ctx.theme.text.feedback.error.base
      if (tone === "sub") return ctx.theme.text.feedback.info.base
      if (tone === "idle") return ctx.theme.text.muted
      return ctx.theme.text.base
    }

    function refresh() {
      try {
        const sessions = ctx.data.session
          .list()
          .slice()
          .sort((a, b) => a.time.created - b.time.created)
        const byParent = new Map()
        for (const session of sessions) {
          const key = session.parentID || "__root__"
          if (!byParent.has(key)) byParent.set(key, [])
          byParent.get(key).push(session)
        }

        const next = []
        const walk = (parentID, depth) => {
          for (const session of byParent.get(parentID) || []) {
            const running = ctx.data.session.status(session.id) === "running"
            const marker = running ? "\u25cf" : "\u25cb"
            next.push({
              key: session.id,
              tone: running ? "busy" : "idle",
              line: `${"  ".repeat(Math.min(depth, 8))}${marker} ${truncate(session.title || session.id, 40)}`,
            })
            walk(session.id, depth + 1)
          }
        }
        walk("__root__", 0)

        setTotal(sessions.length)
        setRows(next.slice(-56))
      } catch (error) {
        setRows([{ key: "error", tone: "error", line: `agent tree error: ${String(error)}` }])
      }
    }

    const schedule = () => {
      if (timer) clearTimeout(timer)
      timer = setTimeout(() => {
        timer = undefined
        refresh()
      }, 100)
    }

    for (const type of EVENT_TYPES) disposers.push(ctx.data.on(type, schedule))

    const Rows = () => <For each={rows()}>{(row) => <text fg={color(row.tone)}>{row.line}</text>}</For>

    const TopTree = () => (
      <Show when={visible()}>
        <box
          position="absolute"
          top={0}
          left={0}
          width="100%"
          height={9}
          flexDirection="column"
          backgroundColor={ctx.theme.background.raised.base}
          border={true}
          borderColor={ctx.theme.border.base}
        >
          <text bold fg={ctx.theme.text.base}>{`\u259a AGENT TREE \u00b7 ${total()} sessions \u00b7 live`}</text>
          <Rows />
        </box>
      </Show>
    )

    disposers.push(ctx.ui.slot({ append: "app", render: () => <TopTree /> }))
    disposers.push(
      ctx.ui.slot({
        append: "sidebar.content",
        render: () => (
          <box flexDirection="column">
            <text bold fg={ctx.theme.text.base}>{`AGENT TREE \u00b7 ${total()} sessions`}</text>
            <Rows />
          </box>
        ),
      }),
    )

    ctx.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "agent-tree.toggle",
          title: "Agent tree",
          description: "Toggle the live agent/subagent process tree",
          bind: "ctrl+alt+g",
          palette: true,
          slash: { name: "agent-tree" },
          run: () => {
            setVisible((value) => !value)
            if (visible()) refresh()
          },
        },
      ],
    }))

    refresh()

    return () => {
      if (timer) clearTimeout(timer)
      for (const off of disposers) off()
    }
  },
}
