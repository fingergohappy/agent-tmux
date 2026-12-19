---
name: remote-dispatch
description: |
  Dispatch a task over SSH to an agent (dsh, Claude Code, Codex, ...) running in a tmux pane on another machine, keeping a single copy of the channel document on this machine under docs/tmux-channel/ and sending only a pointer stamped with your return SSH alias and pane id. Use whenever the user wants work handed off to a pane on another host — "派给 mbp 上的 %213", "让 mini 那边跑一下", "跨机派单", "通过 ssh dispatch", "dispatch over ssh", "send task to remote host/pane". Delivery is fire-and-forget: it returns the moment the pointer lands and never waits or polls; the receiving agent reads the document over SSH, appends its report back over SSH, and knocks back through its remote-reply skill with a one-line DONE: / BLOCKED: / QUESTION: status.
argument-hint: "[--reply-host <return_host>] <remote_host> <pane_id> [<task>]"
---

# remote-dispatch

Hand a task to an agent in a tmux pane on another machine over SSH, keeping a single copy of the channel document on **this** machine, then get out of the way.

This is the cross-machine counterpart of `tmux-dispatch`. For two panes on the same host, use `tmux-dispatch` instead.

Two rules shape everything below.

**One document, on this machine.** The brief lives in `docs/tmux-channel/` on the dispatcher's host; do not copy it to the remote machine. What travels over SSH into the remote pane is only the pointer (`<reply_host>:<abs_path>`), an optional one-line headline, and the return stamp. Keeping one copy stops the two machines from drifting apart across follow-up rounds.

**Deliver, then stop.** Do not poll `ssh <host> tmux capture-pane` in a loop. The stamp tells the remote agent where to read the document, where to append `## Report`, and which `<reply_host> <pane_id>` to knock with `DONE:`, `BLOCKED:`, or `QUESTION:`. And do not kill the remote pane — it belongs to the user's layout on that host.

## Resolve host, pane id, and reply host

You need all three before running the script:

1. **Remote host (`<remote_host>`)**: the SSH alias you use to reach the worker machine (e.g. `mbp`, `mini`, `ffl`).
2. **Remote pane id (`<remote_pane_id>`)**: always check live with `ssh <remote_host> 'tmux list-panes -a -F "#{pane_id}  #{session_name}:#{window_name}  #{pane_current_command}  #{pane_current_path}"'` — never trust a pane id from memory. Bare digits (`213`) mean `%213`. If the target pane is ambiguous, ask the user in plain prose rather than guessing.
3. **Return SSH alias (`--reply-host <return_host>`)**: the SSH alias the **remote** machine uses to SSH back to *this* machine (for example, `ffl` or `fedora` when dispatching from Fedora to `mbp`, or `mini` when dispatching from Mac mini). Do not assume `hostname -s` matches that alias. You can also export `REMOTE_DISPATCH_REPLY_HOST` in your environment. By default the script verifies that `<remote_host>` can `ssh -o BatchMode=yes <return_host> true` before pasting anything; pass `--no-check-return` only if you intentionally skip that check.

## Pre-flight check on the remote pane

If you aren't sure what's on screen, run `capture-pane` once before dispatching:

```bash
ssh "<remote_host>" 'export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"; tmux capture-pane -p -t "<pane_id>" | tail -n 15'
```

If an interactive menu is open (e.g. `"Enter to select"`), do **not** dispatch — your Enter would pick a menu option. Surface it to the user first.

## The channel document

Create `docs/tmux-channel/<YYYYMMDD-HHMM>-<slug>.md` on **this** machine (under `git rev-parse --show-toplevel`, falling back to cwd). It is append-only: task, report, follow-up, and second report all accumulate in the same file.

```markdown
# <short title>

- panes: <reply_host> %5 → <remote_host> %213
- repo: /path/to/repo

## Task — <reply_host> %5 → <remote_host> %213 — 2026-12-19 19:30

<self-contained brief>

## Report — <remote_host> %213 → <reply_host> %5 — 2026-12-19 19:55

DONE: <the remote agent appends this over SSH, evidence below the status line>
```

Keep the `## Task` / `## Report` / `## Follow-up` headings in English — `remote-reply.sh` refuses to knock unless the last section starts with `## Report` (or `## 回报`).

## Write a standalone brief

The remote agent has zero context about this conversation and sits on a different filesystem:

- **Distinguish local vs remote paths explicitly.** Label files on this machine as `<reply_host>:/abs/path` and files/artifacts on the worker machine as `<remote_host>:/abs/path`.
- **Keep remote artifacts on the remote machine.** Screenshots, PDFs, or logs generated there stay there; ask the remote agent to report their absolute paths on `<remote_host>` so you can `scp` them if needed.
- **Expand every pointer and state the finish line.** No "刚才那个报错" or "继续测"; inline exact URLs, commands, expectations, and what "done" looks like.
- **Fence off fragile actions** and keep uncertainties visible.

## Script paths

All `scripts/` paths are relative to **the directory containing this SKILL.md file**. Resolve to an absolute path before running anything:

```bash
SKILL_DIR="<absolute path of the directory holding this SKILL.md>"
```

## Send it

```bash
bash "$SKILL_DIR/scripts/remote-dispatch.sh" --reply-host "<return_host>" "<remote_host>" "<pane_id>" "docs/tmux-channel/<name>.md" "<one-line headline>"
```

Options:
- `--reply-host <ssh_host>` (or `REMOTE_DISPATCH_REPLY_HOST`): required SSH alias the remote host uses to connect back.
- `--no-check-return`: skip verifying that `<remote_host>` can SSH back to `<return_host>` in BatchMode.

Send only through this script — never hand-craft `ssh ... tmux send-keys` with task text. The script checks the document exists and is non-empty, resolves its absolute path, warns if it sits outside `docs/tmux-channel/`, validates the remote pane id with `list-panes` (failing closed so nothing lands in an active pane), puts Homebrew/`~/.local/bin` on the remote `PATH` (for macOS non-login SSH shells), checks the return SSH alias, uses bracketed paste, sends Enter as a separate command, deletes its tmux buffer, and prints the last lines of the remote pane as a receipt.

## After sending

Report which `<remote_host> <pane_id>` you dispatched to, the local channel document path (`<reply_host>:<doc>`), one line on what you handed off, and the receipt lines. Then stop and move on.

Read the receipt carefully:
- If the remote agent is mid-task, note that your dispatch is queued rather than started.
- If the pane shows a shell prompt or an unrelated program/menu, surface that immediately instead of reporting a clean handoff.

## When the reply arrives

It lands in your pane as:

```
DONE: <one line>
Report in: /abs/path/to/docs/tmux-channel/<name>.md

[reply from <remote_host> tmux pane %213, re: the task you dispatched. The status line above is the outcome; the evidence behind it is the last "## Report" section of that document.]
```

- `DONE:` closes the round trip — do **not** send an acknowledgement back (it would start another turn over there).
- `BLOCKED:` means the task is stalled until you act.
- `QUESTION:` means the remote agent is waiting for an answer.

Always read the `## Report` section in the channel document before relaying claims to the user. To continue with a `QUESTION:` / `BLOCKED:` or the next batch, append a `## Follow-up` section to the same document and run `remote-dispatch.sh` again.
