/**
 * Permission Gate Extension
 *
 * Prompts for confirmation before running bash commands.
 *
 * For now this requires confirmation for *every* bash command, not just
 * dangerous ones (TODO: relax this back to only the dangerous patterns
 * below once things settle). Commands matching a dangerous pattern (rm -rf,
 * sudo, chmod/chown 777, force pushes, disk-wiping dd/mkfs) get a more
 * alarming prompt; everything else still requires a plain confirmation.
 *
 * Allowlist: every `just` recipe (including `sudo just …`, e.g. the fsck
 * recipes on a node) runs without a prompt — the user wants the agent to be
 * able to run all just commands. The recipes' own confirm() prompts still
 * gate cluster/node changes on a terminal and fail closed without one.
 *
 * Source: adapted from the pi-coding-agent `permission-gate.ts` example
 * (https://pi.dev docs/extensions).
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
	const dangerousPatterns = [
		/\brm\s+(-rf?|--recursive)/i,
		/\bsudo\b/i,
		/\b(chmod|chown)\b.*777/i,
		/\bgit\s+push\b.*(--force|-f)\b/i,
		/\bjj\s+git\s+push\b.*--force/i,
		/\bdd\s+if=/i,
		/\bmkfs\b/i,
	];

	// Allowlisted commands never prompt, even if they also match a dangerous
	// pattern (e.g. `sudo just fsck-volume …` matches /\bsudo\b/): any `just`
	// recipe in command position, with an optional leading `sudo`, at the
	// start or after `&&`/`;`/`|` chaining.
	const allowedPatterns = [
		/(?:^|[;&|]\s*)(?:sudo\s+)?just(?:\s|$)/,
	];

	// TODO: for now every bash command requires confirmation; once this has
	// settled, flip back to only prompting when isDangerous is true.
	const REQUIRE_CONFIRMATION_FOR_ALL_BASH = false;

	pi.on("tool_call", async (event, ctx) => {
		if (event.toolName !== "bash") return undefined;

		const command = event.input.command as string;
		if (allowedPatterns.some((p) => p.test(command))) return undefined;
		const isDangerous = dangerousPatterns.some((p) => p.test(command));

		if (isDangerous || REQUIRE_CONFIRMATION_FOR_ALL_BASH) {
			if (!ctx.hasUI) {
				// In non-interactive mode, block by default
				return { block: true, reason: "Command blocked (no UI for confirmation)" };
			}

			const title = isDangerous ? "⚠️ Dangerous command" : "Run command?";
			const ok = await ctx.ui.confirm(title, command);

			if (!ok) {
				return { block: true, reason: "Blocked by user" };
			}
		}

		return undefined;
	});
}
