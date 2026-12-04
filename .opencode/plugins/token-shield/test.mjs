import assert from "node:assert/strict";
import plugin, { __test } from "./index.js";

const {
  stripAnsiText,
  collapseRepeatedLines,
  compressString,
  compressToolResult,
  pruneContextMessages,
} = __test;

function run(name, fn) {
  try {
    fn();
    console.log("PASS", name);
  } catch (e) {
    console.error("FAIL", name);
    console.error(e);
    process.exitCode = 1;
  }
}

run("exports plugin shape", () => {
  assert.equal(plugin.id, "token-shield");
  assert.equal(typeof plugin.setup, "function");
});

run("stripAnsi removes CSI and CR", () => {
  const input = "\u001b[31mERROR\u001b[0m\r\nline2";
  assert.equal(stripAnsiText(input), "ERROR\nline2");
});

run("collapse repeated lines", () => {
  const input = ["same", "same", "same", "same", "other"].join("\n");
  const out = collapseRepeatedLines(input, 2);
  assert.match(out, /repeated 2 more times/);
  assert.match(out, /other/);
});

run("compressString trims large non-error output", () => {
  const input = "a".repeat(20000);
  const out = compressString(input, { ...__test.DEFAULTS, maxToolChars: 1000, headChars: 200, tailChars: 100 }, "bash");
  assert.equal(out.changed, true);
  assert.match(out.text, /token-shield trimmed/);
  assert.ok(out.text.length < input.length);
});

run("compressString keeps error output intact", () => {
  const input = "Error: failed\n" + "x".repeat(20000);
  const out = compressString(input, { ...__test.DEFAULTS, maxToolChars: 1000 }, "bash");
  assert.equal(out.changed, false);
  assert.equal(out.text, input);
});

run("compressString does not trim protected tool", () => {
  const input = "y".repeat(20000);
  const out = compressString(input, { ...__test.DEFAULTS, maxToolChars: 1000 }, "write");
  assert.equal(out.changed, false);
});

run("compressToolResult handles content string", () => {
  const result = { content: "z".repeat(20000) };
  const out = compressToolResult(result, { ...__test.DEFAULTS, maxToolChars: 1000, headChars: 100, tailChars: 100 }, "bash");
  assert.notEqual(out, result);
  assert.match(out.content, /token-shield trimmed/);
  assert.equal(out.metadata.tokenShield.compressed, true);
});

run("pruneContextMessages dedupes old tool messages", () => {
  const big = "SAME OUTPUT\n" + "line\n".repeat(500);
  const messages = [
    { role: "user", content: "hi" },
    { role: "tool", toolName: "bash", content: big },
    { role: "assistant", content: "ok" },
    { role: "tool", toolName: "bash", content: big },
    { role: "user", content: "next" },
    { role: "assistant", content: "done" },
  ];
  const out = pruneContextMessages(messages, { ...__test.DEFAULTS, protectRecentMessages: 1, protectRecentToolResults: 0, maxToolChars: 5000 });
  const duped = out[3];
  const text = typeof duped.content === "string" ? duped.content : JSON.stringify(duped.content);
  assert.match(text, /duplicate tool output omitted/);
});

run("pruneContextMessages protects recent messages", () => {
  const big = "SAME OUTPUT\n" + "line\n".repeat(500);
  const messages = [
    { role: "tool", toolName: "bash", content: big },
    { role: "tool", toolName: "bash", content: big },
  ];
  const out = pruneContextMessages(messages, { ...__test.DEFAULTS, protectRecentMessages: 2, protectRecentToolResults: 2 });
  assert.equal(typeof out[1].content, "string");
  assert.doesNotMatch(out[1].content, /duplicate tool output omitted/);
});

if (process.exitCode) process.exit(process.exitCode);
console.log("ALL_PASS");
