---
name: remote-reply
description: |
  Report back over SSH to a dispatcher running in a tmux pane on another machine: read the channel document on the dispatcher's host, append a "## Report" section to that remote document over SSH, then knock on the dispatcher's pane with a one-line DONE: / BLOCKED: / QUESTION: status via remote-reply.sh. Use proactively — without being asked again — whenever a task arrived with a stamp like "[dispatched from <host> tmux pane %NN ...]" or "Task document: <host>:<path>" and you finish, hit a blocker, or need a decision; also when the user says "回报给远端主机", "通知远程 pane", "reply over ssh". This is the return half of remote-dispatch: the dispatcher never polls you, so staying silent looks like never having started.
argument-hint: "[<dispatcher_host>] [<pane_id>] [<doc_path>] [DONE:|BLOCKED:|QUESTION: <one line>]"
---

# remote-reply

Append your report to the channel document sitting on the dispatcher's machine over SSH, then knock on the dispatcher's tmux pane with a one-line status.

This is the cross-machine counterpart of `tmux-reply`. For a dispatcher on the same host, use `tmux-reply` instead.

Why this matters: the dispatcher does not poll you. An unwritten report — or a report saved only on this machine — leaves nobody knowing what happened.

## 1. Find the dispatcher host, pane id, and document path

All three are in the message that started this task:

```
Task document: devbox:/home/me/proj/docs/tmux-channel/20261219-1930-ui-tests.md

[dispatched from devbox tmux pane %98. That document lives on devbox, not on this machine -- ...]
```

Use the `<dispatcher_host>`, `<pane_id>`, and absolute `<doc_path>` verbatim. Never create a local copy of that document on this machine.

If there is no remote stamp, just answer the local user normally. If you're sure a remote reply is wanted but missing the host or pane id, ask in plain prose rather than guessing.

## 2. Read the task on the remote host

```bash
ssh "<dispatcher_host>" 'cat <doc_path>'
```

For long channel documents, use `ssh "<dispatcher_host>" 'sed -n "<start>,<end>p" <doc_path>'` to read the standing rules at the top and the latest `## Task` or `## Follow-up` section at the end. Earlier sections carry history and rules that still apply.

## 3. Append the report over SSH (order matters)

Always append to the **end** of the remote document, leaving everything above it untouched:

```bash
ssh "<dispatcher_host>" 'cat >> <doc_path>' <<'REPORT'

## Report — <this_host> [<this_pane>] → <dispatcher_host> <dispatcher_pane> — <YYYY-MM-DD HH:MM>

DONE: <one-line conclusion>

<evidence: what you saw, verbatim text/errors, commands & actual output, absolute paths on THIS machine for screenshots/artifacts, what you skipped or found inconsistent>
REPORT
```

Rules for the report:
- Keep the heading in English starting with `## Report` (or `## 回报`), preceded by a blank line so it cleanly separates from the previous section.
- Put the status line (`DONE:`, `BLOCKED:`, or `QUESTION:`) first in the body, matching what you will pass to `remote-reply.sh`.
- Keep local artifacts (screenshots, PDFs, logs) on **this** machine and cite their absolute paths on this machine — the dispatcher will `scp` them if needed.
- Never write passwords, login codes, or 2FA codes into the report.
- Never edit earlier sections in the document.

## Script paths

All `scripts/` paths are relative to **the directory containing this SKILL.md file**. Resolve to an absolute path before running anything:

```bash
SKILL_DIR="<absolute path of the directory holding this SKILL.md>"
```

## 4. Knock back on the dispatcher's pane

```bash
bash "$SKILL_DIR/scripts/remote-reply.sh" "<dispatcher_host>" "<dispatcher_pane_id>" "<doc_path>" "DONE: <one line>"
```

The script does **not** depend on any hardcoded skill path on `<dispatcher_host>` — it only needs `bash` and `tmux` there. It validates that:
- the status starts with `DONE:`, `BLOCKED:`, or `QUESTION:` (collapsing newlines and truncating past 160 chars),
- the remote document exists and its last `## ` heading is a `Report` / `回报` section,
- the target pane still exists (failing closed instead of pasting into an active pane),
- Homebrew/`~/.local/bin` are on the remote `PATH` (for macOS non-login SSH shells),
and it delivers via bracketed paste with Enter sent separately, then prints the last lines of the dispatcher's pane as a receipt.

## 5. Check the result and handle errors

Wait for `Replied to <dispatcher_host> <pane_id> ...` before considering the reply delivered:

- `last section ... is not a report section`: step 3 didn't land at the end or the heading doesn't start with `## Report`; append properly and re-run step 4.
- `pane '<id>' no longer exists`: the dispatcher closed its window. Your report is safely saved in `<dispatcher_host>:<doc_path>` — stop and tell your local user where it is.
- `ssh: connect ... refused / timed out`: transient network issue. Retry once; if it still fails, stop and tell your local user (with the status line and remote doc path if appended).

## One knock per task

Send once, then stop. Do not send polite acknowledgements, and do not continue into work that wasn't asked for in the document — wait for the next `## Follow-up`.
