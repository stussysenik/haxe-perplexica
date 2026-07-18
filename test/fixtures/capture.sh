#!/usr/bin/env bash
# Records real wire transcripts from a locally-running Perplexica backend.
#
# These fixtures are the contract: the shared core's decoders, patch applier and
# reducer are tested against what the backend actually emitted, never against
# what we assumed it emits. Re-run when the backend's event shape changes.
#
# Usage:
#   cd ~/Desktop/perplexica && set -a && source .env.local && set +a
#   AUTH_BYPASS=true mix phx.server          # in apps/phoenix
#   ./test/fixtures/capture.sh
#
# Writes <name>.request.json / <name>.response.json / <name>.sse per search.
set -euo pipefail

BACKEND="${BACKEND:-http://localhost:4000}"
OUT="$(cd "$(dirname "$0")" && pwd)"
MAX_TIME="${MAX_TIME:-180}"

capture() {
  local name="$1" query="$2" mode="$3"
  local chat_id message_id session_id
  chat_id=$(uuidgen | tr 'A-Z' 'a-z')
  message_id=$(uuidgen | tr 'A-Z' 'a-z')

  # The mutation starts the pipeline immediately; the SSE connect only
  # subscribes. Events published before we subscribe are lost (PubSub has no
  # replay), so connect with as little between the two calls as possible.
  jq -n --arg q "$query" --arg c "$chat_id" --arg m "$message_id" --arg o "$mode" '{
    query: "mutation Start($q:String!,$c:String!,$m:String!,$o:String){startSearch(query:$q,chatId:$c,messageId:$m,optimizationMode:$o){sessionId status}}",
    variables: {q:$q, c:$c, m:$m, o:$o}
  }' > "$OUT/$name.request.json"

  curl -sS -X POST "$BACKEND/api/graphql" \
    -H 'Content-Type: application/json' \
    --data @"$OUT/$name.request.json" > "$OUT/$name.response.json"

  session_id=$(jq -r '.data.startSearch.sessionId' < "$OUT/$name.response.json")
  if [ "$session_id" = "null" ] || [ -z "$session_id" ]; then
    echo "!! $name: startSearch failed:" >&2
    cat "$OUT/$name.response.json" >&2
    return 1
  fi

  # --no-buffer so chunks land as they arrive; the stream self-terminates on
  # message_end/error, --max-time is only a runaway guard.
  curl -sS -N --max-time "$MAX_TIME" \
    -H 'Accept: text/event-stream' \
    "$BACKEND/api/sse/search/$session_id" > "$OUT/$name.sse" || true

  echo "== $name ($mode): $(grep -c '^event:' "$OUT/$name.sse") events, $(wc -l < "$OUT/$name.sse") lines"
}

# Space the runs out: Cerebras enforces a requests-per-minute quota and Brave's
# free tier allows 1 req/s. Back-to-back captures exhaust both and the backend
# emits `error` instead of an answer.
SETTLE="${SETTLE:-75}"

# Optional first arg re-captures a single fixture (e.g. after a quota failure)
# without spending calls on the ones already recorded.
FILTER="${1:-}"
first=1
maybe() {
  [ -z "$FILTER" ] || [ "$FILTER" = "$1" ] || return 0
  [ "$first" = 1 ] || sleep "$SETTLE"
  first=0
  capture "$@"
}

maybe speed-basic    "What is the Haxe programming language?"                       speed
maybe quality-think  "Compare SSE and WebSockets for streaming LLM output, and explain the tradeoffs" quality
maybe balanced-cited "Who created Elixir and why?"                                  balanced
