/** @jsxImportSource @opentui/solid */
import { createSignal, For, Show } from "solid-js"

export const id = "event-graph"

const MAX_NODES = 240
const DOTS = [
  [0x01, 0x08],
  [0x02, 0x10],
  [0x04, 0x20],
  [0x40, 0x80],
]

function truncate(value, max) {
  const text = String(value ?? "").replace(/\s+/g, " ").trim()
  return text.length > max ? text.slice(0, max - 1) + "\u2026" : text
}

function clamp(value, min, max) {
  return Math.max(min, Math.min(max, value))
}

export default {
  id,
  setup(ctx) {
    const screenWidth = Number(ctx.renderer?.width) || 120
    const screenHeight = Number(ctx.renderer?.height) || 24
    const panelWidth = clamp(Math.min(Number(ctx.options?.width) || 46, screenWidth - 16), 26, 80)
    const height = clamp(Number(ctx.options?.height) || screenHeight, 10, 60)
    const top = Math.max(0, Number(ctx.options?.top) || 0)
    const [visible, setVisible] = createSignal(ctx.options?.autoShow === true)
    const [busy, setBusy] = createSignal(false)
    const [frame, setFrame] = createSignal({ title: "", legend: [], rows: [], footer: "" })

    const nodes = new Map()
    const edges = []
    const sessionIndex = new Map()
    const disposers = []
    let lastLine = "waiting for activity"
    let timer

    const palette = () => {
      const categorical = ctx.theme.categorical || []
      const colors = categorical.map((scale) => scale[500])
      return colors.length > 0 ? colors : [ctx.theme.text.base]
    }

    const colorFor = (ci) => palette()[ci % palette().length] ?? ctx.theme.text.base

    function sync() {
      const sessions = ctx.data.session
        .list()
        .slice()
        .sort((a, b) => a.time.created - b.time.created)
      const alive = new Set()

      for (const session of sessions) {
        alive.add(session.id)
        if (!sessionIndex.has(session.id)) {
          if (sessionIndex.size >= 64) continue
          sessionIndex.set(session.id, sessionIndex.size)
        }
        const ci = sessionIndex.get(session.id) ?? 0
        const title = session.title || session.id
        const existing = nodes.get(session.id)
        if (existing) {
          existing.title = title
          existing.ci = ci
        } else {
          nodes.set(session.id, {
            id: session.id,
            parentID: session.parentID,
            title,
            ci,
            lx: (Math.random() - 0.5) * 6,
            ly: (Math.random() - 0.5) * 6,
            vx: 0,
            vy: 0,
          })
        }
      }

      for (const key of [...nodes.keys()]) {
        if (!alive.has(key)) nodes.delete(key)
      }

      edges.length = 0
      for (const node of nodes.values()) {
        if (node.parentID && nodes.has(node.parentID)) edges.push({ a: node.parentID, b: node.id, ci: node.ci })
      }

      while (nodes.size > MAX_NODES) {
        const oldest = nodes.keys().next().value
        if (oldest === undefined) break
        nodes.delete(oldest)
      }

      let running = 0
      for (const id of alive) {
        if (ctx.data.session.status(id) === "running") running += 1
      }
      setBusy(running > 0)

      for (const id of [...sessionIndex.keys()]) {
        if (!alive.has(id)) sessionIndex.delete(id)
      }
    }

    function step() {
      const list = [...nodes.values()]
      const count = list.length

      for (const node of list) {
        node.vx -= node.lx * 0.03
        node.vy -= node.ly * 0.03
      }

      for (let i = 0; i < count; i++) {
        const a = list[i]
        for (let j = i + 1; j < count; j++) {
          const b = list[j]
          if (a.ci !== b.ci) continue
          let dx = a.lx - b.lx
          let dy = a.ly - b.ly
          if (dx === 0 && dy === 0) {
            dx = Math.random() - 0.5
            dy = Math.random() - 0.5
          }
          const d2 = dx * dx + dy * dy + 0.05
          if (d2 > 196) continue
          const force = 1.6 / d2
          a.vx += dx * force
          a.vy += dy * force
          b.vx -= dx * force
          b.vy -= dy * force
        }
      }

      for (const edge of edges) {
        const a = nodes.get(edge.a)
        const b = nodes.get(edge.b)
        if (!a || !b) continue
        const dx = b.lx - a.lx
        const dy = b.ly - a.ly
        const distance = Math.hypot(dx, dy) || 1
        const force = (distance - 4.5) * 0.06
        const ux = dx / distance
        const uy = dy / distance
        a.vx += ux * force
        a.vy += uy * force
        b.vx -= ux * force
        b.vy -= uy * force
      }

      for (const node of list) {
        node.vx *= 0.84
        node.vy *= 0.84
        node.lx += node.vx
        node.ly += node.vy
        const radius = Math.hypot(node.lx, node.ly)
        if (radius > 14) {
          node.lx = (node.lx / radius) * 14
          node.ly = (node.ly / radius) * 14
        }
      }
    }

    function renderFrame() {
      const list = [...nodes.values()]
      const width = clamp(panelWidth - 2, 20, 240)
      const cellRows = Math.max(6, height - 5)
      const dotWidth = width * 2
      const dotHeight = cellRows * 4
      const pal = palette()
      const bits = []
      const colors = []

      for (let row = 0; row < cellRows; row++) {
        bits.push(new Uint16Array(width))
        colors.push(new Int8Array(width).fill(-1))
      }

      const setDot = (x, y, ci) => {
        if (x < 0 || y < 0 || x >= dotWidth || y >= dotHeight) return
        const column = x >> 1
        const row = y >> 2
        bits[row][column] |= DOTS[y & 3][x & 1]
        colors[row][column] = ci
      }

      const total = Math.max(sessionIndex.size, 1)
      const offsetX = dotWidth / 2
      const offsetY = dotHeight / 2
      const ringX = dotWidth * 0.26
      const ringY = dotHeight * 0.24
      const center = (ci) => {
        if (total <= 1) return [offsetX, offsetY]
        const angle = (ci / total) * Math.PI * 2 - Math.PI / 2
        return [offsetX + Math.cos(angle) * ringX, offsetY + Math.sin(angle) * ringY]
      }

      const screen = new Map()
      for (const node of list) {
        const [cx, cy] = center(node.ci)
        screen.set(node.id, [Math.round(cx + node.lx), Math.round(cy + node.ly)])
      }

      const line = (x0, y0, x1, y1, ci) => {
        const dx = x1 - x0
        const dy = y1 - y0
        const steps = Math.max(1, Math.abs(dx), Math.abs(dy))
        for (let i = 0; i <= steps; i++) {
          setDot(Math.round(x0 + (dx * i) / steps), Math.round(y0 + (dy * i) / steps), ci)
        }
      }

      for (const edge of edges) {
        const a = screen.get(edge.a)
        const b = screen.get(edge.b)
        if (a && b) line(a[0], a[1], b[0], b[1], edge.ci % pal.length)
      }

      for (const node of list) {
        const point = screen.get(node.id)
        if (!point) continue
        const ci = node.ci % pal.length
        setDot(point[0], point[1], ci)
        setDot(point[0] + 1, point[1], ci)
        setDot(point[0], point[1] + 1, ci)
      }

      const rows = []
      for (let row = 0; row < cellRows; row++) {
        const runs = []
        let current = null
        for (let column = 0; column < width; column++) {
          const bit = bits[row][column]
          const text = bit ? String.fromCharCode(0x2800 + bit) : " "
          const ci = bit ? colors[row][column] : -1
          if (current && current.ci === ci) current.text += text
          else {
            current = { ci, text }
            runs.push(current)
          }
        }
        while (runs.length > 1) {
          const last = runs[runs.length - 1]
          if (last.ci !== -1 || last.text.trim() !== "") break
          runs.pop()
        }
        rows.push(
          runs.map((run) => ({
            text: run.text,
            color: run.ci < 0 ? ctx.theme.text.muted : pal[run.ci % pal.length],
          })),
        )
      }

      const legend = []
      const maxLegend = Math.max(2, Math.floor(width / 18))
      for (const [sid, ci] of sessionIndex) {
        if (legend.length >= maxLegend) break
        const node = nodes.get(sid)
        legend.push({
          text: `\u25cf ${truncate(node?.title || sid.slice(0, 8), 14)}  `,
          color: colorFor(ci),
        })
      }

      setFrame({
        title: truncate(
          `\u259a EVENT GRAPH \u00b7 ${list.length} nodes \u00b7 ${edges.length} edges \u00b7 ${sessionIndex.size} clusters \u00b7 ${busy() ? "live" : "idle"}`,
          width,
        ),
        legend,
        rows,
        footer: `\u21b3 ${truncate(lastLine, width - 4)}`,
      })
    }

    function kick() {
      if (timer) return
      timer = setInterval(() => {
        if (!visible() || !busy()) return
        step()
        renderFrame()
      }, 120)
    }

    const schedule = () => {
      sync()
      kick()
      if (visible()) renderFrame()
    }

    disposers.push(
      ctx.data.listen(({ details }) => {
        lastLine = details.type
        schedule()
      }),
    )

    const View = () => (
      <Show when={visible()}>
        <box
          position="absolute"
          top={top}
          right={0}
          width={panelWidth}
          height={height}
          flexDirection="column"
          backgroundColor={ctx.theme.background.raised.base}
          border={true}
          borderColor={ctx.theme.border.base}
        >
          <text bold fg={ctx.theme.text.base}>{frame().title}</text>
          <box flexDirection="row">
            <For each={frame().legend}>{(item) => <text fg={item.color}>{item.text}</text>}</For>
          </box>
          <For each={frame().rows}>
            {(row) => (
              <box flexDirection="row">
                <For each={row}>{(run) => <text fg={run.color}>{run.text}</text>}</For>
              </box>
            )}
          </For>
          <text fg={ctx.theme.text.muted}>{frame().footer}</text>
        </box>
      </Show>
    )

    disposers.push(ctx.ui.slot({ append: "app", render: () => <View /> }))

    ctx.keymap.layer(() => ({
      mode: "global",
      commands: [
        {
          id: "event-graph.toggle",
          title: "Event graph",
          description: "Toggle the live braille graph of session events",
          bind: "ctrl+alt+e",
          palette: true,
          slash: { name: "event-graph" },
          run: () => {
            setVisible((value) => !value)
            if (visible()) {
              kick()
              renderFrame()
            }
          },
        },
      ],
    }))

    sync()
    renderFrame()

    return () => {
      if (timer) clearInterval(timer)
      for (const off of disposers) off()
    }
  },
}
