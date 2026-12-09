import { execFile } from "node:child_process"
import { existsSync, readFileSync, readdirSync } from "node:fs"
import { basename, dirname, extname, isAbsolute, join, resolve } from "node:path"
import { fileURLToPath } from "node:url"
import type { Plugin } from "@opencode-ai/plugin"

export const id = "analyzers"

const PLUGIN_DIR = dirname(fileURLToPath(import.meta.url))
const ANALYZER_PROPS = join(PLUGIN_DIR, "analyzers.props")
const FILE_TOOLS = new Set(["edit", "write", "patch", "apply_patch"])
const GENERATED = /(?:^|[\\/])(?:obj|bin)[\\/]|\.Designer\.cs$|\.g\.cs$/i
const DIAGNOSTIC = /^(.*?)\((\d+),(\d+)\):\s+(warning|error)\s+([A-Za-z]+\d+):\s+(.*?)(?:\s+\[[^\]]+\])?$/
const MAX_ISSUES = 20

type Issue = {
  file: string
  line: number
  column: number
  severity: string
  rule: string
  message: string
}

type BuildResult = {
  code: number
  timedOut: boolean
  output: string
}

function pickFile(args: unknown): string | undefined {
  if (!args || typeof args !== "object") return undefined
  const record = args as Record<string, unknown>
  for (const key of ["filePath", "file_path", "path"]) {
    const value = record[key]
    if (typeof value === "string" && value.trim().length > 0) return value
  }
  return undefined
}

function findProject(file: string): string | undefined {
  let dir = dirname(resolve(file))
  for (let depth = 0; depth < 16; depth++) {
    let entries: string[]
    try {
      entries = readdirSync(dir)
    } catch {
      return undefined
    }
    const projects = entries.filter((entry) => entry.toLowerCase().endsWith(".csproj")).sort()
    if (projects.length > 0) return join(dir, projects[0]!)
    const solution = entries.find((entry) => entry.toLowerCase().endsWith(".sln"))
    if (solution) return join(dir, solution)
    const parent = dirname(dir)
    if (parent === dir) return undefined
    dir = parent
  }
  return undefined
}

function isSdkStyle(project: string): boolean {
  try {
    return /<Project[^>]*\sSdk\s*=/.test(readFileSync(project, "utf8"))
  } catch {
    return false
  }
}

function build(project: string): Promise<BuildResult> {
  const args = [
    "build",
    project,
    "--nologo",
    "-v",
    "q",
    "--no-incremental",
    `-p:CustomBeforeMicrosoftCommonProps=${ANALYZER_PROPS}`,
  ]
  return new Promise((done) => {
    execFile(
      "dotnet",
      args,
      { cwd: dirname(project), timeout: 90000, windowsHide: true, maxBuffer: 8 * 1024 * 1024, encoding: "utf8" },
      (error, stdout, stderr) => {
        const timedOut = Boolean(error && (error as { killed?: boolean }).killed)
        const code =
          error && typeof (error as { code?: unknown }).code === "number" ? (error as { code: number }).code : error ? 1 : 0
        done({ code, timedOut, output: `${stdout ?? ""}\n${stderr ?? ""}` })
      },
    )
  })
}

function collect(output: string, project: string, file: string): Issue[] {
  const target = resolve(file).toLowerCase()
  const seen = new Set<string>()
  const issues: Issue[] = []
  for (const raw of output.split(/\r?\n/)) {
    const match = DIAGNOSTIC.exec(raw.trim())
    if (!match) continue
    const [, rawPath, line, column, severity, rule, message] = match
    if (!rawPath || !line || !column || !severity || !rule || !message) continue
    const diagnosticPath = isAbsolute(rawPath) ? resolve(rawPath) : resolve(dirname(project), rawPath)
    if (diagnosticPath.toLowerCase() !== target) continue
    const key = `${line}:${column}:${rule}:${message}`
    if (seen.has(key)) continue
    seen.add(key)
    issues.push({
      file: basename(file),
      line: Number(line),
      column: Number(column),
      severity,
      rule,
      message: message.trim(),
    })
  }
  return issues.sort((a, b) => a.line - b.line || a.column - b.column)
}

function render(file: string, issues: Issue[], result: BuildResult): string {
  const header = `[standards] Roslynator + StyleCop + Sonar — ${basename(file)}`
  if (issues.length === 0) {
    if (result.timedOut) return `${header}\nskipped: analyzer build timed out.`
    if (result.code !== 0) return `${header}\nskipped: build failed; analyzer result unavailable.`
    return `${header}\nclean.`
  }
  const shown = issues.slice(0, MAX_ISSUES)
  const lines = shown.map(
    (issue) => `  ${issue.file}:${issue.line}:${issue.column} ${issue.severity} ${issue.rule}: ${issue.message}`,
  )
  const extra = issues.length > shown.length ? `\n  +${issues.length - shown.length} more` : ""
  return `${header}\n${lines.join("\n")}${extra}\n  Fix these before finishing. Do not disable rules.`
}

type ToolResult = {
  output?: unknown
  content?: string | Array<{ type: string; text?: string; uri?: string; mime?: string; name?: string }>
}

function appendResult(result: ToolResult, block: string): void {
  const extra = { type: "text", text: block }
  if (typeof result.content === "string") {
    result.content = `${result.content}\n${block}`
    return
  }
  if (Array.isArray(result.content)) {
    result.content = [...result.content, extra]
    return
  }
  if (typeof result.output === "string") {
    result.output = `${result.output}\n${block}`
    return
  }
  result.content = [extra]
}

async function analyze(input: { directory: string }, options: { enabled?: unknown } | undefined, tool: string, args: unknown, result: ToolResult): Promise<void> {
  if (options?.enabled === false || !FILE_TOOLS.has(tool)) return
  const picked = pickFile(args)
  if (!picked) return
  const file = isAbsolute(picked) ? picked : resolve(input.directory, picked)
  if (extname(file).toLowerCase() !== ".cs" || GENERATED.test(file) || !existsSync(file)) return
  const project = findProject(file)
  if (!project || !project.toLowerCase().endsWith(".csproj") || !isSdkStyle(project)) return
  try {
    const outcome = await build(project)
    appendResult(result, render(file, collect(outcome.output, project, file), outcome))
  } catch {
    // Never break a tool call because analysis failed.
  }
}

export const server: Plugin = async (input, options) => {
  return {
    "tool.execute.after": async (tool, output) => {
      const result = output as ToolResult
      await analyze(input, options, tool.tool, tool.args, result)
    },
  }
}

export const setup = async (ctx: {
  location: { directory: string }
  options?: { enabled?: unknown }
  tool: { hook: (name: "execute.after", callback: (event: { tool: string; input: unknown; status: string; result?: ToolResult }) => Promise<void>) => Promise<unknown> }
}) => {
  await ctx.tool.hook("execute.after", async (event) => {
    if (event.status !== "completed" || !event.result) return
    await analyze(ctx.location, ctx.options, event.tool, event.input, event.result)
  })
}

export default { id, server, setup }
