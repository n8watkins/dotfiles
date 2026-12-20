---
name: reopen-chats
description: Use when the owner asks to bring back, reopen or restore his Claude chats, terminal tabs or tmux panes, for example after a restart of the PC or WSL, a closed terminal window, or a screenshot of the tabs he had. Covers the agent-tabs tool, the saved snapshots and the summary question.
---

# Reopen the owner's chats

Each terminal tab is one tmux session, and each pane in it runs one Claude chat.
`agent-tabs` (dotfiles `bin/agent-tabs`) saves that layout every five minutes through the `agent-tabs-save` timer, and rebuilds it on request.
Do not rebuild the list by hand from transcripts or a screenshot unless there is no snapshot.

## Steps

1. Run `agent-tabs list` and compare it with what the owner asked for (his screenshot, the names he gave).
   It shows each tab, its chats, and whether each chat is `running` or `to resume`.
2. If the list is right, run `agent-tabs open`.
   It builds the missing tmux sessions, types `cd <folder> && claude --resume <id>` into each pane, and opens one titled, colored Windows Terminal tab per session in the current window.
   It is safe to run twice: a running chat is never started again, and a session with a terminal attached gets no second tab.
3. Check the result with `tmux ls` and `agent-tabs list`, then tell the owner which tabs are back and which chats were resumed from a summary.

## Which snapshot

- Snapshots are in `~/.local/state/agent-tabs/`, one per tmux server, so the save after a restart (one or two chats) never replaces the full list from before it.
- `open` and `list` take the newest snapshot of an earlier tmux server; when the only snapshot is the current server's (tabs closed, chats still running), they take that one and only open tabs.
- If the list is too short (tmux restarted twice before anyone reopened), run `agent-tabs snapshots` and pass the right file: `agent-tabs open <file>`.
- No snapshot at all: find the chats in `~/.claude/projects/*/<id>.jsonl` by time and title, and start each from the folder it was first started in, because `claude --resume` only finds a chat from that folder.

## Rules

- A long chat asks "Resume from summary" or "Resume full session as-is".
  The owner's standing choice (2026-12-20) is the summary, and `open` picks it by itself; `--no-summary` leaves the question on screen.
  Never pick "Don't ask again".
- A chat still loading when `open` stops watching (240 seconds, `--wait`) is listed; look at that pane again and answer the question if it is there.
- Tab names and colors are the tmux session options `@tab_title` and `@tab_color`.
  When the owner renames a tab or you add one, set them so the next save keeps them: `tmux set-option -t '=<session>:' @tab_title "pulse / scribe"`.
- Stop nothing: never close a tab, kill a session or end a chat as part of reopening.
- The timer saves only while at least one chat runs in tmux, so an empty tmux never erases a snapshot; `agent-tabs save` runs it by hand before a planned restart.

Tests: `bash bin/agent-tabs.test.sh` (needs tmux; fake `claude` and `wt.exe`).
