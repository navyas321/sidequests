---
name: stray-process-scan
description: >-
  Find and stop stray processes that agent sessions leave running on a Windows PC: whole-disk searches
  (`find /`), orphaned `tail -F` / `grep` / `sleep` from piped watches whose session died, and duplicate
  wait commands, while leaving deliberate detached waits and real jobs alone. Ships a scan script that
  only lists; the agent stops each STRAY by process tree. Use when a build, proof or install is slower
  than it should be, when the owner asks "is something eating resources?", when the background-task list
  looks long, or as one step of every orchestrator heartbeat.
---

# Stray process scan

Long agent runs leave things behind. One night of a builder fleet produced, on one PC:

- four `find / -iname ...` searches (looking for a tool or a data folder), about 3 cores for hours,
  running through a release's install proof. The proof looked slow; only the proof's own processes had
  been checked, never the whole PC;
- six `grep --line-buffered` and six `tail -F build.log` from `cargo test | tail -F | grep` style
  watches whose sessions had ended 6 hours before;
- a `tail -f /dev/null` keep-alive from the day before, and an old CI watcher from a dead session;
- the same `wait-pr N` started two or three times by builders that re-ran their wait.

None of them did anything useful. The whole-disk searches cost real CPU; the rest cost nothing yet
cluttered the background-task list until no one could tell the live waits from the dead ones.

## The scan (run it every heartbeat, and whenever something seems slow)

```
powershell -NoProfile -ExecutionPolicy Bypass -File stray-scan.ps1 `
    -JobRecordDir <folder of running-job JSON records with a "pid" field> `
    -KnownPattern 'runner\.ps1"?\s+(loop|run-job)\b','installer\.ps1' `
    -OursPattern '(?i)my-project'
```

It prints the running jobs it knows, then `STRAY` lines, then one line per command an agent session
started, with the whole tree's CPU minutes and how busy it is in a 3 second sample.

1. **Stop every `STRAY` line by process tree:** `taskkill /T /F /PID <pid>`. Never stop only the
   top process; children of a shell keep running and keep their files open.
2. **Read the commands list.** A command nobody needs any more is a stray too: a wait on a PR that is
   merged or closed, a wait whose agent was stopped, a loop polling for a job that already finished.
   Stop it the same way.
3. **Tell the agent whose command you stopped**, so it does not start it again or treat the stop as a
   failure of its work.
4. If a STRAY was a whole-disk search, add the known paths to the builders' brief (see below).

## What counts as a stray

| Kind | How the script finds it | Why it is safe to stop |
|---|---|---|
| whole-disk search | `find /`, `find /c`, `Get-ChildItem C:\ -Recurse`, `where /r C:`, `dir /s C:\`, `rg ... /` | Never needed: the paths are known. In Git Bash `/` covers every drive. |
| orphan | a Git Bash program with no children whose Git Bash parent AND Windows parent are both gone; or a native process of yours (`-OursPattern`) whose parent is gone | Nothing will ever read its output. |
| dup-wait | two or more processes running the same wait command | The newest one is kept; the agent reads the same result from it. |

## Traps the script already handles (read before changing it)

- **The Bash tool's shell is `C:\Program Files\Git\bin\..\usr\bin\bash.exe`.** A path test for
  `\Git\usr\bin\` misses it; match `\Git\(bin\..\)?usr\bin\`.
- **A Git Bash program's Windows parent is often already gone while it is alive.** Git Bash emulates
  `fork`, and the forking stub exits. A "parent is dead" test on Windows pids alone flags live work.
  Use Git Bash's own table (`ps -al`: PID, PPID, PGID, WINPID) as well, and call a process an orphan
  only when both parents are gone.
- **A builder's detached wait, `( wait-cmd > result.txt & )`, is deliberate.** Its shell has lost both
  parents but still has a live child. List it as a command, never as an orphan.
- **Running jobs, the job runner, an installer** are known work: pass their record folder and command
  patterns, and their whole trees are skipped.
- **The owner's own services** (media servers, a node service, a headless browser) are not under
  `claude.exe` and do not match `-OursPattern`, so they are never listed. Do not widen the patterns until
  they are.
- **A wait that never exits on success.** A wait that ends only on red, conflict, merged or closed keeps
  running for every green PR until someone acts on it. Long-lived waits on open PRs are live work, not
  strays. A long list of them means PRs are waiting on the reviewer.

## Rules for builders that prevent strays

Put these in the builder brief:

- **Never search the whole disk.** List the known paths in the brief instead: the reference source
  checkout, the asset folder, the generated-data folder. If a path is unknown, ask the orchestrator.
- **Never `tail -F` (or watch) a log another process appends to.** On Windows, a follow-tail can hold
  the file. One killed a PowerShell installer on its next write. Read with `tail -n`.
- **Any search or watch you start ends with your turn.** Start a wait once; if you need its result
  again, read its output file instead of starting a second wait.

## Rules for a shared disk and for stopping things

- **Never delete another agent's scratch folder by date.** Before removing any folder, search the
  agents' state files and the running command lines for its name. Each agent lists the folders that
  must stay (its worktree, its base, its run folder) in its state file; cleanup keeps those.
- **Never put the 10-minute maximum timeout on a shell command.** Background commands and builders
  sat stalled behind one. Give a command the time it needs; long work is started detached, writes its
  progress to a log line by line, and is checked by reading the log, never by a command that waits.
- **Stop a background job by its own process tree, never its parent.** Kill the job's own pid with its
  children (`taskkill /T /PID <pid>`), then list the children to check none survived. The parent of a
  background shell can be the agent session itself: killing it ended the session and every agent in
  it. Before any tree kill, check the target is not the agent app or the shell the session runs in. A
  stopped job's child can keep a shared heavy slot for half an hour, so check the slot after a stop.

## Origin

Built during an orchestrator + four-builder game project on one Windows PC. The owner spotted the slow
proof and asked whether something was eating resources. The answer was four whole-disk searches. The
owner then asked for this scan as a heartbeat step, and for a check that none of the listed background
tasks was a stray. The first run stopped 18 processes; every wait it left was on an open PR.
