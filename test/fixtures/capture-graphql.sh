#!/usr/bin/env bash
# Records real GraphQL request/response pairs from a locally-running Perplexica
# backend, covering every operation family task 2.4 builds decoders for.
#
# Companion to capture.sh, which records the search pipeline (mutation + SSE).
# None of the operations here touch an LLM -- they are pure Postgres and model
# registry reads -- so this script needs no provider keys and no quota spacing.
#
# Usage:
#   cd ~/Desktop/perplexica && set -a && source .env.local && set +a
#   AUTH_BYPASS=true mix phx.server          # in apps/phoenix
#   ./test/fixtures/capture-graphql.sh
#
# Writes graphql/<name>.request.json / graphql/<name>.response.json per call.
#
# ── On mutating the developer's database ──────────────────────────────────
# The chat lifecycle family ends in purge_chat / delete_chat, which are
# irreversible hard deletes. Those are NEVER pointed at a real chat. This
# script seeds one synthetic chat (fixed id, so fixtures stay byte-stable
# across re-runs), walks the whole lifecycle on it, and purges it at the end.
# Real chat rows are only ever read.
#
# The mode-config family has no synthetic equivalent -- there are exactly three
# rows and they are global. The script records the live values first, exercises
# update + reset, then restores whatever it found. Re-running is a no-op.
set -euo pipefail

BACKEND="${BACKEND:-http://localhost:4000}"
OUT="$(cd "$(dirname "$0")" && pwd)/graphql"
PSQL="${PSQL:-/opt/homebrew/opt/libpq/bin/psql}"
PGDB="${PGDB:-perplexica_dev}"
PGUSER_="${PGUSER_:-s3nik}"

# Fixed so re-running overwrites fixtures byte-for-byte instead of churning ids.
SEED_CHAT="0fffffff-0000-4000-8000-00000000c0de"

mkdir -p "$OUT"

db() { "$PSQL" -U "$PGUSER_" -h localhost -d "$PGDB" -qAt -c "$1"; }

# Records one operation. Writes the exact bytes sent and the exact bytes
# returned -- no jq reformatting on the response side, since the fixture is the
# wire, not our idea of it.
capture() {
  local name="$1" query="$2" vars="${3:-}"
  [ -n "$vars" ] || vars='{}'
  jq -n --arg q "$query" --argjson v "$vars" '{query:$q, variables:$v}' \
    > "$OUT/$name.request.json"
  curl -sS -m 20 -X POST "$BACKEND/api/graphql" \
    -H 'Content-Type: application/json' \
    --data @"$OUT/$name.request.json" > "$OUT/$name.response.json"
  echo "== $name: $(wc -c < "$OUT/$name.response.json" | tr -d ' ') bytes"
}

CHAT_FIELDS='id title createdAt bookmarkedAt archivedAt trashedAt purgesAt'

# ── Seed ────────────────────────────────────────────────────────────────────
# ON CONFLICT so a re-run after a failed pass mid-lifecycle still starts clean.
db "INSERT INTO chats (id, title, sources, files, inserted_at, updated_at)
    VALUES ('$SEED_CHAT', 'Fixture chat — safe to delete', '[]', '[]',
            '2026-01-01 00:00:00', '2026-01-01 00:00:00')
    ON CONFLICT (id) DO UPDATE
      SET bookmarked_at = NULL, archived_at = NULL, trashed_at = NULL;" > /dev/null

# ── Read-only queries ───────────────────────────────────────────────────────
capture providers \
  '{providers{key health chatModels{key name} embeddingModels{key name}}}'

capture mode-configs \
  '{modeConfigs{mode maxIterations budgetMs measuredEtaMs}}'

capture health '{health{status version}}'

capture chat-single \
  "query Chat(\$id:ID!){chat(id:\$id){$CHAT_FIELDS}}" \
  "{\"id\":\"$SEED_CHAT\"}"

# A chat that actually holds recorded messages, so the responseBlocks JSON
# scalar is exercised against real stored blocks rather than an empty list.
POPULATED=$(db "SELECT chat_id FROM messages
                WHERE response_blocks IS NOT NULL
                ORDER BY inserted_at DESC LIMIT 1;")
if [ -n "$POPULATED" ]; then
  capture messages \
    'query Messages($c:ID!){messages(chatId:$c){id messageId chatId query status createdAt responseBlocks}}' \
    "{\"c\":\"$POPULATED\"}"
else
  echo "!! no populated chat found -- skipping messages fixture" >&2
fi

# ── Chat lifecycle, walked in order on the synthetic row ─────────────────────
# Each step records the mutation result AND the list query it should have moved
# the chat into, so the decoder tests can assert the pair agrees.
lifecycle() { capture "lifecycle-$1" "mutation M(\$id:ID!){$2(id:\$id){$CHAT_FIELDS}}" "{\"id\":\"$SEED_CHAT\"}"; }

lifecycle bookmark-on   toggleChatBookmark
capture bookmarked-chats "{bookmarkedChats{$CHAT_FIELDS}}"
lifecycle bookmark-off  toggleChatBookmark

lifecycle archive       archiveChat
capture archived-chats   "{archivedChats{$CHAT_FIELDS}}"
lifecycle restore-archive restoreChat

# trashedChats is the only list carrying a non-null purgesAt -- the 30-day
# countdown is derived at read time, so it only appears here.
lifecycle trash         trashChat
capture trashed-chats    "{trashedChats{$CHAT_FIELDS}}"
lifecycle restore-trash restoreChat

# The default list must exclude archived and trashed rows; recorded last so the
# seed chat is back in the plain state and shows up in it.
capture chats "{chats{$CHAT_FIELDS}}"

# ── Mode config: record live values, exercise, restore ──────────────────────
ORIG=$(curl -sS -m 10 -X POST "$BACKEND/api/graphql" -H 'Content-Type: application/json' \
  -d '{"query":"{modeConfigs{mode maxIterations budgetMs}}"}' \
  | jq -c '.data.modeConfigs[] | select(.mode=="speed")')
ORIG_ITER=$(echo "$ORIG" | jq -r .maxIterations)
ORIG_BUDGET=$(echo "$ORIG" | jq -r .budgetMs)

capture mode-config-update \
  'mutation U($m:String!,$i:Int!,$b:Int!){updateModeConfig(mode:$m,maxIterations:$i,budgetMs:$b){mode maxIterations budgetMs measuredEtaMs}}' \
  '{"m":"speed","i":3,"b":9000}'

capture mode-config-reset \
  'mutation R($m:String!){resetModeConfig(mode:$m){mode maxIterations budgetMs measuredEtaMs}}' \
  '{"m":"speed"}'

# reset restores *seed* defaults, which need not equal what was live on entry.
curl -sS -m 10 -X POST "$BACKEND/api/graphql" -H 'Content-Type: application/json' \
  -d "{\"query\":\"mutation U(\$m:String!,\$i:Int!,\$b:Int!){updateModeConfig(mode:\$m,maxIterations:\$i,budgetMs:\$b){mode}}\",\"variables\":{\"m\":\"speed\",\"i\":$ORIG_ITER,\"b\":$ORIG_BUDGET}}" \
  > /dev/null
echo "== mode-config: restored speed to $ORIG_ITER iterations / ${ORIG_BUDGET}ms"

# ── Error shapes ────────────────────────────────────────────────────────────
# The decoder has to tell three failures apart, and they look nothing alike:
# a validation error never reaches a resolver, a resolver error rides alongside
# a null data field, and a transport error is not GraphQL at all.
capture error-unknown-field \
  '{chats{id thisFieldDoesNotExist}}'

capture error-bad-variable-type \
  'query Chat($id:ID!){chat(id:$id){id}}' \
  '{"id":null}'

capture error-missing-chat \
  'query Chat($id:ID!){chat(id:$id){id title}}' \
  '{"id":"00000000-0000-4000-8000-000000000000"}'

capture error-bad-mode \
  'mutation R($m:String!){resetModeConfig(mode:$m){mode}}' \
  '{"m":"not-a-real-mode"}'

# Not a GraphQL error: no errors array, not even JSON. This is the shape the
# client must NOT try to parse as a GraphQL envelope.
curl -sS -m 10 -o "$OUT/error-transport-404.response.txt" \
  -w '%{http_code}' "$BACKEND/api/does-not-exist" \
  > "$OUT/error-transport-404.status" || true
echo "== error-transport-404: HTTP $(cat "$OUT/error-transport-404.status")"

# ── Teardown ────────────────────────────────────────────────────────────────
# purgeChat is the hard delete. Recording it against the synthetic chat is the
# only safe way to capture its shape -- and it doubles as teardown.
capture lifecycle-purge \
  'mutation P($id:ID!){purgeChat(id:$id){success}}' \
  "{\"id\":\"$SEED_CHAT\"}"

REMAINING=$(db "SELECT count(*) FROM chats WHERE id = '$SEED_CHAT';")
[ "$REMAINING" = "0" ] || { echo "!! seed chat survived purge -- cleaning up" >&2; db "DELETE FROM chats WHERE id = '$SEED_CHAT';" > /dev/null; }
echo "== teardown: seed chat removed"
