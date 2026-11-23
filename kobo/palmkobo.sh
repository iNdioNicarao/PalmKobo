#!/bin/sh
# palmkobo launcher - started from NickelMenu.
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Pauses Nickel (Kobo's reader UI) and its watchdog helpers while palmkobo owns the
# screen and touch panel, then resumes them. palmkobo puts Nickel's last screen
# back when it exits, so you land where you left off.

PK_DIR="$(dirname "$(readlink -f "$0")")"
cd "$PK_DIR" || exit 1

LOG="$PK_DIR/palmkobo.log"
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 262144 ]; then
    mv -f "$LOG" "$LOG.old"
fi
echo "=== palmkobo $(date) $* ===" >> "$LOG"

# Refuse to start twice (e.g. double-tapped menu entry).
if pidof palmkobo >/dev/null 2>&1; then
    echo "already running" >> "$LOG"
    exit 0
fi

# Save CPU power management state to restore on exit.
CPU_GOV_PATH="/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"
CPU_MAX_PATH="/sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq"
ORIG_GOV=""
ORIG_MAX=""

if [ -f "$CPU_GOV_PATH" ]; then
    ORIG_GOV="$(cat "$CPU_GOV_PATH" 2>/dev/null)"
fi
if [ -f "$CPU_MAX_PATH" ]; then
    ORIG_MAX="$(cat "$CPU_MAX_PATH" 2>/dev/null)"
fi

restore_state() {
    # Restore CPU governor and frequency limits
    if [ -n "$ORIG_MAX" ] && [ -f "$CPU_MAX_PATH" ]; then
        echo "$ORIG_MAX" > "$CPU_MAX_PATH" 2>/dev/null
    fi
    if [ -n "$ORIG_GOV" ] && [ -f "$CPU_GOV_PATH" ]; then
        echo "$ORIG_GOV" > "$CPU_GOV_PATH" 2>/dev/null
    fi

    # Reverse order: helpers first, Nickel last.
    for p in hindenburg sickel nickel; do
        killall -CONT "$p" 2>/dev/null
    done
}
trap restore_state EXIT INT TERM

# Cap CPU max frequency while palmkobo runs. Emulating a 33 MHz Palm m500
# uses only a fraction of a 1 GHz core; capping clock frequency to 504 MHz
# prevents frequency spikes and drastically reduces power draw (P ~ V^2 * f).
if [ -f "$CPU_MAX_PATH" ]; then
    echo 504000 > "$CPU_MAX_PATH" 2>/dev/null
fi

# sickel watches Nickel and would treat a paused Nickel as hung, so pause it too.
for p in nickel sickel hindenburg; do
    killall -STOP "$p" 2>/dev/null
done

./palmkobo -c "$PK_DIR/palmkobo.ini" "$@" >> "$LOG" 2>&1
echo "exit status $?" >> "$LOG"
