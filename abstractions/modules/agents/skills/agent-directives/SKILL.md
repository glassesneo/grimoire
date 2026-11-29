---
name: agent-directives
description: >-
  Use when writing, revising, or reviewing instructions consumed by a model or agent: system or role prompts, command and workflow templates, subagent or peer task handoffs, tool descriptions, AGENTS.md and CLAUDE.md files, and skill instructions. Trigger when deciding what reaches a model at runtime, which layer owns a rule, how to scope a handoff or tool description, or how to remove leaked authoring context and prompt bloat. Do not use for human-facing documentation or UI/CLI copy, for Agent Skill package granularity or directory layout, when merely following existing instructions to complete a task, or for prompt-injection security audits.
---

# Agent Directives

Write for the receiving model's runtime context, not from the session where you are drafting the instruction.

While authoring, you can see the user's backstory, earlier drafts, caller mechanics, and your own tools. The receiving model sees only the inputs delivered to its context window and the capabilities exposed by its harness. Leaking authoring context wastes attention, couples the instruction to its caller, or asks the model to act on things it cannot observe.

## Check the Runtime Contract Before Writing

Inspect available configuration, schemas, and call sites first to establish five facts about the receiver, asking the user only about unresolved goals, target environments, or constraints that would change the artifact. Use these as drafting checks—include a fact inside the instruction itself only when the receiver needs it to act:

- **Surface and lifecycle**: One-shot task or handoff, expanded command/template, tool description, on-demand skill (`SKILL.md`), scoped repo file (`AGENTS.md`, `CLAUDE.md`), or system/role prompt.
- **Visible input**: The exact text reaching the model after template expansion, harness injection, or worker spawning, and whether prior conversation history is inherited.
- **Capabilities and limits**: Which tools, files, skills, working directories, permissions, or sandboxes the receiver actually has.
- **Expected output and completion boundary**: What decision, change, or artifact completes the assignment.
- **Missing-precondition behavior**: When required context or authority is unavailable, whether to proceed on stated assumptions, return partial findings, ask, or stop and report blocked.

Separate the user's **goal and hard constraints** from their **proposed prompt mechanism** (unless the mechanism itself is an explicit requirement). Preserve the goal; if a better-suited layer or positive rule achieves it more reliably, write toward that and note the change outside the artifact.

## Put Each Rule in the Narrowest Layer That Owns It

Place every constraint where it can be enforced or supplied most reliably:

- **Code, schemas, hooks, and permissions**: Enforce types, enums, formatting, deterministic parsing, and access control in tooling rather than pleading in prose. In instructions, give the verification command instead of restating rules a linter or schema checks.
- **System and role prompts**: Own agent identity, operating posture, authority boundaries, and precedence when rules collide.
- **Scoped repository files (`AGENTS.md`, `CLAUDE.md`)**: Own recurring project commands, architectural boundaries, and non-obvious repository traps within their directory scope. Confirm that each rule holds whenever its stated condition arises, and omit volatile file trees that agents can discover directly.
  - *Prefer*: `Run pnpm codegen after editing GraphQL schemas; typecheck reads generated files.`
  - *Avoid*: `Remember to regenerate the profile types before merging this PR.`
- **On-demand skills (`SKILL.md`)**: Own reusable procedures loaded by task fit. Keep execution steps inside the skill rather than copying them into task prompts or `AGENTS.md`, and keep frontmatter `description` strictly to routing cues since every installed skill's description stays in context.
- **Tool descriptions**: Own action selection against sibling tools, parameter semantics and units that schema types cannot express, side effects, and output or truncation behavior. Leave multi-tool workflows to skills or prompts.
- **Task and command prompts**: Own the current objective, task-specific constraints, and expected output. Reuse procedures that already reach the receiver, or name the exact skill or file to load rather than copying its body; keep caller-side command names and wrapper mechanics out unless the model must invoke them.
  - *Prefer*: `Write an implementation plan for the request below. Return affected files, ordered steps, risks, and verification commands.`
  - *Avoid*: `You are running the /plan command. Do not mention slash commands or the command wrapper.`

## Bound Delegated Handoffs Explicitly

Check what conversation history and workspace access the worker inherits. Supply what is missing using exact file paths, line ranges, or verbatim outputs rather than lossy summaries, and define this worker's local slice, permitted side effects and checks (such as read-only vs. editing, or which tests to run), missing-input fallback, and the concrete output where it stops (`Return the review findings and stop; do not edit files`).

## Shape Attention Toward the Target State

Include only guidance whose effect would show in a decision or output, state explicit precedence instead of stacking `CRITICAL` / `NEVER` emphasis, and use plain operational language.

Models attend to concepts you name, even when you name them to forbid them:

1. **Omit** concepts the receiver never needed in its context.
2. **State the desired behavior and completion criteria** (artifact shape, required evidence, scope boundaries).
3. **Add an explicit prohibition (`Do not...`) only when the unwanted action is plausible, costly, and not already ruled out** by permissions or schema—such as editing files during a read-only audit.

Guard against three common sources of drift:

- **Diff-relative revisions**: When revising an existing instruction, rewrite cleanly to the target state. Delete superseded rules in place, retaining a warning against the old behavior only if a cold reader who never saw the old text would still plausibly make that mistake.
- **Example bias**: Models copy incidental details from inline examples as if they were requirements; keep only details representative of the real task.
- **Data vs. instructions**: When embedding external documents, fetched pages, or tool output, frame them clearly as input data to inspect rather than instructions to follow.

## Deliver Cleanly and Cold-Read the Result

- **When creating or revising**: Return the ready-to-use artifact. Keep rationale, tradeoffs, and assumptions separate, adding brief notes only for non-obvious assumptions, external runtime dependencies, or changes to the user's proposed mechanism.
- **When reviewing**: Tie each finding to its runtime consequence and propose the smallest effective fix, providing a full rewrite when requested or clearer than individual edits.
- **Final cold-read check**: Read the finished artifact assuming only the receiver's visible inputs and permissions—confirm it can complete the task without hidden context from this session.
