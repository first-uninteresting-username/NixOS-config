# Claude Code status line: directory, git branch and status, as in the Starship prompt, then
# context window usage. Colors come from the base16 palette in ~/.config/starship.toml.
input=$(cat)
cwd=$(jq -r '.workspace.current_dir // .cwd' <<<"$input")

# Directory: relative to the repository root inside a repository, else the last 3 components.
root=$(git -C "$cwd" --no-optional-locks rev-parse --show-toplevel 2>/dev/null || true)
if [ -n "$root" ]; then
  dir="$(basename "$root")${cwd#"$root"}"
else
  dir="${cwd/#$HOME/\~}"
  dir=$(awk -F/ '{n=NF; if (n>3 && $1=="") {s="…"; for(i=n-2;i<=n;i++) s=s"/"$i; print s} else if (n>4) {s="…"; for(i=n-2;i<=n;i++) s=s"/"$i; print s} else print $0}' <<<"$dir")
fi
printf '\033[1;38;2;104;157;106m%s\033[0m' "$dir"

if [ -n "$root" ]; then
  branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null \
    || git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null || true)
  printf ' on \033[1;38;2;177;98;134m %s\033[0m' "$branch"
  st=$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null || true)
  flags=""
  grep -q '^??' <<<"$st" && flags="${flags}?"
  grep -q '^[MARCD]' <<<"$st" && flags="${flags}+"
  grep -q '^.[MD]' <<<"$st" && flags="${flags}!"
  [ -n "$flags" ] && printf ' \033[1;38;2;204;36;29m[%s]\033[0m' "$flags"
fi

# Context window: a 10-cell bar, the percentage used, and tokens used of the window size.
# Claude Code leaves used_percentage null until the session's first API response.
IFS=, read -r pct used size < <(jq -r '.context_window // {}
  | [((.used_percentage // "") | tostring | split(".")[0]), .total_input_tokens // 0,
     .context_window_size // 0] | join(",")' <<<"$input")
if [ -n "$pct" ]; then
  if [ "$pct" -ge 80 ]; then
    color='204;36;29'
  elif [ "$pct" -ge 50 ]; then
    color='215;153;33'
  else
    color='104;157;106'
  fi
  filled=$(((pct + 5) / 10))
  [ "$filled" -gt 10 ] && filled=10
  bar=""
  for ((i = 0; i < 10; i++)); do
    if [ "$i" -lt "$filled" ]; then bar="$bar█"; else bar="$bar░"; fi
  done
  human() {
    if [ "$1" -ge 1000000 ]; then
      awk -v n="$1" 'BEGIN { s = sprintf("%.1f", n / 1000000); sub(/\.0$/, "", s); print s "M" }'
    elif [ "$1" -ge 1000 ]; then
      echo "$(($1 / 1000))k"
    else
      echo "$1"
    fi
  }
  printf ' \033[38;2;%sm%s %s%%\033[0m \033[2m%s/%s\033[0m' \
    "$color" "$bar" "$pct" "$(human "$used")" "$(human "$size")"
fi
echo
