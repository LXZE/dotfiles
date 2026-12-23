#!/bin/bash
# Claude Code statusLine script
# Shows: model name | dir basename | git branch | context usage bar | session cost | caveman mode

CAVEMAN_FILE="/home/lxze/.claude/.caveman-active"

input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
model=$(echo "$input" | jq -r '.model.display_name // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
quota_5h=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
quota_7d=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# Colors (bright/bold variants for better visibility)
RESET="\033[0m"
DIM="\033[1m"
CYAN="\033[1;96m"
BLUE="\033[1;94m"
MAGENTA="\033[1;95m"
GREEN="\033[1;92m"
YELLOW="\033[1;93m"

segments=()

# --- Model name ---
if [ -n "$model" ]; then
  segments+=("$(printf "${MAGENTA}%s${RESET}" "$model")")
fi

# --- Current dir basename ---
if [ -n "$cwd" ]; then
  dir_name=$(basename "$cwd")
  segments+=("$(printf "${BLUE}%s${RESET}" "$dir_name")")
fi

# --- Git branch ---
if [ -n "$cwd" ] && command -v git >/dev/null 2>&1; then
  branch=$(git --no-optional-locks -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ -n "$branch" ] && [ "$branch" != "HEAD" ]; then
    segments+=("$(printf "${CYAN} %s${RESET}" "$branch")")
  fi
fi

# --- Context usage bar ---
if [ -n "$used_pct" ] && [ "$used_pct" != "null" ]; then
  bar_width=10
  filled=$(awk -v p="$used_pct" -v w="$bar_width" 'BEGIN{f=int((p*w/100)+0.5); if(f>w) f=w; if(f<0) f=0; print f}')
  empty=$((bar_width - filled))
  bar=""
  if [ "$filled" -gt 0 ]; then
    bar="$(printf '%0.s#' $(seq 1 "$filled"))"
  fi
  if [ "$empty" -gt 0 ]; then
    bar="${bar}$(printf '%0.s-' $(seq 1 "$empty"))"
  fi
  pct_rounded=$(awk -v p="$used_pct" 'BEGIN{printf "%.0f", p}')
  segments+=("$(printf "${BLUE}[%s] %s%%${RESET}" "$bar" "$pct_rounded")")
fi

# --- Session cost ---
if [ -n "$cost" ] && [ "$cost" != "null" ]; then
  cost_fmt=$(awk -v c="$cost" 'BEGIN{printf "$%.2f", c}')
  segments+=("$(printf "${GREEN}%s${RESET}" "$cost_fmt")")
fi

# --- Remaining quota (rate limits: 5h + 7d windows) ---
quota_seg=""
if [ -n "$quota_5h" ] && [ "$quota_5h" != "null" ]; then
  rem_5h=$(awk -v p="$quota_5h" 'BEGIN{r=100-p; if(r<0)r=0; printf "%.0f", r}')
  quota_seg="5h:${rem_5h}%"
fi
if [ -n "$quota_7d" ] && [ "$quota_7d" != "null" ]; then
  rem_7d=$(awk -v p="$quota_7d" 'BEGIN{r=100-p; if(r<0)r=0; printf "%.0f", r}')
  if [ -n "$quota_seg" ]; then
    quota_seg="${quota_seg} 7d:${rem_7d}%"
  else
    quota_seg="7d:${rem_7d}%"
  fi
fi
if [ -n "$quota_seg" ]; then
  segments+=("$(printf "${YELLOW}%s${RESET}" "$quota_seg")")
fi

# --- Caveman mode (appended, shown only when active) ---
if [ -f "$CAVEMAN_FILE" ]; then
  caveman_level=$(cat "$CAVEMAN_FILE" 2>/dev/null | tr -d '[:space:]')
  if [ -n "$caveman_level" ]; then
    segments+=("$(printf "${YELLOW}🪨 %s${RESET}" "$caveman_level")")
  fi
fi

# Join segments with a dim separator
sep=" $(printf "${DIM}|${RESET}") "
out=""
for seg in "${segments[@]}"; do
  if [ -z "$out" ]; then
    out="$seg"
  else
    out="${out}${sep}${seg}"
  fi
done

printf '%b\n' "$out"
