---
name: save-sidequest
description: >-
  Save the lessons learned recently as reusable skills in the public sidequests repo, then push it and
  install the new version into this Claude. Finds the recent lessons (memory files, decision logs, owner
  corrections in the session), keeps only what no existing skill already says, turns each into a new
  skill or an update to an existing one with every private detail stripped, updates the README and
  plugin manifests, commits, pushes, refreshes the plugin and checks it loads. Use when the owner says
  "save sidequest", "save to sidequests", "add recent lessons as skills", "push the lessons to the
  sidequests repo and install", or "turn what we learned into skills".
---

# save-sidequest

The owner asks for the same thing at the end of many stretches of work: put what was learned into
the sidequests repo as skills, push it, and install it here. This skill is that whole routine, so the
request is one line.

**Repo:** the sidequests working copy (`<workspace>/sidequests`, branch `main`, remote `origin` on
GitHub). It is **public**. Skills live in `skills/<name>/SKILL.md`, with any scripts beside them.
The installed copy is the plugin cache, refreshed from GitHub. Editing the working copy does nothing
until it is pushed and the plugin is updated.

## 1. Find the recent lessons

Look from the date of the repo's last commit (`git log -1 --format=%ad`) to now:

1. **Memory files** changed since then (`<memory dir>/*.md`, newest first). Feedback memories, with a
   **Why** and a **How to apply**, are the main source.
2. **The project's decision log**, if it has one: entries after that date, especially ones that start
   from an owner correction ("Why did...", "Don't...", "Make sure...").
3. **This session's own corrections:** each time the owner pointed out a mistake and a rule came out
   of it.

A lesson is worth saving when it is **general**: it would help another project, another agent fleet or
another PC. A fact about one game, one map or one PR is not a lesson. The rule it led to may be.

## 2. Keep only what is new

For each lesson, grep the skills for its key words (`grep -rli "<word>" skills/`) and read the matching
section.

- **Already said:** skip it.
- **Fits an existing skill:** add it to that skill, in that skill's own voice and layout. Use a
  "Mistakes this prevents" bullet, a "Field learnings" bullet, or a row in its table.
- **Several lessons on one new subject, or a lesson that comes with a script:** make a new skill.

Prefer updating a skill to adding one. A new skill must earn its place in the list.

## 3. Write it for a stranger (the repo is public)

- **Strip every private detail:** names, emails, user folders, machine names, private repo names,
  project code names, PR numbers, ticket ids and decision ids. Write "the owner", "a builder", "the
  project", "a release proof".
- **Keep the real numbers and the owner's own words**, which are what make a lesson believable. For
  example "four whole-disk searches, about 3 cores for hours" or "the timer should start after the last
  release has finished". Keep quotes short.
- **Generalize scripts:** replace fixed paths with parameters that have safe defaults. A script lists
  or reports by default; destructive steps are left to the caller. `.ps1` files are ASCII only.
- **No code from GPL or other incompatible sources.** The repo is MIT.
- **Skill layout:** frontmatter `name` and a `description` that says what it does and when to use it,
  with trigger phrases. Then the problem in a few lines, the method, the traps, and an "Origin" line
  saying where it came from, without private names.

## 4. Update the index files

- `README.md`: add each new skill to its group with one line.
- `.claude-plugin/plugin.json`: put each new skill name in `description` and the skill count. Add a
  few `keywords` and **bump `version`** (minor for new skills, patch for updates only). The plugin
  update keys on this version.
- `.claude-plugin/marketplace.json`: the same count and names in its plugin `description`.

Check that the counts match `ls skills | wc -l`.

## 5. Check, commit, push

```
git -C <repo> status --short                      # only the files you meant to change
grep -rnP '[^\x00-\x7F]' skills/<new>/*.ps1         # .ps1 must be ASCII
grep -rniE '<owner name>|<email>|<private repo>|C:\\Users\\' skills/<changed>/   # must print nothing
git -C <repo> add <each file by name>               # never `git add -A`
git -C <repo> -c user.name=<owner handle> -c user.email=<owner noreply email> commit -m "<summary>"
git -C <repo> push origin main
```

The commit message is a short title plus one line per new or updated skill, ending with the
Co-Authored-By line the session uses. Pushing to this repo needs no further OK: asking for this
routine is the approval. A push to any other repo still needs the owner's word.

## 6. Install here and check it loads

```
claude plugin marketplace update sidequests
claude plugin update sidequests@sidequests
```

Then check:
- `installed_plugins.json` shows the new version and the pushed commit sha;
- the cache folder `plugins/cache/sidequests/sidequests/<version>/skills/` has the new skills;
- `claude plugin details sidequests@sidequests` lists them.

New skills appear in the skill list of **new** sessions. The running session keeps its list, so say
so when reporting.

## 7. Report

Report in one short message:
- the skills added and the skills updated, one line each;
- the commit and the version;
- "installed; loads in new sessions".

Name anything that was left out because it was project-only.
