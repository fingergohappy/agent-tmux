---
name: tmux-dispatch
description: |
  Hand a task to an agent in another tmux pane, on this machine or another one over SSH: write the brief to docs/tmux-channel/ and send its path. Use for "让 7 去做", "发给 %3", "这块你派出去", "叫 codex 那边处理", "派给远端主机上的 %213", "跨机派单".
argument-hint: "[<host>] [<pane_id>] [<task>]"
---

# tmux-dispatch

Leave the other agent a document, tell its pane where it is, then get on with something else.

- **The document is the message.** Only its path travels through tmux. Pasted task text can't be re-read after that agent compacts, and can't be checked against the result.
- **Deliver, then stop.** Never poll the pane. Each dispatch carries your pane id; the agent appends its report to the same document and knocks back with one line starting `DONE:`, `BLOCKED:` or `QUESTION:`.
- **The pane isn't yours.** Don't close it afterwards. Only windows you launched yourself (`agent-crew`, `lane-lead`) are yours to close.

**Target pane on another machine?** Read `references/remote.md` first: the script, the pane lookup and the paths differ.

## Pane id

Take it from the arguments or from what the user said; a bare `7` means `%7`. If there is none, ask in plain prose. Don't list panes and don't guess: a wrong guess drops the task into someone else's session.

## The document

`docs/tmux-channel/<YYYYMMDD-HHMM>-<slug>.md` at the root of the project the work belongs to (`git rev-parse --show-toplevel`, else the cwd). One document per exchange, append-only: follow-ups and later reports go into the same file.

```markdown
# 修复 verifyToken 的过期判断

- panes: %5 → %7
- repo: /Users/me/proj

## Task — %5 → %7 — 2026-04-26 19:30

修复 /Users/me/proj/src/auth.ts 中 verifyToken 的过期判断。
当前写的是 `if (payload.exp < Date.now() / 1000)`，但本服务签发的 exp 是毫秒时间戳，
结果所有 token 一律被判为已过期。改成毫秒比较，并补一个单测覆盖「刚签发的 token 仍有效」。
验收：cd /Users/me/proj && npm test -- auth 全绿。
不要改动 refreshToken 的逻辑，那部分另有 issue 在跟。
```

`## Task`, `## Report` and `## Follow-up` stay in English at the start of the heading: the reply script refuses to knock unless the last section is a report. The body can be any language.

If the task already lives in a document (a spec, a review report), don't dispatch that file. Write a channel document that links to it, so the report doesn't end up in it.

## The brief

The other agent starts from nothing: not this conversation, not your cwd, not the conclusion you just reached. A confused agent doesn't stop, it guesses. So:

- **Absolute paths only.** It may sit in another checkout, where the same relative path is another file.
- **Expand every pointer.** "刚才那个函数", "上面那个报错" become the real path, the real symbol, the actual error text.
- **Say what done looks like**: the command that must pass, the behaviour that must change.
- **Fence off** what it must not touch.
- **Keep your uncertainty visible.** If you don't know whether the fix belongs in A or B, say so.

## Send

```bash
bash "<directory of this SKILL.md>/scripts/dispatch.sh" "<pane_id>" "docs/tmux-channel/<name>.md" "<one-line headline>"
```

The headline is optional and only helps the other agent recognise the task. Always send through the script, never `tmux send-keys` with task text: it validates the pane, pastes in one piece, submits separately and stamps your pane id for the reply.

Then tell the user the pane, the document path and one line on what you handed off, and stop. Read the receipt first: if the pane is mid-task, your dispatch is queued, not started; if it shows a shell prompt, a menu or another program, it probably landed in the wrong place, so say that instead of reporting success.

## When the reply arrives

It is a status line plus the document path.

- `DONE:` closes the exchange. Send nothing back: an acknowledgement only starts another turn over there.
- `BLOCKED:` / `QUESTION:` means it is waiting for you. Append a `## Follow-up` to the same document and send the path again.

Read the `## Report` section before you relay anything: the status is a claim, and the commands, the output and what was skipped are in the file.
