// omp extension for Rex Task chats: records turn state in ~/.local/state/rex-turns/<REX_BLOCK> as "working|idle <epoch ms>".
// Installed as the symlink ~/.omp/agent/extensions/rex-turn-state.ts. Read by bin/rex-lib.sh.
import { mkdirSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

type Ctx = { hasUI?: boolean };

export default function (pi: { on(event: string, handler: (event: unknown, ctx: Ctx) => void): void }) {
	const block = process.env.REX_BLOCK;
	if (!block) return;
	const dir = join(homedir(), ".local/state/rex-turns");
	mkdirSync(dir, { recursive: true });
	// Subagents run in-process with the same REX_BLOCK and hasUI false; only the lead TUI session reports the pane's turn state.
	const mark = (state: string) => (_event: unknown, ctx: Ctx) => {
		if (!ctx?.hasUI) return;
		writeFileSync(join(dir, block), `${state} ${Date.now()}\n`);
	};
	pi.on("agent_start", mark("working"));
	pi.on("agent_end", mark("idle"));
}
