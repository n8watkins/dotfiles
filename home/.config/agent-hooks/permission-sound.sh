#!/usr/bin/env bash
# Plays one short Windows sound when Claude Code is waiting for the owner's
# answer (a permission prompt or a question), so he hears it from a full-screen
# game without watching the terminal.
#
# It opens no window, takes no focus and never blocks the session: the sound
# plays in the background and this script always exits 0. Outside WSL (no
# powershell.exe) it does nothing. Set AGENT_PERMISSION_SOUND=off to silence it.
set -u

# The hook's JSON arrives on stdin; nothing in it is needed.
cat >/dev/null 2>&1 || true

[ "${AGENT_PERMISSION_SOUND:-on}" = "off" ] && exit 0
command -v powershell.exe >/dev/null 2>&1 || exit 0

(
  powershell.exe -NoProfile -NonInteractive -Command \
    '[System.Media.SystemSounds]::Asterisk.Play(); Start-Sleep -Milliseconds 900' \
    >/dev/null 2>&1 </dev/null &
) >/dev/null 2>&1

exit 0
