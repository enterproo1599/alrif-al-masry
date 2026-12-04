const DEFAULTS = {
  enabled: true,
  maxToolChars: 12000,
  headChars: 3000,
  tailChars: 1500,
  protectRecentToolResults: 8,
  protectRecentMessages: 6,
  dedupe: true,
  stripAnsi: true,
  collapseRepeats: true,
  maxRepeatLines: 2,
};

const PROTECTED_TOOLS = new Set([
  "write", "edit", "multiedit", "patch", "task", "skill", "todowrite", "todoread",
  "question", "plan_enter", "plan_exit", "batch", "compress", "prune",
]);

const SKIP_CONTENT_PATTERNS = [
  /(^|\n)(diff --git|@@ |Index: )/m,
  /-----BEGIN [A-Z ]+-----/,
  /^\s*[\[{].*[\]}]\s*$/s,
];

function asObject(v) {
  return v && typeof v === "object" ? v : null;
}

function getOptions(ctx) {
  const raw = asObject(ctx?.options) || {};
  const opts = { ...DEFAULTS, ...raw };
  opts.maxToolChars = num(opts.maxToolChars, DEFAULTS.maxToolChars, 1000);
  opts.headChars = num(opts.headChars, DEFAULTS.headChars, 200);
  opts.tailChars = num(opts.tailChars, DEFAULTS.tailChars, 0);
  opts.protectRecentToolResults = num(opts.protectRecentToolResults, DEFAULTS.protectRecentToolResults, 0);
  opts.protectRecentMessages = num(opts.protectRecentMessages, DEFAULTS.protectRecentMessages, 0);
  opts.maxRepeatLines = num(opts.maxRepeatLines, DEFAULTS.maxRepeatLines, 1);
  return opts;
}

function num(v, fallback, min) {
  const n = Number(v);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(min, Math.floor(n));
}

function stripAnsiText(text) {
  // CSI/OSC/control sequences commonly seen in terminal output.
  return text
    .replace(/\x1B\][^\x07]*(?:\x07|\x1B\\)/g, "")
    .replace(/\x1B\[[0-?]*[ -/]*[@-~]/g, "")
    .replace(/\r/g, "");
}

function collapseRepeatedLines(text, maxRepeatLines) {
  const lines = text.split("\n");
  const out = [];
  let i = 0;
  while (i < lines.length) {
    const line = lines[i];
    let j = i + 1;
    while (j < lines.length && lines[j] === line) j++;
    const count = j - i;
    if (count > maxRepeatLines && line.trim() !== "") {
      out.push(line);
      if (maxRepeatLines > 1) for (let k = 1; k < maxRepeatLines; k++) out.push(line);
      out.push(`[... repeated ${count - Math.min(count, maxRepeatLines)} more times ...]`);
    } else {
      for (let k = i; k < j; k++) out.push(lines[k]);
    }
    i = j;
  }
  return out.join("\n");
}

function looksSensitiveOrStructured(text) {
  const trimmed = text.trim();
  if (!trimmed) return false;
  for (const re of SKIP_CONTENT_PATTERNS) if (re.test(trimmed)) return true;
  return false;
}

function hasErrorSignals(text) {
  return /\b(error|exception|traceback|failed|failure|fatal|segfault|panic|denied|permission denied|stack trace)\b/i.test(text);
}

function trimText(text, opts) {
  if (typeof text !== "string" || text.length <= opts.maxToolChars) return { text, changed: false };
  if (looksSensitiveOrStructured(text) && text.length <= opts.maxToolChars * 2) return { text, changed: false };
  const head = text.slice(0, opts.headChars);
  const tail = opts.tailChars > 0 ? text.slice(-opts.tailChars) : "";
  const removed = text.length - head.length - tail.length;
  const marker = `\n\n[... token-shield trimmed ${removed} chars; original ${text.length} chars ...]\n\n`;
  return { text: tail ? head + marker + tail : head + marker, changed: true };
}

function compressString(text, opts, toolName) {
  let out = text;
  let changed = false;
  if (opts.stripAnsi && /[\x1B\r]/.test(out)) {
    const next = stripAnsiText(out);
    if (next !== out) { out = next; changed = true; }
  }
  if (opts.collapseRepeats && out.includes("\n")) {
    const next = collapseRepeatedLines(out, opts.maxRepeatLines);
    if (next !== out) { out = next; changed = true; }
  }
  const protectedTool = PROTECTED_TOOLS.has(String(toolName || "").toLowerCase());
  const err = hasErrorSignals(out);
  if (!protectedTool && !err) {
    const trimmed = trimText(out, opts);
    if (trimmed.changed) { out = trimmed.text; changed = true; }
  }
  return { text: out, changed };
}

function compressResultContent(content, opts, toolName) {
  if (typeof content === "string") {
    const r = compressString(content, opts, toolName);
    return { content: r.text, changed: r.changed };
  }
  if (Array.isArray(content)) {
    let changed = false;
    const next = content.map((part) => {
      const p = asObject(part);
      if (!p) return part;
      if (typeof p.text === "string") {
        const r = compressString(p.text, opts, toolName);
        if (r.changed) { changed = true; return { ...p, text: r.text }; }
      }
      if (typeof p.content === "string") {
        const r = compressString(p.content, opts, toolName);
        if (r.changed) { changed = true; return { ...p, content: r.text }; }
      }
      return part;
    });
    return { content: changed ? next : content, changed };
  }
  return { content, changed: false };
}

function compressToolResult(result, opts, toolName) {
  const r = asObject(result);
  if (!r) return result;
  let changed = false;
  let next = r;

  if ("content" in r) {
    const c = compressResultContent(r.content, opts, toolName);
    if (c.changed) { next = { ...next, content: c.content }; changed = true; }
  }
  if (typeof r.output === "string") {
    const c = compressString(r.output, opts, toolName);
    if (c.changed) { next = { ...next, output: c.text }; changed = true; }
  }
  if (typeof r.text === "string" && !("content" in r)) {
    const c = compressString(r.text, opts, toolName);
    if (c.changed) { next = { ...next, text: c.text }; changed = true; }
  }
  if (changed) {
    const meta = asObject(next.metadata) || {};
    next.metadata = { ...meta, tokenShield: { ...(asObject(meta.tokenShield) || {}), compressed: true } };
  }
  return changed ? next : result;
}

function messageText(msg) {
  const m = asObject(msg);
  if (!m) return "";
  if (typeof m.content === "string") return m.content;
  if (Array.isArray(m.content)) {
    return m.content.map((p) => {
      const o = asObject(p);
      if (!o) return "";
      if (typeof o.text === "string") return o.text;
      if (typeof o.content === "string") return o.content;
      return "";
    }).join("\n");
  }
  if (typeof m.text === "string") return m.text;
  return "";
}

function setMessageText(msg, text) {
  const m = asObject(msg);
  if (!m) return msg;
  if (typeof m.content === "string") return { ...m, content: text };
  if (Array.isArray(m.content)) {
    let replaced = false;
    const content = m.content.map((p) => {
      const o = asObject(p);
      if (!replaced && o && typeof o.text === "string") { replaced = true; return { ...o, text }; }
      if (!replaced && o && typeof o.content === "string") { replaced = true; return { ...o, content: text }; }
      return p;
    });
    if (!replaced) content.unshift({ type: "text", text });
    return { ...m, content };
  }
  if (typeof m.text === "string") return { ...m, text };
  return msg;
}

function isToolLikeMessage(msg) {
  const m = asObject(msg);
  if (!m) return false;
  const role = String(m.role || m.type || "").toLowerCase();
  if (role.includes("tool")) return true;
  if (Array.isArray(m.content) && m.content.some((p) => String(asObject(p)?.type || "").toLowerCase().includes("tool"))) return true;
  return false;
}

function toolNameFromMessage(msg) {
  const m = asObject(msg);
  if (!m) return "";
  const direct = m.toolName || m.tool_name || m.name || m.tool;
  if (typeof direct === "string") return direct.toLowerCase();
  if (Array.isArray(m.content)) {
    for (const p of m.content) {
      const o = asObject(p);
      const n = o?.toolName || o?.tool_name || o?.name || o?.tool;
      if (typeof n === "string") return n.toLowerCase();
    }
  }
  return "";
}

function fingerprint(text) {
  let h = 2166136261;
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return (h >>> 0).toString(16) + ":" + text.length;
}

function pruneContextMessages(messages, opts) {
  if (!Array.isArray(messages) || messages.length === 0) return messages;
  const protectFrom = Math.max(0, messages.length - opts.protectRecentMessages);
  const seen = new Map();
  let toolSeen = 0;
  const toolIndexes = [];
  for (let i = 0; i < messages.length; i++) if (isToolLikeMessage(messages[i])) toolIndexes.push(i);
  const protectToolFrom = Math.max(0, toolIndexes.length - opts.protectRecentToolResults);
  const protectedToolIdx = new Set(toolIndexes.slice(protectToolFrom));

  const out = messages.map((msg, idx) => {
    if (idx >= protectFrom) return msg;
    if (!isToolLikeMessage(msg)) return msg;
    if (protectedToolIdx.has(idx)) { toolSeen++; return msg; }
    toolSeen++;
    const name = toolNameFromMessage(msg);
    if (PROTECTED_TOOLS.has(name)) return msg;
    const text = messageText(msg);
    if (!text) return msg;
    if (hasErrorSignals(text)) return msg;

    if (opts.dedupe) {
      const fp = fingerprint(text);
      const prev = seen.get(fp);
      if (prev !== undefined) {
        return setMessageText(msg, `[token-shield] duplicate tool output omitted (same as earlier ${name || "tool"} result).`);
      }
      seen.set(fp, idx);
    }

    const max = Math.max(800, Math.floor(opts.maxToolChars * 0.75));
    if (text.length > max) {
      const head = text.slice(0, Math.floor(max * 0.7));
      const tail = text.slice(-Math.floor(max * 0.2));
      const removed = text.length - head.length - tail.length;
      return setMessageText(msg, head + `\n\n[... token-shield context pruned ${removed} chars ...]\n\n` + tail);
    }
    return msg;
  });
  return out;
}

export default {
  id: "token-shield",
  async setup(ctx) {
    const opts = getOptions(ctx);
    if (!opts.enabled) return;

    await ctx.tool?.hook?.("execute.after", async (event) => {
      try {
        const e = asObject(event);
        if (!e || e.status !== "completed") return;
        const tool = String(e.tool || e.toolName || e.name || "");
        if (PROTECTED_TOOLS.has(tool.toLowerCase())) return;
        if ("result" in e) e.result = compressToolResult(e.result, opts, tool);
        else if ("output" in e && typeof e.output === "string") {
          const c = compressString(e.output, opts, tool);
          if (c.changed) e.output = c.text;
        }
      } catch (_) {}
    });

    await ctx.session?.hook?.("context", async (event) => {
      try {
        const e = asObject(event);
        if (!e || !Array.isArray(e.messages)) return;
        e.messages = pruneContextMessages(e.messages, opts);
      } catch (_) {}
    });
  },
};

export const __test = {
  DEFAULTS,
  stripAnsiText,
  collapseRepeatedLines,
  compressString,
  compressToolResult,
  pruneContextMessages,
  fingerprint,
};
