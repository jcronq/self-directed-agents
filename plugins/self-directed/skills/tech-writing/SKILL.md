---
name: tech-writing
description: Use when writing or revising any document longer than a short chat reply: design doc, README, guide, API doc, report, review finding, commit message, PR description, error message. Not needed for a one-line answer.
---

# Tech writing

**Rule:** a document exists to close the gap between what the reader knows and what the reader must know or do. Write for that gap.

Rules paraphrased from Google's courses (https://developers.google.com/tech-writing/one, https://developers.google.com/tech-writing/two, https://developers.google.com/tech-writing/error-messages) and developer style guide (https://developers.google.com/style/highlights, https://developers.google.com/style/accessibility), plus house rules. Google owns the originals.

Use this skill for any document beyond a short chat reply, at every effort level. A small ask (a typo fix, a one-paragraph note) needs only the checklist at the end. The house rules in the manual's section 12 win over any general advice here: a project's own comment rules (for example a 2-line limit) win over rule 35.

## 1. Audience and purpose

1. **Before writing, state the reader, their goal, what they already know, and what they must know or do afterward.** One line each, in your head or in a draft note.
2. Write for the reader's nearest knowledge, not their job title. A teammate on a related project knows more than a stranger with the same role.
3. Avoid the curse of knowledge: explain internal abbreviations and skipped steps for anyone outside the team. The wider the audience, the more you explain.
4. Use simple, culturally neutral words and no idioms ("Be that as it may" becomes "However"). Translation tools and non-native readers fail on idioms.
5. State your assumptions about the reader, and link to background instead of re-explaining it.

## 2. Words

6. **Give each thing one name and keep it for the whole document.** Two names read as two things.
7. Define a new term at first use, or link to its definition. Gather many terms into a glossary.
8. Spell out an acronym at first use with the short form in parentheses, then use only the short form. Skip the acronym if it appears only a few times.
9. Put a pronoun within about five words of its noun. Repeat the noun if another noun intervenes. "It", "they", "this" and "that" cause the most confusion.
10. Never start a sentence with a bare "This" or "That". "This lets users authenticate" becomes "This user ID lets users authenticate."
11. **Replace vague adjectives and adverbs with numbers, and keep sales language out of instructional text.** "Screamingly fast" becomes "225-250% faster".

## 3. Sentences

12. **Use active voice and name the actor.** "The file was deleted" becomes "The script deletes the file." Passive is fine only when the actor is unknown or irrelevant.
13. **Give each sentence one idea.** If a sentence has "or", a series or a drifting clause, split it or make a list.
14. Choose strong, specific verbs over "be", "occur" and "happen". "The exception occurs when dividing by zero" becomes "Dividing by zero raises the exception."
15. Delete "There is" and "There are" openers. Use a real subject.
16. Cut filler: "is able to" becomes "can", "at this point in time" becomes "now", "provides a detailed description of" becomes "describes".
17. **Put the condition before the instruction.** "If the build fails, check the log."
18. Address the reader of a document as "you", never "we". Write commands in active voice.
19. Use "which" with a comma for nonessential clauses and "that" without a comma for essential ones. Do not splice two sentences with a comma. Use a serial comma. Aim for under about 25 words a sentence.

## 4. Paragraphs

20. **Open each paragraph with its main point.** Busy readers skim only first sentences.
21. Keep each paragraph to one topic. Move strays out, including references to past or upcoming topics.
22. Aim for 3-5 sentences. Split past about 7. Merge a string of one-sentence paragraphs, or make it a list.
23. Where useful, answer what, why, and how (or how to verify) in one paragraph.

## 5. Lists and tables

24. Turn a run-in list of three or more items into a bulleted list. Use numbers only when order matters, and start each numbered step with an imperative verb.
25. Keep items parallel in grammar, category, capitalization and punctuation. The first item sets the pattern.
26. Introduce every list and table with a sentence ending in a colon. Give every table column a meaningful header and short cells. Use a table only when it is the best format.

## 6. Technical documentation

Applies to design docs, READMEs, guides and API docs.

27. **Put the key points in the first paragraph, then state scope, non-scope (only exclusions readers would expect), audience and prerequisites.** Keep the introduction lean. A lean introduction also makes the page stand alone.
28. Organize sections around what readers need, with task-based headings ("Install the plugin", not "Installation details"). Put text under every heading, never skip heading levels, and use sentence-case headings.
29. Explain why before how, and introduce information when it becomes relevant. Push history and background to the end or to links.
30. Relate new ideas to ones the reader already knows: "Similar to X, except for Y."
31. Use a figure only if it teaches. Write the caption first and put it after the figure. Keep one figure to about five bullets of content. Label arrows and give every image alt text. Do not paste pictures of text or terminal output.
32. Make link text meaningful on its own (no "click here"). Write "preceding" or "following", not "above" or "below".
33. **Make sample code build, do what it claims, and be tested.** Samples that break silently destroy trust. Run it before you publish it.
34. Show only the essential parts, but never drop correctness (such as an error check) for brevity. Use descriptive names, and avoid clever tricks and deep nesting.
35. Comment the non-obvious, and say why, not what ("# Retry twice because the server drops first requests."). Mark shortcuts ("# Error handling omitted for brevity."). Put long explanations before the sample, not inside it.
36. Say how to set up and run a sample and what output to expect.
37. Put code-related text in code font. Refer to a function or file by its symbol or path, not by line number.
38. Use unique, hierarchical headings, refer to controls by their label, and keep hard line breaks out of paragraphs unless the project's own convention wraps lines.

## 7. Error messages and failure findings

Rules 39-50 are in [error-messages.md](error-messages.md). They also govern a failure finding in a review or report: say what failed, name the value, and give the fix.

## 8. Reports to the owner, review findings, commits and PRs

The rules for these documents:

- A report follows the manual's section 3 (evidence: verified, inferred, not checked) and section 11 (lead with what needs the owner). Rules 11, 20 and 27 apply on top: main point first (after the items that need the owner), scope stated, numbers not adjectives.
- A report may say "I". A document for readers says "you".
- Write review findings in active voice with an actor: "I did not check the file", not "the file was not checked". Each finding gives the place (a symbol or path), the problem, and the corrected text.
- A commit subject is imperative and under about 72 characters. The body says why, not what the diff already shows.
- A PR description opens with the change and its reason, then the evidence. A page stands alone: no correction notes. Put a correction in a reply to the comment and fix the page.
- Name effort levels (Spike, Prototype, Solid, Autonomous), never a number.

## 9. Using an LLM to write

51. When drafting or revising with an LLM, name the role, audience, document type, reader goal and format. Constrain it to the supplied source material, and verify every output. Responses sometimes contain errors, and the model treats attached bugs as features.
52. Give a style guide or a sample to match, and ask for specific checks (passive voice, logic gaps, copy edits) rather than "improve this".

## 10. Self-editing checklist

Before you finish, check each item:

- Are the audience, goal and scope clear in the first paragraph?
- Is every sentence active, one idea, and free of filler?
- Is every term named once and every acronym defined?
- Do lists and steps follow the parallel and imperative rules?
- Can every vague adjective be replaced with a number?
- Does each sentence have a clear actor and verb, with "However", "Therefore" and "For example" linking separate sentences?
- Did you reread it after a break, or in a different format (or read it aloud)?
- Did a second reader, a separate reviewer agent, give specific feedback?

## Core rules

If you keep nothing else, keep these ten: rules 1, 6, 11, 12, 13, 17, 20, 27, 33 and 39. The manual's section 12 states them.
