#!/usr/bin/env node

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn } from "node:child_process";

const STATE_DIR = path.join(os.homedir(), ".gemini", "config");
const STATE_FILE = path.join(STATE_DIR, "wezterm-agent-dashboard.json");
const ONCE_MODE = process.argv.includes("--once");

const STATE_ORDER = { waiting: 0, running: 1, done: 2, idle: 3 };

const RESET = "\x1b[0m";
const BOLD = "\x1b[1m";
const DIM = "\x1b[2m";

const fg = (r, g, b) => `\x1b[38;2;${r};${g};${b}m`;
const bg = (r, g, b) => `\x1b[48;2;${r};${g};${b}m`;

const C = {
  bgMain: bg(15, 20, 25),       // #0f1419
  bgHeader: bg(9, 13, 17),      // #090d11
  bgSel: bg(22, 32, 42),        // #16202a
  bgBarTeal: bg(15, 118, 110),  // #0f766e
  bgBarRed: bg(220, 38, 38),    // #dc2626
  bgBarViolet: bg(109, 40, 217),// #6d28d9
  bgBarSlate: bg(30, 41, 59),   // #1e293b
  fgText: fg(226, 232, 240),    // #e2e8f0
  fgMuted: fg(148, 163, 184),   // #94a3b8
  fgDim: fg(100, 116, 139),     // #64748b
  fgBorder: fg(51, 65, 85),     // #334155
  fgTeal: fg(20, 184, 166),     // #14b8a6
  fgTealLight: fg(240, 253, 250),
  fgRed: fg(248, 113, 113),     // #f87171
  fgWhite: fg(255, 255, 255),
  fgViolet: fg(167, 139, 250),  // #a78bfa
  fgVioletLight: fg(245, 243, 255),
};

const BADGES = {
  waiting: {
    pill: `${C.bgBarRed}${C.fgWhite}${BOLD} ! WAIT ${RESET}`,
    bar: `${C.fgRed}▌${RESET}`,
    textColor: C.fgRed,
    label: "! WAIT",
  },
  running: {
    pill: `${C.bgBarTeal}${C.fgTealLight}${BOLD} ▶ RUN  ${RESET}`,
    bar: `${C.fgTeal}▌${RESET}`,
    textColor: C.fgTeal,
    label: "▶ RUN",
  },
  done: {
    pill: `${C.bgBarViolet}${C.fgVioletLight}${BOLD} ✓ DONE ${RESET}`,
    bar: `${C.fgViolet}▌${RESET}`,
    textColor: C.fgViolet,
    label: "✓ DONE",
  },
  idle: {
    pill: `${C.bgBarSlate}${C.fgMuted} ○ IDLE ${RESET}`,
    bar: `${C.fgDim}▌${RESET}`,
    textColor: C.fgMuted,
    label: "○ IDLE",
  },
};

let snapshot = { updatedAt: 0, tabs: [] };
let sortMode = "urgency"; // "urgency" | "tab"
let filterMode = "all";   // "all" | "active"
let selectedIdx = 0;
let lastFrame = "";
let watchDebounce = null;
let watcher = null;
let timer = null;
let cleanedUp = false;

function emitOscUserVar(key, val) {
  if (!process.stdout.isTTY) return;
  const b64 = Buffer.from(val, "utf8").toString("base64");
  const osc = `\x1b]1337;SetUserVar=${key}=${b64}\x07`;
  const payload = process.env.TMUX ? `\x1bPtmux;\x1b${osc}\x1b\\` : osc;
  process.stdout.write(payload);
}

function readSnapshot() {
  try {
    const raw = fs.readFileSync(STATE_FILE, "utf8");
    if (!raw || !raw.trim()) {
      return;
    }
    const parsed = JSON.parse(raw);
    if (parsed && typeof parsed === "object") {
      snapshot = {
        updatedAt: Number(parsed.updatedAt) || 0,
        tabs: Array.isArray(parsed.tabs) ? parsed.tabs : [],
      };
    }
  } catch (err) {
    if (err && err.code === "ENOENT") {
      snapshot = { updatedAt: 0, tabs: [] };
    }
    // Preserve previous snapshot on transient read/JSON parse error during write
  }
}

function formatElapsed(sinceSec, nowSec) {
  const diff = Math.max(0, Math.floor(nowSec - (Number(sinceSec) || nowSec)));
  const h = Math.floor(diff / 3600);
  const m = Math.floor((diff % 3600) / 60);
  const s = diff % 60;
  if (h > 0) {
    return `${h}h${String(m).padStart(2, "0")}m`;
  }
  return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
}

function truncateText(text, maxLen) {
  const s = String(text ?? "");
  if (maxLen <= 0) return "";
  if (s.length <= maxLen) return s;
  if (maxLen <= 1) return s.slice(0, maxLen);
  return `${s.slice(0, maxLen - 1)}…`;
}

function padRight(text, width) {
  const s = truncateText(text, width);
  return s + " ".repeat(Math.max(0, width - s.length));
}

function clipAnsi(str, maxCols) {
  if (maxCols <= 0) return "";
  const re = /\x1b\[[0-9;?]*[A-Za-z]/g;
  let out = "";
  let vis = 0;
  let lastIdx = 0;
  let m;

  const appendPlain = (seg) => {
    for (const ch of seg) {
      if (vis >= maxCols) return false;
      out += ch;
      vis += 1;
    }
    return true;
  };

  while ((m = re.exec(str)) !== null) {
    if (m.index > lastIdx) {
      if (!appendPlain(str.slice(lastIdx, m.index))) {
        return out;
      }
    }
    out += m[0];
    lastIdx = m.index + m[0].length;
  }

  if (lastIdx < str.length) {
    appendPlain(str.slice(lastIdx));
  }
  return out;
}

function getVisibleTabs() {
  const all = Array.isArray(snapshot.tabs) ? snapshot.tabs : [];
  const filtered =
    filterMode === "active"
      ? all.filter((t) => t.state === "waiting" || t.state === "running")
      : [...all];

  filtered.sort((a, b) => {
    if (sortMode === "urgency") {
      const pa = STATE_ORDER[a.state] ?? 9;
      const pb = STATE_ORDER[b.state] ?? 9;
      if (pa !== pb) return pa - pb;
    }
    const wa = Number(a.window_id ?? 0);
    const wb = Number(b.window_id ?? 0);
    if (wa !== wb) return wa - wb;
    return Number(a.tab_num ?? 0) - Number(b.tab_num ?? 0);
  });

  return filtered;
}

function getCounts() {
  const counts = { waiting: 0, running: 0, done: 0, idle: 0 };
  for (const t of snapshot.tabs ?? []) {
    if (counts[t.state] !== undefined) {
      counts[t.state] += 1;
    }
  }
  return counts;
}

function render() {
  const cols = Math.max(
    28,
    Number(process.env.COLUMNS) || process.stdout.columns || 80
  );
  const rows = Math.max(
    10,
    Number(process.env.LINES) || process.stdout.rows || 24
  );

  const visible = getVisibleTabs();
  if (visible.length === 0) {
    selectedIdx = 0;
  } else if (selectedIdx >= visible.length) {
    selectedIdx = visible.length - 1;
  } else if (selectedIdx < 0) {
    selectedIdx = 0;
  }

  const counts = getCounts();
  const nowSec = Math.floor(Date.now() / 1000);
  const lines = [];

  const titleBadge = `${C.bgBarTeal}${C.fgTealLight}${BOLD} AGENT MONITOR ${RESET}`;
  const modeHint = `${C.fgDim}[${sortMode}|${filterMode}]${RESET}`;
  const countLine =
    `${counts.waiting > 0 ? `${C.bgBarRed}${C.fgWhite}${BOLD} ! ${counts.waiting} ${RESET}` : `${C.fgDim}! 0${RESET}`} ` +
    `${counts.running > 0 ? `${C.fgTeal}${BOLD}▶ ${counts.running}${RESET}` : `${C.fgDim}▶ 0${RESET}`} ` +
    `${counts.done > 0 ? `${C.fgViolet}${BOLD}✓ ${counts.done}${RESET}` : `${C.fgDim}✓ 0${RESET}`} ` +
    `${C.fgDim}○ ${counts.idle}${RESET}`;

  const safeCols = Math.max(1, cols - 1);

  if (cols < 62) {
    lines.push(`${titleBadge} ${modeHint}`);
    lines.push(`${countLine}`);
  } else {
    lines.push(`${titleBadge}  ${countLine}   ${modeHint}`);
  }
  lines.push(`${C.fgBorder}${"─".repeat(safeCols)}${RESET}`);

  const footerRows = 2;
  const headerRows = lines.length;
  const bodyBudget = Math.max(3, rows - headerRows - footerRows);

  if (visible.length === 0) {
    lines.push("");
    lines.push(`  ${C.fgMuted}Chưa có Agent tab nào đang mở.${RESET}`);
    lines.push("");
    lines.push(`  ${C.fgTeal}• Ctrl+Shift+A${RESET} ${C.fgDim}Mở Agent SSH (máy B)${RESET}`);
    lines.push(`  ${C.fgTeal}• agy / pi${RESET}     ${C.fgDim}Tự động nhận diện ở mọi tab${RESET}`);
  } else if (cols < 62) {
    const maxCards = Math.max(1, Math.floor(bodyBudget / 2));
    const start = Math.max(0, Math.min(selectedIdx - maxCards + 1, visible.length - maxCards));
    const slice = visible.slice(start, start + maxCards);

    slice.forEach((t, idx) => {
      const absIdx = start + idx;
      const isSel = absIdx === selectedIdx;
      const rowBg = isSel ? C.bgSel : C.bgMain;
      const b = BADGES[t.state] ?? BADGES.idle;
      const elapsed = formatElapsed(t.since, nowSec);
      const tabTag = `Tab ${t.tab_num}`;
      const activeDot = t.is_active ? `${C.fgTeal}●${RESET}${rowBg}` : " ";
      const src = t.source ? `(${t.source})` : "";
      const nameMax = Math.max(8, cols - 6 - src.length);
      const nameStr = truncateText(t.name || "Agent", nameMax);

      lines.push(
        `${rowBg}${b.bar}${rowBg} ${isSel ? `${C.fgTeal}▸` : " "}${C.fgText}${BOLD}${tabTag}${RESET}${rowBg} ${b.pill}${rowBg} ${C.fgMuted}${elapsed}${RESET}`
      );
      lines.push(
        `${rowBg}${b.bar}${rowBg}   ${activeDot} ${C.fgText}${nameStr}${RESET}${rowBg} ${C.fgDim}${src}${RESET}`
      );
    });
  } else {
    const colTab = 5;
    const colState = 9;
    const colSrc = 6;
    const colTime = 7;
    const colAct = 4;
    const fixedWidth = 2 + colTab + 1 + colState + 2 + colSrc + 2 + colTime + 2 + colAct + 2;
    const colName = Math.max(12, cols - fixedWidth);

    lines.push(
      `${C.fgDim}  ${padRight("TAB", colTab)} ${padRight("STATE", colState)}  ${padRight("AGENT / PROJECT", colName)}  ${padRight("SRC", colSrc)}  ${padRight("TIME", colTime)}  ACT${RESET}`
    );

    const maxRows = Math.max(1, bodyBudget - 1);
    const start = Math.max(0, Math.min(selectedIdx - maxRows + 1, visible.length - maxRows));
    const slice = visible.slice(start, start + maxRows);

    slice.forEach((t, idx) => {
      const absIdx = start + idx;
      const isSel = absIdx === selectedIdx;
      const rowBg = isSel ? C.bgSel : C.bgMain;
      const pointer = isSel ? `${C.fgTeal}▸${RESET}${rowBg}` : " ";
      const b = BADGES[t.state] ?? BADGES.idle;
      const tabCell = padRight(`#${t.tab_num}`, colTab);
      const nameCell = padRight(t.name || "Agent", colName);
      const srcCell = padRight(t.source || "osc", colSrc);
      const timeCell = padRight(formatElapsed(t.since, nowSec), colTime);
      const actCell = t.is_active ? `${C.fgTeal} ● ${RESET}${rowBg}` : "   ";

      lines.push(
        `${rowBg}${b.bar}${pointer}${C.fgText}${tabCell} ${b.pill}${rowBg}  ${C.fgText}${nameCell}  ${C.fgMuted}${srcCell}  ${C.fgMuted}${timeCell}  ${actCell}${RESET}`
      );
    });
  }

  while (lines.length < rows - footerRows) {
    lines.push("");
  }
  if (lines.length > rows - footerRows) {
    lines.length = Math.max(0, rows - footerRows);
  }

  lines.push(`${C.fgBorder}${"─".repeat(safeCols)}${RESET}`);
  const footer =
    cols < 62
      ? `${C.fgTeal}Enter/1-9${RESET}${C.fgDim}:Jump ${C.fgTeal}j/k${RESET}${C.fgDim}:Sel ${C.fgTeal}s${RESET}${C.fgDim}:Sort ${C.fgTeal}f${RESET}${C.fgDim}:Flt ${C.fgTeal}q${RESET}${C.fgDim}:Quit${RESET}`
      : `${C.fgTeal}1-9 / Enter${RESET}${C.fgDim}: Chuyển tới tab   ${C.fgTeal}↑↓ / j k${RESET}${C.fgDim}: Chọn   ${C.fgTeal}s${RESET}${C.fgDim}: Sắp xếp   ${C.fgTeal}f${RESET}${C.fgDim}: Lọc active   ${C.fgTeal}q${RESET}${C.fgDim}: Thoát${RESET}`;
  lines.push(footer);

  const finalLines = lines.slice(0, rows);

  if (ONCE_MODE) {
    const out = finalLines.map((l) => `${clipAnsi(l, safeCols)}${RESET}`).join("\n");
    process.stdout.write(out + "\n");
    return;
  }

  const body = finalLines
    .map((line, i) => `\x1b[${i + 1};1H${clipAnsi(line, safeCols)}${RESET}\x1b[K`)
    .join("");
  const frame = `\x1b[?2026h${body}\x1b[?2026l`;
  if (frame === lastFrame) {
    return;
  }
  lastFrame = frame;
  process.stdout.write(frame);
}

function activateTab(tab) {
  if (!tab || tab.tab_id === undefined) return;
  try {
    const child = spawn(
      "wezterm",
      ["cli", "activate-tab", "--tab-id", String(tab.tab_id)],
      {
        stdio: "ignore",
        detached: true,
        windowsHide: true,
      }
    );
    child.unref();
  } catch {
    // Ignore CLI errors if tab closed concurrently
  }
}

function cleanup() {
  if (cleanedUp) return;
  cleanedUp = true;
  if (timer) clearInterval(timer);
  if (watchDebounce) clearTimeout(watchDebounce);
  if (watcher) watcher.close();
  if (process.stdin.isTTY) {
    try {
      process.stdin.setRawMode(false);
    } catch {
      // Ignore
    }
    process.stdin.pause();
  }
  if (!ONCE_MODE) {
    process.stdout.write("\x1b[?25h\x1b[?1049l");
  }
}

function handleKey(buf) {
  const key = buf.toString("utf8");
  const visible = getVisibleTabs();

  if (key === "\x03" || key === "q" || key === "Q") {
    cleanup();
    process.exit(0);
  }

  if (key === "\x1b[A" || key === "\x1bOA" || key === "k") {
    if (visible.length > 0) {
      selectedIdx = (selectedIdx - 1 + visible.length) % visible.length;
      render();
    }
    return;
  }

  if (key === "\x1b[B" || key === "\x1bOB" || key === "j") {
    if (visible.length > 0) {
      selectedIdx = (selectedIdx + 1) % visible.length;
      render();
    }
    return;
  }

  if (key === "\r" || key === "\n") {
    if (visible[selectedIdx]) {
      activateTab(visible[selectedIdx]);
    }
    return;
  }

  if (key === "s" || key === "S") {
    sortMode = sortMode === "urgency" ? "tab" : "urgency";
    render();
    return;
  }

  if (key === "f" || key === "F") {
    filterMode = filterMode === "all" ? "active" : "all";
    selectedIdx = 0;
    render();
    return;
  }

  if (/^[1-9]$/.test(key)) {
    const num = Number(key);
    const byTabNum = visible.find((t) => Number(t.tab_num) === num);
    const target = byTabNum || visible[num - 1];
    if (target) {
      activateTab(target);
    }
  }
}

readSnapshot();

if (ONCE_MODE) {
  render();
  process.exit(0);
}

emitOscUserVar("IS_AGENT", "0");
if (process.stdout.isTTY) {
  process.stdout.write("\x1b]0;Agent Monitor\x07\x1b[?1049h\x1b[?25l");
}

if (process.stdin.isTTY) {
  process.stdin.setRawMode(true);
  process.stdin.resume();
  process.stdin.on("data", handleKey);
}

try {
  fs.mkdirSync(STATE_DIR, { recursive: true });
  watcher = fs.watch(STATE_DIR, (_eventType, filename) => {
    if (!filename || filename === "wezterm-agent-dashboard.json") {
      if (watchDebounce) clearTimeout(watchDebounce);
      watchDebounce = setTimeout(() => {
        readSnapshot();
        render();
      }, 80);
    }
  });
} catch {
  // Fallback purely to 1s polling if fs.watch fails
}

process.stdout.on("resize", () => {
  lastFrame = "";
  render();
});
process.on("SIGINT", () => {
  cleanup();
  process.exit(0);
});
process.on("SIGTERM", () => {
  cleanup();
  process.exit(0);
});
process.on("exit", cleanup);

render();
timer = setInterval(() => {
  readSnapshot();
  render();
}, 1000);
