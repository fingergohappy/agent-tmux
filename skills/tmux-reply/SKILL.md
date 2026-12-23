---
name: tmux-reply
description: |
  Report back to the pane that dispatched your task. Use unasked when a task stamped "[dispatched from ... tmux pane %5 ...]" (here, or "Task document: <host>:<path>" over SSH) is done, blocked or needs a decision; also for "通知 5", "回报进展", "回报给远端主机".
argument-hint: "[<host>] [<pane_id>] [<doc_path>] [DONE:|BLOCKED:|QUESTION: <one line>]"
---

# tmux-reply

Write the report into the channel document the task came in, then knock on the dispatcher's pane with a one-line status. The dispatcher isn't watching you: finishing quietly looks the same as never having started.

Two things go through tmux, the status line and the document path. The evidence goes in the document. Never paste the report into the pane, and never let the document hold only the status line.

**Stamp names a host, or the path is `<host>:<path>`?** The document is on another machine: follow `references/remote.md` instead of the "Append" and "Send" sections below. This also covers stamps that tell you to use the `remote-reply` skill, which is now part of this one.

## Where to write and where to knock

Both are in the message that started the work:

```
Task document: /Users/me/proj/docs/tmux-channel/20260426-1930-fix-verify-token.md

[dispatched from tmux pane %5. That document is the task -- read it; ...]
```

Use that absolute path verbatim, not the same relative path in your own checkout.

No stamp means nobody is waiting for a report: answer your user normally. If a report is clearly wanted but the pane id is missing, ask in plain prose; don't send to a pane you inferred.

## Append

Add a section at the **end**, and leave everything above it untouched:

```markdown
## Report — %7 → %5 — 2026-04-26 20:05

DONE: 修好了 verifyToken 的毫秒/秒比较问题。
改动：/Users/me/proj/src/auth.ts:42 改为 `payload.exp < Date.now()`；
新增 /Users/me/proj/test/auth.test.ts 里的 "freshly signed token is valid" 用例。
验证：cd /Users/me/proj && npm test -- auth → 14 passed, 0 failed。
未处理：refreshToken 里有同样的秒/毫秒混用（auth.ts:71），按你的要求没动。
```

The heading starts with `Report`, in English; the script refuses to knock otherwise. In the body:

- **First line is the status**, the same one you pass to the script.
- **Absolute paths** for every file you touched.
- **Evidence**: the command you ran and what it actually printed, not "tests pass".
- **What you did not do and why**: skipped scope, guesses you had to make, workarounds. Anything you leave out becomes the dispatcher's bug.
- **For `BLOCKED` / `QUESTION`**: the specific decision you need and what you already tried.
- Never passwords, login codes or 2FA codes.

## Send

```bash
bash "<directory of this SKILL.md>/scripts/reply.sh" "<pane_id>" "<doc_path>" "DONE: <one line>"
```

The status must open with `DONE:`, `BLOCKED:` or `QUESTION:` and is cut at 160 characters. Always send through the script, never `tmux send-keys`.

If it says the dispatcher's pane is gone, the report is safe on disk but nobody has been told: tell your own user, with the document path.

## One knock per task

Send once, then stop. No acknowledgements, and treat an answer to your `QUESTION` as instructions, not as something to confirm: every message into a pane starts a new turn there. Knock again only with new substance, under a new `## Report` section.
