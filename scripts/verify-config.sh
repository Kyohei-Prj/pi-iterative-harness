#!/bin/sh
# Static checks on the mirrored Pi config in agent/, without a model or the network.
#
#   scripts/verify-config.sh
#
# Catches the ways this repo can drift: a missing mirror file, invalid JSON, a floating MCP
# version, a dangling skill or subagent reference, an agent whose `name:` disagrees with its
# filename, a read-only role that was handed a write tool, a tool grant that names an MCP server
# mcp.json does not declare, an MCP server no role can reach, a role whose documented MCP grant
# contradicts the mcp-tools role matrix, an agent that would run without the repo's AGENTS.md, a
# machine-specific file inside the sync whitelist, a skill whose directory and
# `name:` disagree, a bundled template that moved, or a secret file that slipped into the mirror.
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
agent_dir=$repo_dir/agent
fail=0

ok() { printf '  ok    %s\n' "$1"; }
bad() { printf '  FAIL  %s\n' "$1"; fail=1; }

frontmatter() {
	awk 'NR == 1 && $0 == "---" { inb = 1; next } inb && $0 == "---" { exit } inb { print }' "$1"
}

field() { frontmatter "$1" | sed -n "s/^$2:[[:space:]]*//p" | head -1; }

json_parses() {
	node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$1" 2>/dev/null
}

json_list() {
	node -e 'for (const v of JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))[process.argv[2]] ?? []) console.log(v)' "$1" "$2" 2>/dev/null
}

json_mcp_args() {
	node -e 'const m = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).mcpServers ?? {}; for (const s of Object.values(m)) for (const a of s.args ?? []) console.log(a)' "$1" 2>/dev/null
}

# A pin is an exact version or an immutable commit; a range or a tag name can still move.
pinned() { printf '%s' "$1" | grep -Eq '(@|\+)([0-9]+\.[0-9]+\.[0-9]+|[0-9a-f]{7,40})$'; }

# $1 = an http-shaped MCP arg; true when it points at a source archive rather than an endpoint.
http_source_archive() { printf '%s' "$1" | grep -Eq '\.tar\.gz|\.tgz|/archive/|refs/heads/'; }

has_schema_key() {
	node -e 'process.exit(typeof JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).$schema === "string" ? 0 : 1)' "$1" 2>/dev/null
}

writable_tools() { printf '%s' "$1" | tr ',' ' ' | grep -owE 'write|edit|bash' | sort -u | tr '\n' ' ' | sed 's/ $//'; }

json_mcp_servers() {
	node -e 'for (const k of Object.keys(JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).mcpServers ?? {})) console.log(k)' "$1" 2>/dev/null
}

# The MCP servers a `tools:` allowlist selects, whether by `mcp:server` or `mcp:server/tool`.
# Configuring a server in mcp.json grants it to no child: only an `mcp:` entry here does.
mcp_servers_granted() { printf '%s' "$1" | tr ',' '\n' | sed -n 's#^[[:space:]]*mcp:\([^/[:space:]]*\).*#\1#p' | sort -u; }

# Serena tools that change the repository or write its memories, which no read-only role may hold.
mutating_mcp_tools() { printf '%s' "$1" | tr ',' '\n' | grep -oE 'mcp:serena/(replace|insert|rename|delete|write|edit|create|onboarding)[a-z_]*' | tr '\n' ' ' | sed 's/ $//'; }

# A role that must not change anything: no builtin writer tool, and no mutating MCP tool.
check_read_only() {
	held=$(writable_tools "$(field "$1" tools)")
	mutating=$(mutating_mcp_tools "$(field "$1" tools)")
	test -n "$mutating" && held="$held $mutating"
	test -n "$held" && bad "$1: $2 must stay read-only but holds $held" || ok "$2 is read-only"
}

# The config files sync.sh would copy in either direction.
sync_managed_files() { sed -n 's/^config_files="\([^"]*\)".*/\1/p' "$repo_dir/scripts/sync.sh"; }

writer_tools='bash edit write'

# The documented grants. A table that contradicts the frontmatter tells a role it may call a tool it
# cannot reach, so the three binary MCP columns are checked against each agent's `tools:` allowlist.
role_matrix=$agent_dir/skills/mcp-tools/SKILL.md
matrix_servers='context7 deepwiki playwright'

# $1 = a tools allowlist; prints the writer tools the role is missing.
missing_writer_tools() {
	for w in $writer_tools; do printf '%s' "$1" | tr ',' ' ' | grep -qw -- "$w" || printf '%s ' "$w"; done
}

subagent_names() { for a in "$agent_dir"/agents/*.md; do field "$a" name; done; }

# $1 = a role name; prints its row from the role matrix, empty when it has none.
matrix_row() { awk -F'|' -v r="$1" '$2 == " "r" " { print }' "$role_matrix"; }

# $1 = a matrix row, $2 = the 1-based column; prints yes or no, ignoring the cell's qualifiers.
matrix_verdict() { printf '%s' "$1" | awk -F'|' -v c=$2 '{ gsub(/^[ \t]+|[ \t]+$/, "", $c); print ($c ~ /^yes/) ? "yes" : "no" }'; }

# $1 = a tools allowlist, $2 = a server; yes when the allowlist actually grants that server.
grants_server() { printf '%s' "$1" | grep -Eq "mcp:$2( |,|$)"; }

# One server's cell; the matrix columns are Role | Serena | Context7 | DeepWiki | Playwright.
check_matrix_cell() {
	want=$(grants_server "$2" "$3" && echo yes || echo no)
	got=$(matrix_verdict "$4" "$5")
	test "$want" = "$got" || bad "$1: tools grant mcp:$3 ($want) but the mcp-tools matrix says $got"
}

# $1 = a role name, $2 = its tools allowlist; every MCP cell of its matrix row must match reality.
check_role_matrix() {
	row=$(matrix_row "$1")
	test -n "$row" || { bad "$1: no row for it in the mcp-tools role matrix"; return 0; }
	i=4
	for s in $matrix_servers; do check_matrix_cell "$1" "$2" "$s" "$row" "$i"; i=$((i + 1)); done
}

# The procedure's own text — the workflow skill and the prompt templates that invoke it — held in the
# script's positional parameters, because POSIX sh has no arrays and this script takes no arguments.
set -- "$agent_dir/skills/aidd-workflow/SKILL.md" "$agent_dir"/prompts/*.md

referenced_roles() { grep -hoE 'aidd-[a-z-]+' "$@" 2>/dev/null | sort -u; }

printf 'mirror files\n'
for f in settings.json mcp.json; do
	[ -f "$agent_dir/$f" ] && ok "$f" || bad "$agent_dir/$f is required"
done
for f in auth.json mcp-auth.json; do
	[ -e "$agent_dir/$f" ] && bad "$agent_dir/$f must never be committed" || ok "no $f in the mirror"
done

printf 'json\n'
for f in "$agent_dir"/*.json; do
	[ -f "$f" ] || continue
	json_parses "$f" && ok "$(basename -- "$f") parses" || bad "$(basename -- "$f") is not valid JSON"
done

printf 'pins\n'
has_schema_key "$agent_dir/settings.json" && ok 'settings.json declares $schema' || bad 'settings.json: add "$schema": "https://pi.dev/schemas/settings.schema.json"'
json_list "$agent_dir/settings.json" packages | grep -q . || bad "settings.json declares no packages"
for a in $(json_mcp_args "$agent_dir/mcp.json"); do
	case "$a" in
		git+*) pinned "$a" && ok "$a" || bad "mcp.json: $a has no pinned commit hash" ;;
		http* | *//*) http_source_archive "$a" && bad "mcp.json: $a is a source archive, not an endpoint; a tarball from a branch moves, so point at an endpoint or a pinned commit" || : ;;
		*@*) pinned "$a" && ok "$a" || bad "mcp.json: $a floats; pin an exact version" ;;
	esac
done

printf 'skills\n'
skill_names=$(mktemp)
for s in "$agent_dir"/skills/*/SKILL.md; do
	[ -f "$s" ] || { bad "no skill found under $agent_dir/skills"; break; }
	dir=$(basename -- "$(dirname -- "$s")")
	name=$(field "$s" name)
	[ "$dir" = "$name" ] && ok "$dir" || bad "$s: name '$name' disagrees with directory '$dir'"
	printf '%s\n' "$name" >>"$skill_names"
done
[ -f "$agent_dir/skills/aidd-workflow/templates/WORK.template.md" ] && ok "bundled WORK template" || bad "agent/skills/aidd-workflow/templates/WORK.template.md missing"
[ -f "$agent_dir/skills/aidd-workflow/templates/ADR.template.md" ] && ok "bundled ADR template" || bad "agent/skills/aidd-workflow/templates/ADR.template.md missing"

printf 'agents\n'
mcp_server_names=$(mktemp)
json_mcp_servers "$agent_dir/mcp.json" >"$mcp_server_names"
for a in "$agent_dir"/agents/*.md; do
	[ -f "$a" ] || { bad "no agent definition under $agent_dir/agents"; break; }
	name=$(field "$a" name)
	[ -n "$name" ] || bad "$a: missing name"
	[ "$(basename -- "$a" .md)" = "$name" ] && ok "agent $name" || bad "$a: name '$name' disagrees with the filename"
	case $(field "$a" tools) in '' | inherit) bad "$a: tools must name an explicit allowlist" ;; *)
		ok "$name tools: $(field "$a" tools)"
		check_role_matrix "$name" "$(field "$a" tools)" ;;
	esac
	case "$name" in
		aidd-implementer) missing=$(missing_writer_tools "$(field "$a" tools)"); test -z "$missing" && ok "$name holds the writer tools" || bad "$a: only the implementer edits code, so its tools must include $writer_tools but it lacks $missing" ;;
		*) check_read_only "$a" "$name" ;;
	esac
	for s in $(field "$a" skills | tr ',' ' '); do
		grep -qx -- "$s" "$skill_names" && ok "$name -> skill $s" || bad "$name: skill '$s' is not in agent/skills/"
	done
	for s in $(mcp_servers_granted "$(field "$a" tools)"); do
		grep -qx -- "$s" "$mcp_server_names" && ok "$name -> mcp $s" || bad "$name: tools grant mcp:$s but agent/mcp.json declares no such server"
	done
	# A child starts with a clean system prompt: without this it never sees AGENTS.md.
	[ "$(field "$a" inheritProjectContext)" = true ] && ok "$name inherits project instructions" || bad "$a: add 'inheritProjectContext: true', or $name runs without this repo's code rules"
done

printf 'mcp grants\n'
for s in $(cat "$mcp_server_names"); do
	grep -qE "^tools:.*mcp:$s([,/[:space:]]|$)" "$agent_dir"/agents/*.md && ok "mcp $s is granted to a role" || bad "mcp.json declares $s but no agent grants it, so no subagent can reach it"
done

printf 'never synced\n'
for n in models-store.json auth.json mcp-auth.json; do
	sync_managed_files | grep -qw -- "$n" && bad "scripts/sync.sh lists $n: it is machine-specific or a secret, so neither direction may carry it" || ok "$n is outside the sync whitelist"
done

printf 'prompts\n'
for p in "$agent_dir"/prompts/*.md; do
	[ -f "$p" ] || { bad "no prompt template under $agent_dir/prompts"; break; }
	[ -n "$(field "$p" description)" ] && ok "/$(basename -- "$p" .md)" || bad "$p: missing description"
done

printf 'workflow safety contracts\n'
workflow=$agent_dir/skills/aidd-workflow/SKILL.md
work_template=$agent_dir/skills/aidd-workflow/templates/WORK.template.md
resume_prompt=$agent_dir/prompts/resume-workflow.md
for phrase in 'PRE-AUTONOMY APPROVAL GATE' 'Autonomy: APPROVED' 'strict policy' 'FAILED/BLOCKED' 'complete staged diff' 'without asking the user to re-approve' 'the working tree still matches what you staged' 'round 1 is the initial review'; do
	grep -Fq -- "$phrase" "$workflow" && ok "workflow contains: $phrase" || bad "workflow missing safety contract: $phrase"
done
grep -Fq -- 'Approval policy: `STRICT`' "$work_template" && ok 'WORK template records strict approval policy' || bad 'WORK template must record strict approval policy'
grep -Fq -- 'Autonomy: `NOT_APPROVED`' "$work_template" && ok 'WORK template defaults autonomy to not approved' || bad 'WORK template must default autonomy to NOT_APPROVED'
grep -Fq -- 'resume autonomously' "$resume_prompt" && ok 'resume prompt supports approved autonomous recovery' || bad 'resume prompt missing autonomous recovery rule'

printf 'delegations\n'
for ref in $(referenced_roles "$@"); do
	if [ -f "$agent_dir/agents/$ref.md" ] || grep -qx -- "$ref" "$skill_names"; then ok "$ref resolves"; else bad "$ref: named by the workflow but no such agent or skill"; fi
done
for n in $(subagent_names); do
	grep -qw -- "$n" "$@" 2>/dev/null && ok "$n is delegated to" || bad "$n is defined but neither the workflow skill nor a prompt template delegates to it"
done

rm -f -- "$skill_names" "$mcp_server_names"
[ "$fail" -eq 0 ] && echo "config ok: $agent_dir" || { echo "config check FAILED" >&2; exit 1; }
