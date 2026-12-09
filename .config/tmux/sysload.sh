#!/bin/sh
# Right side of the tmux status bar: "mem 35% cpu 24%", both "how much is in
# use", measured once a minute. Native probes, ~1.3 s, nothing resident.
#
# tmux does not run this every status-interval: it runs it again whenever a
# status line is redrawn, up to once a second, and once for every attached
# client (measured 2026-12-02: 14 runs in 20 s with two clients, each a `top`
# and a `ps`). So the script paces itself: a run that finds a reading under
# INTERVAL seconds old prints that and exits (one `date`, a few ms), and a
# lock (a directory: mkdir is atomic) lets one run measure at a time.
#
# mem is 100 minus Apple's "System-wide memory free percentage" (free +
# reclaimable cache), so above ~80% is when to quit something. Its colour is
# Activity Monitor's Memory Pressure light, straight from the kernel: 1 normal,
# 2 warning (yellow), 4 critical (red). cpu is 100 minus top's idle figure,
# over all cores: one process pegging one core shows as ~8% on 12 cores.
#
# Runaway check, one rule: name the process that used the most CPU over the
# last hour, if that was more than 15 minutes' worth. "Python 58m" means
# 58 CPU-minutes in the last hour. Each run appends one line per process
# (run number, pid, CPU seconds, name) to a cache file and keeps the last 60
# runs; the hour is 60 samples, not 60 wall-clock minutes, so sleep doesn't
# count. A fresh process is measured from its first sample, so a hot one
# shows up as soon as it has burned 15 minutes, not after an hour. Only a
# process still at it is named: one that used under a CPU-minute over the
# last 5 samples is passed over, so a burst that has ended drops off within
# five minutes instead of counting down for the rest of the hour.
INTERVAL=55
cache=${XDG_CACHE_HOME:-$HOME/.cache}
out=$cache/tmux-sysload-out      # line 1: when it was measured (epoch); line 2: the text
lock=$cache/tmux-sysload-lock
hist=$cache/tmux-sysload-hist
new=$hist.$$
mkdir -p "$cache"
now=$(date +%s)
stamp=0 text=
[ -r "$out" ] && { read -r stamp; read -r text; } < "$out"
case $stamp in '' | *[!0-9]*) stamp=0 ;; esac
if [ $((now - stamp)) -lt $INTERVAL ]; then
  printf '%s' "$text"
  exit
fi
if ! mkdir "$lock" 2>/dev/null; then
  # Another run is measuring: show the last reading. A lock over five minutes
  # old was left by a run that was killed; clear it for the next one.
  [ -n "$(find "$lock" -maxdepth 0 -mmin +5 2>/dev/null)" ] && rmdir "$lock" 2>/dev/null
  printf '%s' "$text"
  exit
fi
trap 'rm -f "$new" "$out.$$"; rmdir "$lock" 2>/dev/null' EXIT
trap 'exit 1' HUP INT TERM

mem=$(memory_pressure | awk '/free percentage/ {printf "%d%%", 100 - $NF}')
case $(sysctl -n kern.memorystatus_vm_pressure_level) in
  1) memcol=colour8 ;;   # normal: dim like the window list
  2) memcol=colour3 ;;   # warning: yellow
  *) memcol=colour1 ;;   # critical: red
esac
# Two samples a second apart: top's first sample is an average since its
# counters were last read, not a current reading (it showed 33% vs a real 17%).
cpu=$(top -l 2 -n 0 -s 1 | awk '/CPU usage/ {v = 100 - $7} END {printf "%d%%", v}')
# Each run writes its own temporary file ($$) and moves it into place: before
# the lock, two runs writing one file at once left megabytes of blanks in it
# that were then kept for good (140 MB by 2026-12-02, two awks at 100% CPU all
# day). Only well-formed lines are read back, and they are written again field
# by field, so junk cannot survive a run.
# cputime on macOS is MM:SS.ss (minutes keep counting past 60); keyed on
# pid+name so a reused pid doesn't inherit the old process's total.
hot=$(ps -U "$USER" -o pid=,cputime=,comm= | awk -v hist="$hist" -v new="$new" -v limit=15 -v busy=60 '
  BEGIN {
    while ((getline line < hist) > 0) {
      if (length(line) > 200 || split(line, f, " ") != 4 || f[1] !~ /^[0-9]+$/) continue
      old[++n] = f[1] " " f[2] " " f[3] " " f[4]; if (f[1] + 0 > run) run = f[1] + 0
    }
    close(hist); run++
    for (i = 1; i <= n; i++) {                       # oldest reading per pid+name inside the window
      split(old[i], f, " "); k = f[2] SUBSEP f[4]
      if (f[1] > run - 60 && (!(k in first) || f[1] < firstrun[k])) { first[k] = f[3]; firstrun[k] = f[1] }
      if (f[1] >= run - 5 && (!(k in recent) || f[1] < recentrun[k])) { recent[k] = f[3]; recentrun[k] = f[1] }
    }
  }
  {
    sub(/.*\//, "", $3); split($2, t, ":"); now = t[1]*60 + t[2]
    print run, $1, now, $3 > new
    if ((($1, $3) in first) && (($1, $3) in recent) && now - recent[$1, $3] > busy) {
      d = now - first[$1, $3]; if (d > best) { best = d; who = $3 }
    }
  }
  END {
    for (i = 1; i <= n; i++) { split(old[i], f, " "); if (f[1] > run - 60) print old[i] > new }
    if (best > limit * 60) printf " %s %dm", who, best / 60
  }')
[ -s "$new" ] && mv -f "$new" "$hist"
text=$(printf '#[fg=%s]mem %s #[fg=colour8]cpu %s%s' "$memcol" "$mem" "$cpu" "$hot")
printf '%s\n%s\n' "$now" "$text" > "$out.$$" && mv -f "$out.$$" "$out"
printf '%s' "$text"
