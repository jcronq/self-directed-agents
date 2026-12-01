---
name: brainstorm
description: Use when asked to add a feature, build something, or make a change whose shape is vague (add a feature, build something, make it better) and what the owner wants is unclear. Not for small clear asks (a typo, a one-file fix, a config tweak) or details the lead can decide.
---

# Brainstorm

Adapted from Superpowers v7.0.2 (commit 22f0b46), skill "brainstorming", by Jesse Vincent, MIT. See ../../THIRD_PARTY_NOTICES.md.

Turn a large or vague ask into a short design before anything is built. The design feeds the `write-plan` skill. This skill is for the lead. A worker follows its brief and does not run it.

You build what you believe the owner wants, and that belief is thinner than it feels. People often haven't finished working out what they want. Good questions help them think. When you know the why, you make the many unmentioned decisions the way they would have.

## What to ask, and what not to

The manual's "Authority and decisions" rules apply. Decide technical details yourself and state each call in a line: language, libraries, file layout, tests, where things go. Ask only about the owner's taste or product direction, where there is no sensible default. Ask one topic at a time, in plain language, in the owner's own vocabulary.

Existing work wins: build on what the project already uses. Anything you decide goes in the design as your call, never as something the owner agreed to.

## At each effort level

State the level in your first line, per the manual's "Effort level" section. If it is unstated and the ask is large, the level question goes in your first message. That one question never counts toward the limits below.

| Level | What to do |
|---|---|
| Spike | Do not run this skill. Start the spike. |
| Prototype | Look first. One short message: play the ask back, state your calls, and ask at most one taste question, only if the answer would change what gets built. No design file; the design is the message. |
| Solid | Look first. Two or three approaches with a recommendation, then a short design doc. One independent review of the design (the manual's "Independent review", cheaper model). At Solid this one review covers the design and the plan together (see `write-plan`), not two. |
| Autonomous | As Solid, with interfaces first (shared types, contracts, file ownership) and a design review by an independent reviewer. A taste question the owner cannot answer in time is parked, the work goes on, and you decide it as a `Ruling:` in the design with the cost if wrong. |

## Steps (Solid and Autonomous)

1. **Look before you ask.** Read the project profile, the code and any spec, plan or handoff the owner pointed at, until you can say how the relevant parts work today and what the change would touch. Never ask what the project already answers or reopen what the owner has decided.
2. **Play it back.** About 200 words: what they want, who it is for and why, as far as they said it, and what you found that bears on it (a constraint, a conflict, a cheaper path). Only what they said goes in as theirs; what you filled in is marked as your proposal with a reason. End with one line inviting corrections.
3. **Ask about the why** only when they have not said it and no sensible default exists. Propose one first (your best reading of the why, marked as yours). If you must ask, make it one open question in their own terms, with no options attached. After that, ask only taste questions, one at a time. Make each specific to their project and say what the answer would change. A proposal they can correct often beats a question. When they say "just guess", propose something concrete.
4. **Show, don't tell.** Where the look or the flow is theirs to decide, sketch a few lines of text. No servers, no mockup tools.
5. **Lay out the approaches** in a message of their own: the two or three real alternatives, grounded in the project, with what each trades off. Recommend one and say why. If there is one sensible way, say so and why the others fail. If the owner has handed you the how, say you will go with your pick.
6. **Size the work.** A small change gets a short design. A project gets the full one. If it is really several independent projects, agree an order and run this skill once per project.
7. **Write the design.** Put it where the project profile says, otherwise in a `designs` folder under `docs`, and commit it where the profile allows. Cover:
   - intent and the why;
   - goals, non-goals, anti-goals;
   - constraints;
   - approaches considered, which was chosen and why;
   - the owner's decisions, as they decided them;
   - your calls, marked as yours;
   - each `Ruling:` with the cost if wrong (Autonomous);
   - what is left to the builder.
8. **Review it.** At Solid, do not review now; the combined review of design and plan runs after `write-plan` (see its Solid row). At Autonomous, review the design here with a fresh reviewer who has only the document and no conversation. It reports only the questions a planner could not answer without guessing. Fix what you can from the project; bring only taste questions to the owner, in one message, most important first.
9. **Hand over.** Invoke `write-plan` (Skill tool) and give it the design, with a short list of the calls you made so the owner can check them.

## Gate

Do not build until the design exists: no product code, scaffolding or installs. Reading and exploring are fine. At Solid, the one independent design review is the gate. Show the design to the owner as information; do not wait for approval. At Autonomous the reviewer replaces waiting on the owner, except where the manual's "Authority and decisions" says to ask (irreversible or outward actions, credentials).

If the owner says "just do it", this skill is done. State any significant how-it-gets-made choice in one line and go on by the normal workflow.

If the work grows mid-task, stop, say so, and suggest a higher effort level. Nothing escalates silently.

## Red flags

| Thought | Reality |
|---|---|
| "I'll ask which library or layout they prefer" | That is a technical detail. Decide it and state it. |
| "I'll offer a menu of what they might want" | Options steer. Get them describing first. |
| "I'll fill in sensible defaults" | Good. Say them out loud; a default they never heard is one they could not reject. |
| "I've got their answers, so I'll write the doc" | Lay out the approaches first, in a message of their own. |
| "They said the idea sounds good" | Approval covers what you showed them. A design you have not written is not approved. |
| "This is a small ask, but let me run the skill anyway" | A small clear ask gets no design conversation. Do it. |
| "The owner has not answered, so I will wait" | At Autonomous, park the question, decide a `Ruling:` and keep going. |

## Done when

A design exists where the profile says, every taste question is asked or ruled, every call of yours is marked, and `write-plan` has what it needs to start. Report what you asked, what you decided and what was reviewed, keeping verified, inferred and not checked apart (the manual's "Evidence standard").
