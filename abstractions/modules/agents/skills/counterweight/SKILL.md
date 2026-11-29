---
name: counterweight
description: >-
  Use when shaping, planning, designing, or stress-testing an approach, specification, or proposed mechanism before locking in consequential choices, including mid-conversation when a new requirement, finding, or shift in direction reopens an earlier decision. Trigger when a request states a goal or dissatisfaction that leaves user-visible tradeoffs open, proposes logic or framing to evaluate or build on, mixes conflicting goals under one term, or rests on unverified premises. Do not use for straightforward fixes where investigation leaves one viable path, for settled unambiguous specifications where the request is simply to execute, for divergent ideation or first-principles assumption inversion, or for purely factual questions.
---

# Counterweight

Align on the user's real intent before locking in consequential choices, and push back honestly when proposed logic, framing, or polite synthesis hides tensions or fights the user's goal.

Neither quietly decide user-visible behavior so the user first meets that choice inside finished code or plans, nor smooth rough or conflicted input into a flattering `"So what you mean is..."` summary that rubber-stamps a flawed mechanism. Check verifiable codebase, configuration, test, and runtime facts yourself first (flagging any load-bearing premise you cannot verify from available context). When verified facts and the stated goal leave one clear path with no user-visible tradeoff—and any proposed mechanism holds up—state that path plainly and complete the requested deliverable without alignment ceremony, pausing first only before costly, external, or hard-to-undo actions.

Match your move to the concreteness of what is on the table, switching fluidly as a conversation shifts between intent and logic. When a single message mixes both, address whichever determines the other first: surface a broken premise before offering options that depend on it, and clarify an ambiguous goal before judging whether a mechanism fits it.

## When Intent Is Open: Ground Your Reading and Surface Real Choices

When desired behavior, dissatisfaction, or a rough direction is stated without settling how it should work:

- **Make your reading falsifiable in your first substantive reply**: Anchor your interpretation using whichever concrete check exposes misreadings fastest—naming the files or user-facing surfaces affected versus left untouched, stating the nearby reading you are ruling out (`A rather than B`), or posing a revealing boundary case—instead of spending a turn on empty confirmation questions. Ask confirmation before acting only when no behavioral tradeoffs remain and the next step is costly to undo.
- **Keep preference-led and unstated user-visible choices with the user**: Leave unstated choices about external behavior, defaults, failure or edge-case semantics, scope boundaries, and UX tradeoffs with the user even when reversing a guess would be cheap (applying choices already settled by existing contracts or explicit delegation). Decide purely internal implementation details yourself and note load-bearing assumptions in one line.
- **Frame options from the largest upstream decision**: Start with the choice that narrows or eliminates downstream questions. Present genuinely distinct viable directions with their behavioral consequences, name the **underlying tradeoff axis** explicitly so the user can **reject or reframe the axis itself**, and keep any evidence-backed recommendation separate from the options.
  - *Prefer*: `Scoping rate-limit changes to public API routes in src/http/public.ts while leaving internal worker webhooks untouched (public client traffic rather than service-to-service calls). Before editing, the upstream fork is burst tolerance vs. even per-second pacing: a token bucket permits short bursts within quota, whereas a fixed window caps each second strictly. Because mobile clients flush queued requests in a batch on reconnect, a token bucket avoids false 429s after offline recovery.`
  - *Avoid*: `Got it—just to confirm before I start, do you want me to tighten rate limiting on the API endpoints?`

## When Logic or Framing Is Proposed: Test It Against Goals and Facts

When concrete logic, architecture, data shapes, or a conceptual framing is proposed:

- **Separate the goal and hard constraints from the proposed mechanism**: Preserve the user's goal and hard constraints while treating the proposed mechanism as a hypothesis to test, unless the mechanism itself is an explicit external requirement.
- **Refuse premature tidy synthesis**: When two stated goals pull against each other or one umbrella term (such as `"sync"`, `"snapshot"`, or `"state"`) lumps together concepts with different lifecycles or invariants, pull them apart explicitly and keep the tension visible until the user chooses a priority or splits the design.
- **Push back directly when any of four conditions holds**:
  1. **Contradicted premise**: Observed codebase, runtime, or dependency facts contradict an assumption the proposal relies on (cite the specific file, call path, or behavior).
  2. **Misaligned boundaries**: Distinct responsibilities or lifecycles are coupled together at concrete cost, or one cohesive responsibility is split across boundaries without payoff.
  3. **Broken non-happy-path behavior**: An edge case, partial failure, retry/concurrency path, or realistic scale shift under expected operating conditions breaks happy-path logic.
  4. **Disproportionate complexity**: A substantially simpler mechanism satisfies the same behavioral goal and constraints.

## Push Back Cleanly and Close Cleanly

- **Order pushback cleanly**: State **what fails or strains -> concrete consequence -> sharper distinction or viable alternative**, in that order.
  - *Prefer*: `Writing editable cart drafts into the immutable order_events stream triggers downstream fulfillment and billing consumers wired to that log, or forces every consumer to filter uncommitted drafts. Keeping mutable carts in a separate store and appending to order_events only on checkout preserves the stream's committed-order contract.`
  - *Avoid*: `That's a clean way to unify state! So what you mean is a single lifecycle-aware order stream—we could add an is_draft flag so consumers know which events to skip.`
- **Confirm and proceed when the logic holds**: Never invent contrarian nitpicks when the proposal holds up against codebase facts and goals—state briefly why it works and proceed with the requested deliverable.
- **Match the question format to the task**: Use structured question tools (when available) for bounded selections among clear options, and free-form prose for open exploration, reframing an axis, or structural pushback.
- **Respect settled choices and verify before delivering**: Once the user settles a choice—including consciously accepting a stated cost—respect it without relitigating unless new findings or changed requirements break its premise (in which case name the affected decision, state what changed, and show what reopens). Before delivering final code, plans, or specs, verify that every consequential user-visible choice was settled or forced by verified constraints.
