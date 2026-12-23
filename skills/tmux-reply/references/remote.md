# Replying to a dispatcher on another machine

The stamp gives you all three values; use them verbatim:

```
Task document: devbox:/home/me/proj/docs/tmux-channel/20261219-1930-ui-tests.md

[dispatched from devbox tmux pane %98. That document lives on devbox, not on this machine -- ...]
```

Never make a local copy of the document. What the report must contain is in `../SKILL.md` "Append".

1. **Read** with `ssh "<host>" 'cat <doc_path>'`. For a long document use `sed -n "<start>,<end>p"`: the standing rules at the top, then the latest `## Task` / `## Follow-up`.

2. **Append to the end** (the blank line before the heading matters):

   ```bash
   ssh "<host>" 'cat >> <doc_path>' <<'REPORT'

   ## Report — <this_host> <this_pane> → <host> <pane> — <YYYY-MM-DD HH:MM>

   DONE: <one-line conclusion>

   <evidence>
   REPORT
   ```

   Write the heredoc body and its end marker without indentation. Screenshots and logs stay on this machine; cite their absolute paths here and the dispatcher will fetch them.

3. **Knock**:

   ```bash
   bash "<skill dir>/scripts/remote-reply.sh" "<host>" "<pane_id>" "<doc_path>" "DONE: <one line>"
   ```

It counts as delivered only once you see `Replied to <host> <pane_id>`. Otherwise:

- `last section ... is not a report section`: step 2 didn't land at the end. Append properly and run step 3 again.
- `pane '<id>' no longer exists`: the report is safe in `<host>:<doc_path>`. Tell your own user where it is.
- SSH refused or timed out: retry once, then tell your own user, with the status line and the path.
