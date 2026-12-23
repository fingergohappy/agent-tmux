# Dispatching to a pane on another machine

Everything in `../SKILL.md` holds. This is what changes.

**One document, on this machine.** Don't copy it to the other host. The pointer sent over SSH is `<reply_host>:<abs_path>`; the remote agent reads and appends over SSH.

## Three things to resolve first

1. **Remote host**: the SSH alias that reaches the worker's machine.
2. **Remote pane id**: look it up live, never from memory. If it's ambiguous, ask.
   ```bash
   ssh <remote_host> 'export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"; tmux list-panes -a -F "#{pane_id}  #{session_name}:#{window_name}  #{pane_current_command}  #{pane_current_path}"'
   ```
3. **Reply host**: the SSH alias the *remote* machine uses to get back to this one. It often differs from `hostname -s`. Pass it as `--reply-host`, or export `REMOTE_DISPATCH_REPLY_HOST`.

If you don't know what is on the remote screen, run `tmux capture-pane -p -t "<pane_id>" | tail -n 15` over SSH once. With a menu open ("Enter to select") don't dispatch: your Enter would pick an option. Tell the user.

## The brief

- In the `panes:` line and the headings, write the host with the pane: `devbox %5 → worker %213`.
- Say which machine every path is on: `<reply_host>:/abs/path` or `<remote_host>:/abs/path`.
- Screenshots, PDFs and logs made over there stay there. Ask for their absolute paths and `scp` what you need.

## Send

```bash
bash "<skill dir>/scripts/remote-dispatch.sh" --reply-host "<reply_host>" "<remote_host>" "<pane_id>" "docs/tmux-channel/<name>.md" "<one-line headline>"
```

Before pasting, the script checks the remote pane exists and that the remote host can SSH back; `--no-check-return` skips the second check. For a follow-up, append `## Follow-up` and run it again.

The reply lands in your pane as usual, with a path on this machine.
