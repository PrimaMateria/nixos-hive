# Claude Code status line: caches plan rate limits for the desktop bar
# (~/.claude/rate-limits.json) and prints a short usage summary, prefixed
# with the badge of this session's game sound pack when chimes are on.
# Run by the wrapper in default.nix, which sets PATH and CHIME_BADGE.

input=$(cat)
limits=$(jq -c '.rate_limits // empty' <<<"$input")

if [ -n "$limits" ]; then
  cache="$HOME/.claude/rate-limits.json"
  jq -c --argjson now "$(date +%s)" '. + {updatedAt: $now}' <<<"$limits" > "$cache.tmp" \
    && mv "$cache.tmp" "$cache"
fi

if [ -n "$CHIME_BADGE" ]; then
  sid=$(jq -r '.session_id // empty' <<<"$input")
  "$CHIME_BADGE" "${sid:-default}" 2>/dev/null
fi

jq -r '[
  (.model.display_name // empty),
  (.rate_limits.five_hour.used_percentage // empty | "session \(round)%"),
  (.rate_limits.seven_day.used_percentage // empty | "week \(round)%")
] | join(" · ")' <<<"$input"
