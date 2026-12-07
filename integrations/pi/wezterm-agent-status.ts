import { basename } from "node:path";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";

type AgentState = "idle" | "running" | "waiting" | "done";

function emitUserVar(key: string, value: string): void {
  if (!process.stdout.isTTY) {
    return;
  }

  try {
    const b64 = Buffer.from(value, "utf8").toString("base64");
    const osc = `\x1b]1337;SetUserVar=${key}=${b64}\x07`;
    const payload = process.env.TMUX ? `\x1bPtmux;\x1b${osc}\x1b\\` : osc;
    process.stdout.write(payload);
  } catch {
    // Ignore TTY write errors so extension never interrupts Pi
  }
}

function emitState(state: AgentState, name: string): void {
  emitUserVar("IS_AGENT", "1");
  if (name) {
    emitUserVar("AGENT_NAME", name);
  }
  emitUserVar("AGENT_STATE", state);
}

function clearAgentState(): void {
  emitUserVar("AGENT_STATE", "");
  emitUserVar("AGENT_NAME", "");
  emitUserVar("IS_AGENT", "0");
}

function resolveName(pi: ExtensionAPI, ctx: ExtensionContext, explicitName?: string): string {
  const explicit = (explicitName ?? "").trim();
  if (explicit) {
    return explicit;
  }

  const sessionName = (pi.getSessionName() ?? "").trim();
  if (sessionName) {
    return sessionName;
  }

  const dirName = basename(ctx.cwd || process.cwd()).trim();
  return `pi:${dirName || "agent"}`;
}

export default function (pi: ExtensionAPI) {
  let currentName = "";
  let lastNonWaitingState: "idle" | "running" | "done" = "idle";

  pi.on("session_start", async (_event, ctx) => {
    lastNonWaitingState = "idle";
    currentName = resolveName(pi, ctx);
    emitState("idle", currentName);
  });

  pi.on("session_info_changed", async (event, ctx) => {
    currentName = resolveName(pi, ctx, event.name);
    emitUserVar("AGENT_NAME", currentName);
  });

  pi.on("before_agent_start", async (_event, ctx) => {
    lastNonWaitingState = "running";
    currentName = resolveName(pi, ctx);
    emitState("running", currentName);
  });

  pi.on("agent_start", async (_event, ctx) => {
    lastNonWaitingState = "running";
    if (!currentName) {
      currentName = resolveName(pi, ctx);
    }
    emitState("running", currentName);
  });

  pi.on("ui_prompt_start", async (_event, ctx) => {
    if (!currentName) {
      currentName = resolveName(pi, ctx);
    }
    emitState("waiting", currentName);
  });

  pi.on("ui_prompt_end", async (_event, ctx) => {
    if (!currentName) {
      currentName = resolveName(pi, ctx);
    }
    const nextState: "idle" | "running" | "done" = ctx.isIdle() ? lastNonWaitingState : "running";
    emitState(nextState, currentName);
  });

  pi.on("agent_settled", async (event, ctx) => {
    if (!currentName) {
      currentName = resolveName(pi, ctx);
    }
    const nextState: "idle" | "done" = event.aborted ? "idle" : "done";
    lastNonWaitingState = nextState;
    emitState(nextState, currentName);
  });

  pi.on("session_shutdown", async (event) => {
    if (event.reason === "quit") {
      clearAgentState();
    }
  });
}
