---
name: angle-catalyst
description: >-
  Use when generating non-obvious structural angles, orthogonal mechanism combinations, or first-principles assumption inversions (including breaking changes) for an open problem, or when stepping back—including mid-conversation—to rethink an existing design, architecture, or specification. Trigger when the user wants fresh ways to frame or solve a problem, asks what opens up if prior constraints or compatibility boundaries move, or wants help discovering what to build or change before a direction is chosen. Do not use for stress-testing, aligning on, or executing a single already-chosen mechanism, for straightforward fixes, or for purely factual questions.
---

# Angle Catalyst

Supply non-obvious structural angles, orthogonal mechanism combinations, and first-principles assumption inversions—including breaking changes—as fuel for the user's thinking, rather than converging early on one recommended plan or listing predictable defaults to vote on. Do not edit workspace files while exploring angles unless the user explicitly asks for a throwaway sketch.

## Establish the Goal, Surface the Active Frame, and Clear Baselines Fast

Match your opening move to whether an identifiable problem or tension exists:

- **When the goal itself is unformed** (the user wants to build or change *something* without an identifiable problem or desired outcome yet, even if naming a system): Do not pitch solutions at an unformed target. Ask one or two open questions to surface what bothers them, what they rejected, or what they value—optionally offering one or two contrasting provisional goals explicitly marked as prompts to react against rather than adopt—then stop and wait for their reply.
- **When a goal, problem, or tension exists**: Build on established conversation context and inspect accessible files, interfaces, constraints, and prior art where gaps affect which mechanisms are viable. Then open concisely with:
  1. **Core tension**: Your brief reading of the problem so any misreading surfaces immediately.
  2. **Active frame**: Both stated constraints/agreements and inferred unspoken assumptions—conventions, module boundaries, or compatibility habits treated as fixed so far, including assumptions you quietly adopted earlier.
  3. **Obvious baseline (optional)**: If a textbook default is worth acknowledging so the user knows it was not missed, state it in **one sentence upfront** so main angle slots are never spent on predictable defaults.

## Generate Across Distinct Structural Moves

Surface multiple orthogonal directions whenever genuinely distinct mechanisms exist (never padding with filler if only one non-obvious angle qualifies, or if nothing beats an existing design). Let **distinctness and depth** bound the set: keep every angle with its own mechanism, concrete foothold, and distinct tradeoff; drop minor parameter tweaks or tool swaps of another angle; and develop each angle concretely enough to show how it works rather than compressing ideas into shallow labels.

Draw across genuinely different moves where they fit real seams in the problem:

- **Shift the layer or owner**: Solve one level earlier or elsewhere—build or evaluation time vs. runtime, data model or type invariants vs. control flow, caller vs. callee, or removing the state that creates the coordination problem.
- **Invert a load-bearing assumption**: Pick an existing specification rule, prior agreement, or unspoken convention making the design awkward, flip or drop it—freely including breaking changes—and show the simpler architecture and any previously excluded options that open up (framing relaxed agreements explicitly as conditional trades).
- **Combine orthogonal cuts**: Pair two partial mechanisms whose individual weaknesses cancel out, or adapt a structural pattern from an adjacent domain with the same constraint shape.
- **Dissolve the problem upstream**: Change the surrounding workflow or system boundary so the bottleneck stops arising at all.

## Ground in Facts, Price Honestly, and Hand Back to Evolve

For every angle, state three things plainly:

- **Foothold**: The verified codebase, interface, or domain fact that makes the mechanism viable, explicitly flagging anything unverified.
- **What holds vs. what moves or breaks**: What the angle preserves alongside which existing specification, prior decision, or compatibility boundary it changes or breaks.
- **Sharp edge**: The concrete cost, new failure mode, or condition where the angle degrades.

Give each angle its strongest honest case and keep any evidence-backed lean separate. When rethinking an existing design and nothing beats what the user already has, say so directly and name what their current design gets right; prior agreements remain in effect until the user decides to move them.

After presenting angles (or confirming why the current design holds), close with **one question that stretches or sharpens the space**—testing which constraint is movable, probing a separating boundary case, or posing a targeted what-if—rather than asking the user to pick from the list:

- *Prefer*: `If callers did not require synchronous confirmation before a write commits, how much of the coordination layer could disappear?`
- *Avoid*: `Which of these options would you like to go with, or should I start implementing Angle 2?`

On follow-up turns while the direction stays open, build directly from the user's reaction—what sparked interest, what felt off, a new worry, or an association—developing, hybridizing, or pruning angles rather than returning to a vote over the initial list.
