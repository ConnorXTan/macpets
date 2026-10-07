#!/bin/zsh
# Reviewing usernames: what's been reported, and removing or keeping a name.
#
#   scripts/usernames.sh reports              names waiting for review, most reported first
#   scripts/usernames.sh remove <username>    clear it (they pick a new one); nobody can take it again
#   scripts/usernames.sh keep <username>      it's fine: back on the boards, reports closed
#   scripts/usernames.sh block <word> [exact] add a word to the list (anywhere in a name, or the whole name)
#   scripts/usernames.sh allow <word>         an innocent word a blocked one hides in (like grape)
#   scripts/usernames.sh check                every current username the list now catches
#
# Talks to the cloud project through the Supabase CLI's login (`supabase
# login`); add --local to use the local stack instead.
set -euo pipefail

PROJECT=qcbjqsiiyuqjceswbbhw
LOCAL_DB=postgresql://postgres:postgres@127.0.0.1:54322/postgres
local_db=false
args=()
for a in "$@"; do
  if [[ $a == --local ]]; then local_db=true; else args+=("$a"); fi
done
set -- "${args[@]:-}"

sql() {
  if $local_db; then
    /opt/homebrew/opt/postgresql@16/bin/psql "$LOCAL_DB" -X -q -P pager=off -c "$1"
    return
  fi
  local raw token
  raw=$(security find-generic-password -s "Supabase CLI" -w 2>/dev/null) || {
    echo "Not logged in to the Supabase CLI. Run: supabase login" >&2; exit 1; }
  case $raw in
    go-keyring-base64:*) token=$(printf %s "${raw#go-keyring-base64:}" | base64 -d) ;;
    *) token=$raw ;;
  esac
  /usr/bin/python3 -I - "$1" "$token" "$PROJECT" <<'PY'
import json, sys, urllib.request
query, token, project = sys.argv[1:4]
req = urllib.request.Request(
    f"https://api.supabase.com/v1/projects/{project}/database/query",
    data=json.dumps({"query": query}).encode(),
    headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"},
)
try:
    rows = json.load(urllib.request.urlopen(req))
except urllib.error.HTTPError as e:
    sys.exit(e.read().decode())
if not rows:
    print("(nothing)")
for row in rows:
    print("  ".join(f"{k}: {v}" for k, v in row.items()))
PY
}

# Names and words are only ever letters, digits and one underscore, so they
# go into the SQL as they are.
word() {
  [[ ${1:-} =~ '^[A-Za-z0-9_]{2,30}$' ]] || { echo "Not a username or word: ${1:-}" >&2; exit 1; }
  print -r -- "${1:l}"
}

case ${1:-} in
  reports)
    sql "select reported_name, current_name, held, reports, last_report from private.username_review" ;;
  remove)
    sql "select private.moderate_username('$(word "${2:-}")', 'remove'); select 'removed' as done" ;;
  keep)
    sql "select private.moderate_username('$(word "${2:-}")', 'keep'); select 'kept' as done" ;;
  block)
    kind=contains; [[ ${3:-} == exact ]] && kind=exact
    sql "insert into private.username_terms (term, kind, category) values ('$(word "${2:-}" | tr -d _)', '$kind', 'profanity') on conflict (term) do nothing returning term, kind" ;;
  allow)
    sql "insert into private.username_allowed (word) values ('$(word "${2:-}" | tr -d _)') on conflict do nothing returning word" ;;
  check)
    sql "select username::text, private.username_problem(username::text) as problem from public.profiles where username is not null and private.username_problem(username::text) is not null" ;;
  *)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
