#!/usr/bin/env bash
# Claude Code status line, one line: model (effort), folder, git branch,
# then context %, 5-hour usage %, weekly usage % as progress bars.
# Reads session JSON on stdin (see https://code.claude.com/docs/en/statusline).

input=$(cat)

# One jq pass; missing fields come back as empty strings.
IFS='|' read -r MODEL EFFORT FAST DIR CTX FIVE_H FIVE_H_RESET WEEK WEEK_RESET < <(
  echo "$input" | jq -r 'def r: if type == "number" then round else . end; [
    (.model.display_name // ""),
    (.effort.level // ""),
    (.fast_mode // ""),
    (.workspace.current_dir // .cwd // ""),
    (.context_window.used_percentage // "" | r),
    (.rate_limits.five_hour.used_percentage // "" | r),
    (.rate_limits.five_hour.resets_at // ""),
    (.rate_limits.seven_day.used_percentage // "" | r),
    (.rate_limits.seven_day.resets_at // "")
  ] | map(tostring) | join("|")'
)

LOW=$'\033[32m'; MID=$'\033[33m'; HIGH=$'\033[1;31m'; DIM=$'\033[2m'; BOLD=$'\033[1m'; CYAN=$'\033[36m'; RESET=$'\033[0m'
BAR_WIDTH=10
CTX_BAR_WIDTH=5

# Print a progress bar (width $2, default BAR_WIDTH) plus percentage:
# <80 green, 80-90 yellow, >90 bold red.
fmt_pct() {
  local pct=${1%.*} width=${2:-$BAR_WIDTH}
  (( pct < 0 )) && pct=0
  (( pct > 100 )) && pct=100
  local color=$LOW
  (( pct >= 80 )) && color=$MID
  (( pct > 90 )) && color=$HIGH
  local filled=$(( (pct * width + 50) / 100 ))
  local empty=$(( width - filled ))
  local bar
  printf -v bar '%*s' "$filled" ''; bar=${bar// /█}
  local rest
  printf -v rest '%*s' "$empty" ''; rest=${rest// /░}
  printf '%s%s%s%s%s %s%d%%%s' "$color" "$bar" "$RESET" "$DIM" "$rest" "$color" "$pct" "$RESET"
}

# Join the remaining args with separator $1.
join_parts() {
  local sep=$1 out="" p
  shift
  for p in "$@"; do
    out+="${out:+$sep}$p"
  done
  printf '%s' "$out"
}

# --- Session info ---
info=()

if [[ -n $MODEL ]]; then
  seg="${BOLD}${MODEL}${RESET}"
  [[ -n $EFFORT ]] && seg+=" ($EFFORT)"
  [[ $FAST == true ]] && seg+=" ⚡"
  info+=("$seg")
fi

[[ -n $DIR ]] && info+=("${CYAN}${DIR##*/}${RESET}")

# Git branch with * when there are uncommitted changes; hidden outside repos.
if [[ -n $DIR ]] && branch=$(git -C "$DIR" --no-optional-locks branch --show-current 2>/dev/null); then
  [[ -z $branch ]] && branch=$(git -C "$DIR" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  if [[ -n $branch ]]; then
    [[ -n $(git -C "$DIR" --no-optional-locks status --porcelain 2>/dev/null | head -1) ]] && branch+="*"
    info+=("$branch")
  fi
fi

# --- Usage bars ---
usage=()

if [[ -n $CTX ]]; then
  usage+=("ctx $(fmt_pct "$CTX" "$CTX_BAR_WIDTH")")
else
  usage+=("ctx ${DIM}--${RESET}")
fi

# rate_limits only appears for Pro/Max after the first API response.
if [[ -n $FIVE_H ]]; then
  seg="5h $(fmt_pct "$FIVE_H")"
  [[ -n $FIVE_H_RESET ]] && seg+=" ${DIM}($(date -d "@$FIVE_H_RESET" '+%-I:%M%P'))${RESET}"
  usage+=("$seg")
fi

if [[ -n $WEEK ]]; then
  seg="wk $(fmt_pct "$WEEK")"
  [[ -n $WEEK_RESET ]] && seg+=" ${DIM}($(date -d "@$WEEK_RESET" '+%a %-I%P'))${RESET}"
  usage+=("$seg")
fi

printf '%s\n' "$(join_parts " ${DIM}│${RESET} " "${info[@]}" "${usage[@]}")"
