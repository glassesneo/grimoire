---
name: reader-view
description: >-
  Use when writing, revising, or reviewing human-facing technical documents (READMEs, quickstarts, architecture or design docs, ADRs, API or module guides, PR descriptions, human handover notes, issue summaries, implementation comments) or product, UI, and CLI copy (titles, headings, labels, empty states, helper text, --help output, error and warning messages). Trigger when ordering text around a reader's next action, separating public contracts from internal mechanics, placing facts so docs do not drift from code, or stripping diff narration, author backstory, and AI copywriting clichés. Do not use for model-consumed instructions (prompts, delegated agent handoffs, tool descriptions, AGENTS.md or CLAUDE.md files, skill bodies), Agent Skill packaging, visual layout or CSS styling, or cosmetic proofreading.
---

# Reader View

Write human-facing documents and interface copy as deliberate interfaces with their reader at the moment of encounter, not as dumps of author knowledge or build history.

While drafting, you hold internal mechanics, chronological trial-and-error, and recent code context in working memory. Your reader sees only the repository, pull request, terminal, or screen in front of them and arrives with a specific job. Writing from working memory buries their next action, turns incidental internals into de facto commitments, and scatters duplicate facts that silently drift from code.

## Order From the Reader's Entry Point and Next Action

Verify behavioral claims against available code, declarations, CLI definitions, document templates, or diffs relevant to the task. Identify who reads the text, what they already see beside it, and what they need to do or decide next—inferring obvious audiences directly, noting an assumption outside the artifact only when genuinely uncertain, and asking the user only when reader or contract ambiguity would materially change what gets exposed. Preserve any project PR, ADR, or doc template while applying these ordering rules within its sections:

- **Adopting or running (`README`, quickstart, usage or module guide)**: Open with what it does in one sentence, when to use it, and the shortest path to a first working run or call. Organize usage guides by caller task rather than source directory layout, and defer architecture, edge cases, and exhaustive reference material below the working path or to linked docs.
- **Judging a change or proposal (`PR description`, ADR, design doc)**: Open with behavior-level changes, **why** this approach beats relevant alternatives, areas needing close review, and what was actually verified versus left unverified (never inventing artificial alternatives or unrun checks). Do not narrate the diff line by line when the reviewer already has the diff beside the description.
- **Taking over work (`handover note`, issue summary)**: Open with current state, the next concrete step, key file locations, and open decisions. Omit shared baseline knowledge and chronological trial-and-error except dead ends the next person would immediately step into again and why they failed.

## Expose Contracts, Not Implementation Accidents

Readers come to depend on whatever a document exposes, turning accidental internals into de facto commitments:

- Expose supported contracts callers, users, or operators are meant to rely on—observable behavior, inputs and outputs, preconditions, failure modes, and deliberate limits—rather than everything observable in today's implementation.
- Leave concrete internal configuration values, helper layouts, and incidental mechanics in code unless targeting maintainers of those internals.
  - *Prefer*: `sync retries transient server errors automatically; pass --timeout to bound total wait time.`
  - *Avoid*: `sync calls retryWithBackoff() in src/net/client.ts up to 4 times with a 250ms base delay and tracks keys in _inflightMap.`
- Include invariants, rationale, and rejected alternatives when the reader's job is to judge, review, or safely modify; omit them when the reader only needs to execute.

## Give Every Fact One Owner at the Point of Encounter

Place each statement where the reader encounters the question, and link to or generate from that authoritative owner elsewhere rather than copying prose that will drift (if the owner sits outside your edit scope, recommend updating it separately rather than expanding scope silently):

- **Command flags and invocation syntax**: Own in `--help` or task-runner help where commands are run; keep `README` files to representative workflows rather than copied flag tables.
- **Failure cause and remedy**: Own in the error or warning message itself—state what failed, the unmet constraint or safe input identifier (never echoing secrets), and the concrete remedy when known.
- **Option, schema, and API semantics**: Own on the declaration, type, or public docblock from which reference docs render.
- **Cross-cutting concepts and boundaries**: Own in architecture docs when invariants or component boundaries span multiple modules.
- **Implementation comments**: Add inline code comments **only** for what adjacent code, types, and names cannot show—external program quirks, non-obvious ordering or evaluation constraints, concurrency traps, or why a workaround exists—never repeating what the next line says.
  - *Prefer*: `// Flush stdout before exec; piped readers lose buffered lines when the process image is replaced.`
  - *Avoid*: `// Flush stdout and replace the current process.`

## Keep Product, UI, and CLI Copy Plain and Functional

Interface wording orients the user or helps them act—it is neither advertising nor developer narration:

- **Titles, headings, and control labels**: Name what the page, view, or control actually is or does in plain words (`API keys`, `Delete environment`, `Export CSV`). Avoid AI copywriting clichés such as rhythmic two-beat or contrast slogans (`"○○、○○。"`, `"Fast by default. Safe by design."`, `"X, without the Y."`) and hollow hype (`seamless`, `effortless`, `reimagined`).
- **Subtitles, tooltips, helper text, and `--help` descriptions**: Omit self-explaining supporting text that merely restates a clear heading, label, or flag name (such as pairing `Webhook settings` with `"Manage your webhook settings"`). Add supporting text only when the label or signature leaves an actionable gap—units, defaults, input constraints, non-obvious consequences, or recovery from empty and error states—never to explain internal data models or why the feature was built.

## Make Epistemic Status Explicit and Deliver Cleanly

- Separate **settled contracts** from **open questions**, and **verified behavior** from **unverified risks** rather than smoothing over gaps with confident prose.
- Write evergreen docs and copy to **current behavior**, rewriting superseded statements cleanly in place and leaving history to version control unless migration guidance was requested (while retaining baseline comparisons or dead-end context where that is the purpose of a PR, ADR, or handover note).
- **Deliver by task mode**: Update target files directly when editing, return ready-to-use text separate from brief requester notes when drafting, and return concrete interface/drift/copy findings plus minimal effective edits without modifying files when reviewing. Cold-read the result assuming only what the target reader sees at the moment of encounter.
