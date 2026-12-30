set -euo pipefail
docker run -d --name wiki-smoke -e LLM_WIKI_API_TOKEN=isolated-smoke-token -p 127.0.0.1:19828:19828 "$1"
trap 'docker rm -f wiki-smoke >/dev/null' EXIT
base=http://127.0.0.1:19828/api/v1
for attempt in $(seq 1 60); do
  if curl -fsS "$base/health" >/dev/null 2>&1; then break; fi
  sleep 2
done
auth='Authorization: Bearer isolated-smoke-token'
json='Content-Type: application/json'
test "$(curl -s -o /dev/null -w '%{http_code}' -H "$json" -d '{"name":"Denied"}' "$base/projects")" = 401
project=$(curl -fsS -H "$auth" -H "$json" -d '{"name":"Smoke"}' "$base/projects" | jq -er .project.id)
curl -fsS -H "$auth" "$base/projects" | jq -e --arg id "$project" '.projects | any(.id == $id)'
route="$base/projects/$project/files/write"
payload='{"path":"wiki/sources/smoke.md","content":"# Smoke\n\nverify wiki smoke\n"}'
curl -fsS -H "$auth" -H "$json" -d "$payload" "$route" | jq -e '.result.bytesWritten == 27'
test "$(curl -sS -o /dev/null -w '%{http_code}' -H "$auth" -H "$json" -d "$payload" "$route")" = 409
test "$(curl -sS -o /dev/null -w '%{http_code}' -H "$auth" -H "$json" -d '{"path":"wiki/../schema.md","content":"denied"}' "$route")" = 400
curl -fsS -H "$auth" "$base/projects/$project/files/content?path=wiki%2Fsources%2Fsmoke.md" | jq -e '.content == "# Smoke\n\nverify wiki smoke\n"'
