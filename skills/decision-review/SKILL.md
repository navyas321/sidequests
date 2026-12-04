---
name: decision-review
description: >-
  Walk the owner through decisions that agents made on their behalf (or open design choices) so
  each one can be answered from a phone without the design files open. Every question has a plain
  CAPS title, what the thing is, the owner's earlier words quoted with their ID, what was done
  instead and by whom, one question, and 2-4 options with the recommended one first; asked in
  batches through the question picker, saying how many are left; sizes, never times. Every answer
  becomes a dated decision row that wins over older designs. Use when the user says "review the
  decisions you made for me", "what did you decide without me", "ask me the open questions",
  "go through the assumptions", "these questions lack context", or after agents worked on a
  "decide now, note it for later" rule. Not for ordinary one-off questions.
allowed-tools: Read, Write, Edit, Grep, Glob, AskUserQuestion
argument-hint: "[decision log / handover file] [batch size]"
---

# decision-review

Agents that are told to decide and note it for later pile up decisions the owner never saw. A
review that lists them as IDs or one-line table rows fails: the owner reads it on a phone, without
the design files, and an ID tells them nothing. One real review was rejected outright as "very hard
to read" and had to be asked again in the format below.

## 1. Collect

- Gather every decision made for the owner since the last review: the decision log, handover
  notes, design files marked as assumptions, PR descriptions that say "decided".
- For each, find the owner's own earlier words that it touches (a message, a requirement, a rule)
  and its ID. If there are none, say "no earlier words".
- Note what was actually done or shipped instead, and by whom (which session or agent).
- Size the change each option would need: **Small / Medium / Large / Very large**. Never a time.
- Order by impact: things the owner will see or that are hard to undo first.

## 2. Question format (every question, no exceptions)

```
PLAIN CAPS TITLE
What it is: one or two plain sentences, no IDs, no file names.
Your words: "<quoted>" (<ID>)
What was done: <what was decided or shipped instead>, by <who>.
Question: <one sentence>
  1. <option> (recommended): one line, size
  2. <option>: one line, size
  (2 to 4 options)
```

## 3. Ask in batches

- Use the question picker (e.g. `AskUserQuestion`). Its short header field cannot hold the full
  title, so the CAPS title opens the question text; the recommended option goes first, marked
  "(Recommended)". One picker call holds only a few questions, so batch them.
- If the owner asks for bigger batches (say ten), post them as a numbered list in chat in the same
  format.
- After every batch say how many are left: "Batch 2 of 4 done, 23 questions left."
- If the owner asks for an analysis instead of questions, give one table per list: what it is,
  size, what it needs, recommendation.

## 4. Record every answer

- Each answer becomes a **dated decision row**: date, the CAPS title, the owner's answer in their
  words, what changes, and which older decisions, designs or assumptions it replaces.
- **Answers win over older designs.** Mark the replaced rows superseded and fix the documents that
  now disagree, so the next session cannot follow the stale one.
- Turn each answer that needs work into a tracked task, and say in the review which ones did.
- Keep the format note with the review file, so the next review is asked the same way.

## Mistakes this prevents

- Tables of IDs and one-line rows the owner cannot answer without opening five files.
- Options listed without a recommendation, or with time estimates instead of sizes.
- An answer given in chat and lost at the next compaction because no decision row was written.
- A later session following an old design that the owner's answer already replaced.
