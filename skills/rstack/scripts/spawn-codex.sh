#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: spawn-codex.sh --worktree <path> --prompt <file> --log <file> --out <file> [options]
       spawn-codex.sh --status

Mechanically enforces rstack's two-wing org chart roles, worktree isolation,
pre-flight overlap and PR-slot gates, serialized Lander writes, FIFO slot
scheduling, bounded worker RAM, and the Shift-Left Pre-Push Gate for ephemeral
Codex/Claude CLI workers in any Git repository.

Roles (--role):
  Researcher Wing (read-only; cannot edit files or write to main):
    backlog      Triage issues, verify live origin/main staleness, enforce claim + overlap gates
    research     Empirical evals, live probes, GO/NO-GO gatekeeper (BUILD/SPIKE/REFRAME/REJECT)
    formalizer   Turn approved asks into checkable specs (invariants, proof command, <400-line slice)
  Engineering Manager Wing (isolated worktree; only lander writes to main):
    executor     Default builder: everything except performance (Shift-Left gate; never merges)
    perf-demon   All things performance: auto-enables --perf ABBA contract (never merges)
    lander       Sole writer to main: serialized 1-slot merge queue, fail-closed merge gate

Options:
  --status             Print active slot locks, live worker PIDs/roles/RSS/log sizes, and RAM, then exit
  --role <role>        Org-chart role: backlog | research | formalizer | executor | perf-demon | lander
  --worktree <path>    Absolute path to isolated git worktree (required; primary checkout blocked for writes)
  --prompt <file>      Task prompt file to append after mandatory role + worker header (required)
  --log <file>         Combined stdout/stderr log file (required)
  --out <file>         Final assistant message output path (required)
  --model <slug>       Codex model (default: $RSTACK_CODEX_MODEL or gpt-6.3-astra)
  --backend <mode>     Worker CLI: auto | codex | claude (default: auto; falls back to claude on Codex quota/rate limit)
  --claude-model <m>   Claude CLI model when using/falling back to claude (default: $RSTACK_CLAUDE_MODEL or claude-opus-5-6)
  --effort <level>     Reasoning effort: low | medium | high (default: medium; sets Claude effort too unless RSTACK_CLAUDE_EFFORT is set)
  --web-search <mode>  Codex web search mode: disabled | cached | indexed | live
  --overlap <paths>    Space-separated repo paths to check against open PRs (uses RSTACK_OVERLAP_CMD, package.json lanes:overlap, or gh)
  --stateful           Require seeded property/state-machine test before committing
  --decision-log <f>   Worker-exclusive append-only decision-log file outside the repo
  --perf               Require benchmark JSON schema (outputDigest, errors, workCounters) or hyperfine parity
  --check-slots        Verify open PRs < 4 (and heavy/compiled PRs < 2 when --rust is set)
  --rust               Count this task against the <= 2 concurrent heavy/Rust PR cap and rust queue class
  --subsystem <name>   Tag subsystem goal (checked against repo project-goals doc/skill if present)
  --read-only          Run read-only sandbox (implied automatically by backlog, research, formalizer)
  --no-queue           Bypass built-in FIFO slot scheduler (e.g. when wrapped by infinitary or another host scheduler)
  --dry-run            Assemble prompt and run pre-flight checks without spawning worker
  -h, --help           Show this help

Configuration env vars:
  RSTACK_CODEX_MODEL            Default Codex CLI model (default: gpt-6.3-astra)
  RSTACK_CLAUDE_MODEL           Default Claude CLI model (default: claude-opus-5-6)
  RSTACK_BACKEND                Default worker CLI backend: auto | codex | claude (default: auto)
  RSTACK_BUILDER_SLOTS          Max concurrent writable executor/perf-demon workers (default: 3)
  RSTACK_RUST_SLOTS             Max concurrent --rust workers (default: 1; prevents cgroup OOM under concurrent links)
  RSTACK_READONLY_SLOTS         Max concurrent read-only Researcher wing workers (default: 4)
  RSTACK_LANDER_SLOTS           Max concurrent Lander writers to main (default: 1; single-writer invariant)
  RSTACK_MIN_FREE_MIB           Wait until min(MemAvailable, cgroup headroom) >= MiB before launch (default: 3072)
  RSTACK_SCHEDULER_CMD          Optional host scheduler prefix (e.g. infinitary) replacing built-in slot queue
  RSTACK_OVERLAP_CMD            Optional overlap checker command receiving paths as args
  RSTACK_PRS_CMD                Optional open-PR lister printing PR numbers in column 1 (default: gh pr list)
  RSTACK_HEAVY_FILE_REGEX       Regex identifying heavy/compiled PR files (default: (\.rs$|Cargo\.(toml|lock)$))
  RSTACK_STATEFUL_REGEX         Regex auto-enabling --stateful on --overlap paths
  RSTACK_ALLOW_PRIMARY_CHECKOUT Set to 1 to allow writable workers in a primary git checkout (not recommended)
EOF
}

memory_headroom_mib() {
  local host_mib=""
  local cg_mib=""
  if [[ -r /proc/meminfo ]]; then
    host_mib="$(awk '/^MemAvailable:/ { print int($2 / 1024) }' /proc/meminfo)"
  fi
  if [[ -r /proc/self/cgroup ]]; then
    local rel_path
    rel_path="$(awk -F: '$1 == "0" { print $3; exit }' /proc/self/cgroup)"
    if [[ -n "$rel_path" ]]; then
      local cur="/sys/fs/cgroup${rel_path}"
      while [[ -n "$cur" && "$cur" == /sys/fs/cgroup* ]]; do
        if [[ -r "${cur}/memory.max" && -r "${cur}/memory.current" ]]; then
          local max_b cur_b
          max_b="$(cat "${cur}/memory.max" 2>/dev/null || true)"
          cur_b="$(cat "${cur}/memory.current" 2>/dev/null || true)"
          if [[ "$max_b" =~ ^[0-9]+$ && "$cur_b" =~ ^[0-9]+$ ]]; then
            local rem_mib=$(( (max_b - cur_b) / 1048576 ))
            (( rem_mib < 0 )) && rem_mib=0
            if [[ -z "$cg_mib" || "$rem_mib" -lt "$cg_mib" ]]; then
              cg_mib="$rem_mib"
            fi
          fi
        fi
        [[ "$cur" == "/sys/fs/cgroup" ]] && break
        cur="${cur%/*}"
      done
    fi
  fi
  local eff_mib="$host_mib"
  if [[ -n "$cg_mib" ]]; then
    if [[ -z "$eff_mib" || "$cg_mib" -lt "$eff_mib" ]]; then
      eff_mib="$cg_mib"
    fi
  fi
  printf '%s %s %s\n' "${eff_mib:-unknown}" "${host_mib:-unknown}" "${cg_mib:-unbounded}"
}

is_primary_git_checkout() {
  local dir="$1"
  local git_dir common_dir abs_git abs_common
  git_dir="$(git -C "$dir" rev-parse --git-dir 2>/dev/null || true)"
  common_dir="$(git -C "$dir" rev-parse --git-common-dir 2>/dev/null || true)"
  [[ -n "$git_dir" && -n "$common_dir" ]] || return 1
  abs_git="$(cd "$dir" && cd "$git_dir" 2>/dev/null && pwd -P || true)"
  abs_common="$(cd "$dir" && cd "$common_dir" 2>/dev/null && pwd -P || true)"
  [[ -n "$abs_git" && "$abs_git" == "$abs_common" ]]
}

check_overlap_paths() {
  local wt="$1"
  shift
  if [[ -n "${RSTACK_OVERLAP_CMD:-}" ]]; then
    # shellcheck disable=SC2086
    (cd "$wt" && $RSTACK_OVERLAP_CMD "$@")
    return $?
  fi
  if [[ -f "$wt/package.json" ]] && grep -q '"lanes:overlap"' "$wt/package.json" 2>/dev/null && command -v bun >/dev/null 2>&1; then
    local extra=()
    [[ "$READ_ONLY" -eq 1 ]] && extra=(--no-fetch)
    (cd "$wt" && bun run lanes:overlap "${extra[@]}" "$@")
    return $?
  fi
  if command -v gh >/dev/null 2>&1; then
    local hits
    # shellcheck disable=SC2016
    hits="$(
      cd "$wt" && gh pr list --state open --json number,title,files --jq '
        .[] | .number as $n | .title as $t | .files[].path | "\($n)\t\($t)\t\(.)"
      ' 2>/dev/null | awk -F'\t' -v targets="$*" '
        BEGIN { n = split(targets, arr, " ") }
        {
          for (i = 1; i <= n; i++) {
            if ($3 == arr[i] || index($3, arr[i] "/") == 1) {
              print "PR #" $1 " (" $2 "): " $3
              found = 1
            }
          }
        }
        END { exit(found ? 1 : 0) }
      '
    )" || {
      if [[ -n "$hits" ]]; then
        echo "Overlap with open PRs:" >&2
        echo "$hits" >&2
        return 1
      fi
    }
  fi
  return 0
}

ROLE=""
WORKTREE=""
PROMPT_FILE=""
LOG_FILE=""
OUT_FILE=""
MODEL="${RSTACK_CODEX_MODEL:-gpt-6.3-astra}"
BACKEND="${RSTACK_BACKEND:-auto}"
CLAUDE_MODEL="${RSTACK_CLAUDE_MODEL:-claude-opus-5-6}"
CLAUDE_EFFORT="${RSTACK_CLAUDE_EFFORT:-}"
EFFORT="medium"
WEB_SEARCH=""
SHOW_STATUS=0
OVERLAP_PATHS=""
STATEFUL=0
DECISION_LOG=""
PERF=0
CHECK_SLOTS=0
IS_RUST=0
SUBSYSTEM=""
READ_ONLY=0
NO_QUEUE=0
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --role) ROLE="$2"; shift 2 ;;
    --worktree) WORKTREE="$2"; shift 2 ;;
    --prompt) PROMPT_FILE="$2"; shift 2 ;;
    --log) LOG_FILE="$2"; shift 2 ;;
    --out) OUT_FILE="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --backend) BACKEND="$2"; shift 2 ;;
    --claude-model) CLAUDE_MODEL="$2"; shift 2 ;;
    --effort) EFFORT="$2"; shift 2 ;;
    --web-search) WEB_SEARCH="$2"; shift 2 ;;
    --status) SHOW_STATUS=1; shift ;;
    --overlap) OVERLAP_PATHS="$2"; shift 2 ;;
    --stateful) STATEFUL=1; shift ;;
    --decision-log) DECISION_LOG="$2"; shift 2 ;;
    --perf) PERF=1; shift ;;
    --check-slots) CHECK_SLOTS=1; shift ;;
    --rust) IS_RUST=1; shift ;;
    --subsystem) SUBSYSTEM="$2"; shift 2 ;;
    --read-only) READ_ONLY=1; shift ;;
    --no-queue) NO_QUEUE=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ "$SHOW_STATUS" -eq 1 ]]; then
  queue_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rstack/queue"
  read -r avail_mib host_mib cg_mib <<< "$(memory_headroom_mib)"
  echo "RSTACK_SWARM_MEM avail_mib=${avail_mib} host_avail_mib=${host_mib} cgroup_avail_mib=${cg_mib} min_free_mib=${RSTACK_MIN_FREE_MIB:-3072}"
  if [[ ! -d "$queue_dir" ]]; then
    echo "RSTACK_SWARM_SLOTS none"
    exit 0
  fi
  active=0
  shopt -s nullglob
  for lock_file in "$queue_dir"/*.lock; do
    slot_name="$(basename "$lock_file" .lock)"
    line="$(head -n 1 "$lock_file" 2>/dev/null || true)"
    read -r pid _ wt log_p out_p role_p <<< "$line"
    is_locked=0
    if command -v flock >/dev/null 2>&1; then
      if ! flock -n "$lock_file" true 2>/dev/null; then
        is_locked=1
      fi
    fi
    if [[ -n "$pid" && "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
      active=$((active + 1))
      rss_kb="$(ps -o rss= --ppid "$pid" -p "$pid" 2>/dev/null | awk '{s+=$1} END {print s+0}')"
      if [[ -z "$rss_kb" || "$rss_kb" -eq 0 ]]; then
        rss_kb="$(ps -o rss= -p "$pid" 2>/dev/null | awk '{s+=$1} END {print s+0}')"
      fi
      etime="$(ps -o etime= -p "$pid" 2>/dev/null | tr -d ' ')"
      log_bytes=0
      out_bytes=0
      [[ -n "$log_p" && -f "$log_p" ]] && log_bytes="$(wc -c < "$log_p" 2>/dev/null | tr -d ' ')"
      [[ -n "$out_p" && -f "$out_p" ]] && out_bytes="$(wc -c < "$out_p" 2>/dev/null | tr -d ' ')"
      echo "ACTIVE slot=${slot_name} role=${role_p:-executor} pid=${pid} etime=${etime:-?} rss_mib=$(( ${rss_kb:-0} / 1024 )) log_bytes=${log_bytes} out_bytes=${out_bytes} worktree=${wt:-?}"
    elif [[ "$is_locked" -eq 1 ]]; then
      active=$((active + 1))
      echo "ACTIVE slot=${slot_name} role=${role_p:-unknown} pid=unknown(locked-empty) worktree=${wt:-?}"
    fi
  done
  shopt -u nullglob
  echo "RSTACK_SWARM_SUMMARY active=${active}"
  exit 0
fi

if [[ -z "$ROLE" ]]; then
  if [[ "$READ_ONLY" -eq 1 ]]; then
    ROLE="research"
  elif [[ "$PERF" -eq 1 ]]; then
    ROLE="perf-demon"
  else
    ROLE="executor"
  fi
fi

WING="em"
case "$ROLE" in
  backlog|research|formalizer)
    WING="researcher"
    READ_ONLY=1
    ;;
  executor)
    WING="em"
    ;;
  perf-demon)
    WING="em"
    PERF=1
    ;;
  lander)
    WING="em"
    if [[ "$READ_ONLY" -eq 1 ]]; then
      echo "Couldn't launch worker: --role lander cannot be combined with --read-only." >&2
      exit 2
    fi
    ;;
  *)
    echo "Couldn't launch worker: invalid --role '$ROLE' (expected backlog|research|formalizer|executor|perf-demon|lander)." >&2
    exit 2
    ;;
esac

if [[ -n "$WEB_SEARCH" ]]; then
  case "$WEB_SEARCH" in
    disabled|cached|indexed|live) ;;
    *) echo "Couldn't launch worker: invalid --web-search mode '$WEB_SEARCH' (expected disabled|cached|indexed|live)." >&2; exit 2 ;;
  esac
fi

if [[ -z "$WORKTREE" || -z "$PROMPT_FILE" || -z "$LOG_FILE" || -z "$OUT_FILE" ]]; then
  echo "Couldn't launch worker: --worktree, --prompt, --log, and --out are required." >&2
  exit 2
fi

if [[ ! -d "$WORKTREE" ]]; then
  echo "Couldn't find worktree directory: $WORKTREE" >&2
  exit 2
fi

if [[ ! -f "$PROMPT_FILE" ]]; then
  echo "Couldn't find prompt file: $PROMPT_FILE" >&2
  exit 2
fi

if [[ "$READ_ONLY" -eq 0 && "${RSTACK_ALLOW_PRIMARY_CHECKOUT:-0}" -ne 1 ]]; then
  if is_primary_git_checkout "$WORKTREE"; then
    echo "Couldn't launch writable worker on primary git checkout ($WORKTREE). Create an isolated git worktree first (or set RSTACK_ALLOW_PRIMARY_CHECKOUT=1)." >&2
    exit 2
  fi
fi

if [[ -n "$OVERLAP_PATHS" ]]; then
  STATEFUL_RE="${RSTACK_STATEFUL_REGEX:-(state-machine|lifecycle|session|pool|broker|scheduler|queue|sync|lock)}"
  if [[ "$STATEFUL" -eq 0 && "$READ_ONLY" -eq 0 ]] && printf '%s\n' "$OVERLAP_PATHS" | grep -Eq "$STATEFUL_RE"; then
    STATEFUL=1
  fi
  # shellcheck disable=SC2086
  check_overlap_paths "$WORKTREE" $OVERLAP_PATHS
fi

if [[ "$CHECK_SLOTS" -eq 1 ]]; then
  if [[ -n "${RSTACK_PRS_CMD:-}" ]]; then
    # shellcheck disable=SC2086
    if ! PR_LIST="$(cd "$WORKTREE" && $RSTACK_PRS_CMD)"; then
      echo "Couldn't check open PR slots (RSTACK_PRS_CMD failed). Holding push fail-closed." >&2
      exit 3
    fi
  elif command -v gh >/dev/null 2>&1; then
    if ! PR_LIST="$(cd "$WORKTREE" && gh pr list --state open --author "@me" --json number,isDraft --jq '.[] | select(.isDraft | not) | .number')"; then
      echo "Couldn't check open PR slots (gh pr list failed). Holding push fail-closed." >&2
      exit 3
    fi
  else
    echo "Couldn't check open PR slots (neither RSTACK_PRS_CMD nor gh is available). Holding push fail-closed." >&2
    exit 3
  fi
  OPEN_NUMS="$(printf '%s\n' "$PR_LIST" | awk 'NF && $1 ~ /^[0-9]+$/ { print $1 }')"
  OPEN_COUNT="$(printf '%s\n' "$OPEN_NUMS" | awk 'NF { c++ } END { print c+0 }')"
  if [[ "$OPEN_COUNT" -ge 4 ]]; then
    echo "Couldn't open PR slot: $OPEN_COUNT open PRs already at cap (<= 4). Hold push until [slot-open]." >&2
    exit 3
  fi
  if [[ "$IS_RUST" -eq 1 && "$OPEN_COUNT" -gt 0 ]]; then
    HEAVY_RE="${RSTACK_HEAVY_FILE_REGEX:-(\.rs$|Cargo\.(toml|lock)$)}"
    RUST_COUNT=0
    while IFS= read -r pr_num; do
      [[ -z "$pr_num" ]] && continue
      if (cd "$WORKTREE" && gh pr view "$pr_num" --json files --jq '.files[].path' 2>/dev/null) | grep -Eq "$HEAVY_RE"; then
        RUST_COUNT=$((RUST_COUNT + 1))
      fi
    done <<< "$OPEN_NUMS"
    if [[ "$RUST_COUNT" -ge 2 ]]; then
      echo "Couldn't open heavy/Rust PR slot: $RUST_COUNT open heavy PRs already at cap (<= 2). Feed fast-lane PRs first." >&2
      exit 3
    fi
  fi
fi

mkdir -p "$(dirname "$LOG_FILE")" "$(dirname "$OUT_FILE")"
COMBINED_PROMPT="$(mktemp "${TMPDIR:-/tmp}/codex-brief-XXXXXX")"
trap 'rm -f "$COMBINED_PROMPT"' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKER_MD="${SCRIPT_DIR}/../worker.md"

cat <<EOF > "$COMBINED_PROMPT"
Read ${WORKTREE}/AGENTS.md (if present) before anything else.

## Org Role (${WING} wing -> ${ROLE})
EOF

case "$ROLE" in
  backlog)
    cat <<'EOF' >> "$COMBINED_PROMPT"
- You are **Backlog** (Researcher wing, strictly read-only). Never edit files, commit, push, or merge.
- Triage issues against live `origin/main`, verify whether an issue is already solved or stale, and enforce the **claim-first gate**: confirm no active PR, worker, or human collaborator owns overlapping files before marking an issue ready to claim.
- Under `-s read-only`, `.git/FETCH_HEAD` is read-only: avoid `git fetch` and pass `--no-fetch` to any overlap checker that supports it.
EOF
    ;;
  research)
    cat <<'EOF' >> "$COMBINED_PROMPT"
- You are **Research** (Researcher wing, strictly read-only). Never edit files, commit, push, or merge.
- Run empirical probes and evaluations against live `origin/main` and return a falsifiable gate verdict (`BUILD`, `SPIKE`, `REFRAME`, or `REJECT`) grounded in observed file paths, symbols, and command outputs.
- Under `-s read-only`, `.git/FETCH_HEAD` is read-only: avoid `git fetch` and pass `--no-fetch` to any overlap checker that supports it.
EOF
    ;;
  formalizer)
    cat <<'EOF' >> "$COMBINED_PROMPT"
- You are **Formalizer** (Researcher wing, strictly read-only). Never edit files, commit, push, or merge.
- Convert approved asks or decisions into checkable requirements: exact acceptance bar, invariants, non-goals, proof command, deletions/consolidations, and disjoint `< 400`-line slice boundaries ready for the Engineering Manager wing.
- Under `-s read-only`, `.git/FETCH_HEAD` is read-only: avoid `git fetch` and pass `--no-fetch` to any overlap checker that supports it.
EOF
    ;;
  executor)
    cat <<'EOF' >> "$COMBINED_PROMPT"
- You are **Executor** (Engineering Manager wing, non-performance builder). Build clean, tested slices for everything except performance hillclimbs.
- **You are NOT Lander.** Never push to `main`, never merge PRs, and never touch the primary checkout.
EOF
    ;;
  perf-demon)
    cat <<'EOF' >> "$COMBINED_PROMPT"
- You are **Perf Demon** (Engineering Manager wing, performance specialist). Own latency, memory, payload, and CI speed hillclimbs with empirical ABBA / `hyperfine` proof, `outputDigest` parity, `errors == 0`, and concrete work counters.
- **You are NOT Lander.** Never push to `main`, never merge PRs, and never touch the primary checkout.
EOF
    ;;
  lander)
    cat <<'EOF' >> "$COMBINED_PROMPT"
- You are **Lander** (Engineering Manager wing, **sole writer to `main`**). You serialize all landings through the single-writer Lander gate.
- Merge only when `main` is green, you read the product diff, every required check + exact-SHA verification + blinded independent review holds on the pushed HEAD, and the merge command confirms landing. Fast-forward primary `main` after landing; if `main` turns red, freeze non-fix merges and bisect.
EOF
    ;;
esac

cat <<'EOF' >> "$COMBINED_PROMPT"

## Worker Operating Rules
EOF

if [[ -f "$WORKER_MD" ]]; then
  cat "$WORKER_MD" >> "$COMBINED_PROMPT"
fi

if [[ "$ROLE" == "executor" || "$ROLE" == "perf-demon" ]]; then
  cat <<'EOF' >> "$COMBINED_PROMPT"

## Mechanical Shift-Left Pre-Push Gate (Mandatory Before Committing)

1. **Async, lifecycle & mutation interleavings:** Trace restart/remount, undo/redo (verify state-hash/cache keying), cancel mid-flight, stale closures over long-lived transports, and mutating vs non-mutating inputs (no-op replays must not falsely dirty state).
2. **Non-happy-path boundaries:** Add at least 2 negative/boundary tests beyond the repro.
3. **Diff-scoped fault check:** For each new guard you add, confirm your test fails when that guard is inverted or removed, then restore the guard.
4. **Test hygiene & DRY:** Clean up listeners/timers/module stores (tests may share module state or run shuffled), follow the repository's comment/style rules, and delete superseded code in the same PR.
5. **Fast local, heavy CI:** Run only changed-scoped fast checks locally (changed-file check script, nearest unit tests, changed-crate/package lints). Never override `.cargo/config.toml`'s `rustc-wrapper` when the repo already configures one. When checking strict lint on uncommitted changes, target edited paths directly rather than comparing only committed `HEAD`. Never run full-workspace test, lint, or E2E sweeps locally unless reproducing a CI-only failure or risky migration; leave heavy suites to CI.
EOF

  if [[ "$STATEFUL" -eq 1 ]]; then
    cat <<'EOF' >> "$COMBINED_PROMPT"
6. **Stateful invariant requirement:** Because this change modifies a state machine or lifecycle, extend or add a seeded property/state-machine test (e.g. `fast-check`, `proptest`, or `hypothesis`) covering all actions and invariants before finishing.
EOF
  fi

  if [[ "$PERF" -eq 1 ]]; then
    cat <<'EOF' >> "$COMBINED_PROMPT"
7. **Empirical perf benchmark contract:** Use `hyperfine` (for CLI/build benchmarks) or add/extend a repeatable benchmark driver that prints one JSON line to stderr (`eprintln!` in Rust, never `println!`) containing `elapsedNs`, `operations`, `successfulOperations`, `errors`, `outputDigest`, and concrete `workCounters`. When touching compiled crates, run changed-crate tests and `cargo clippy -p <changed-crate> --all-targets -- -D warnings` locally before committing; leave full `--workspace` sweeps to CI.
EOF
  fi
fi

if [[ -n "$SUBSYSTEM" ]]; then
  cat <<EOF >> "$COMBINED_PROMPT"
- **Subsystem goal alignment (${SUBSYSTEM}):** Check the repository's project-goals documentation or installed \`project-goals\` skill (when present) for the \`${SUBSYSTEM}\` metric and run its listed verification command before handoff.
EOF
fi

if [[ -n "$DECISION_LOG" ]]; then
  mkdir -p "$(dirname "$DECISION_LOG")"
  cat <<EOF >> "$COMBINED_PROMPT"
- **Decision log (${DECISION_LOG}):** Append only meaningful unprompted product, design, or implementation choices (\`choice\`, \`reason\`, \`alternatives\` tagged \`built\`/\`tested\`/\`previous\`/\`considered\`), findings with specific retests, raw metrics (statistic, sample size, units, environment), and check results to \`${DECISION_LOG}\`. Never repeat explicit user instructions, never fabricate alternatives, and never edit any other worker's decision file.
EOF
fi

printf '\n---\n\n' >> "$COMBINED_PROMPT"
cat "$PROMPT_FILE" >> "$COMBINED_PROMPT"

QUEUE_CLASS="builder"
QUEUE_SLOTS="${RSTACK_BUILDER_SLOTS:-3}"
if [[ "$ROLE" == "lander" ]]; then
  QUEUE_CLASS="lander"
  QUEUE_SLOTS="${RSTACK_LANDER_SLOTS:-1}"
elif [[ "$READ_ONLY" -eq 1 ]]; then
  QUEUE_CLASS="readonly"
  QUEUE_SLOTS="${RSTACK_READONLY_SLOTS:-4}"
elif [[ "$IS_RUST" -eq 1 ]]; then
  QUEUE_CLASS="rust"
  QUEUE_SLOTS="${RSTACK_RUST_SLOTS:-1}"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "DRY_RUN_OK wing=$WING role=$ROLE read_only=$READ_ONLY worktree=$WORKTREE backend=$BACKEND model=$MODEL claude_model=$CLAUDE_MODEL claude_effort=${CLAUDE_EFFORT:-$EFFORT} effort=$EFFORT stateful=$STATEFUL perf=$PERF decision_log=${DECISION_LOG:-none} queue_class=$QUEUE_CLASS queue_slots=$QUEUE_SLOTS no_queue=$NO_QUEUE"
  exit 0
fi

export VITEST_MAX_WORKERS="${VITEST_MAX_WORKERS:-2}"
export NODE_OPTIONS="${NODE_OPTIONS:---max-old-space-size=2048}"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$WORKTREE/target}"
if [[ "$IS_RUST" -eq 1 ]]; then
  export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-1}"
  export CARGO_INCREMENTAL="${CARGO_INCREMENTAL:-0}"
fi

SANDBOX_ARGS=(--dangerously-bypass-approvals-and-sandbox)
if [[ "$READ_ONLY" -eq 1 ]]; then
  SANDBOX_ARGS=(-s read-only)
fi
WEB_SEARCH_ARGS=()
if [[ -n "$WEB_SEARCH" ]]; then
  WEB_SEARCH_ARGS=(--web-search "$WEB_SEARCH")
fi

wait_for_memory_floor() {
  local min_mib="${RSTACK_MIN_FREE_MIB:-3072}"
  [[ "$min_mib" -le 0 || ! -r /proc/meminfo ]] && return 0
  local announced=0
  while true; do
    local avail_mib host_mib cg_mib
    read -r avail_mib host_mib cg_mib <<< "$(memory_headroom_mib)"
    if [[ ! "$avail_mib" =~ ^[0-9]+$ || "$avail_mib" -ge "$min_mib" ]]; then
      return 0
    fi
    if [[ "$announced" -eq 0 ]]; then
      echo "SPAWN_CODEX_QUEUED reason=low_mem role=$ROLE avail_mib=$avail_mib host_avail_mib=$host_mib cgroup_avail_mib=$cg_mib min_free_mib=$min_mib"
      announced=1
    fi
    sleep 3
  done
}

acquire_slot() {
  local class="$1"
  local slots="$2"
  local queue_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rstack/queue"
  mkdir -p "$queue_dir"
  local announced=0
  while true; do
    for ((i = 1; i <= slots; i++)); do
      local lock_file="${queue_dir}/${class}-slot-${i}.lock"
      exec 9>>"$lock_file"
      if command -v flock >/dev/null 2>&1; then
        if flock -n 9; then
          truncate -s 0 "$lock_file" 2>/dev/null || true
          printf '%s %s %s %s %s %s\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$WORKTREE" "$LOG_FILE" "$OUT_FILE" "$ROLE" >&9
          echo "SPAWN_CODEX_SLOT class=$class role=$ROLE slot=$i/$slots"
          return 0
        fi
      else
        exec 9>&-
        echo "SPAWN_CODEX_SLOT class=$class role=$ROLE slot=unmanaged"
        return 0
      fi
      exec 9>&-
    done
    if [[ "$announced" -eq 0 ]]; then
      echo "SPAWN_CODEX_QUEUED class=$class role=$ROLE slots=$slots worktree=$WORKTREE"
      announced=1
    fi
    sleep 2
  done
}

run_claude_cli() {
  local resume_mode="${1:-0}"
  local claude_bin
  claude_bin="$(command -v claude || echo "$HOME/.local/bin/claude")"
  if [[ ! -x "$claude_bin" ]]; then
    echo "Couldn't launch fallback Claude CLI ($claude_bin not found)." >&2
    return 127
  fi
  local prompt_in="$COMBINED_PROMPT"
  local fallback_prompt=""
  if [[ "$resume_mode" -eq 1 ]]; then
    fallback_prompt="$(mktemp "${TMPDIR:-/tmp}/claude-fallback-brief-XXXXXX")"
    cat <<'EOF' > "$fallback_prompt"
Codex hit its usage/rate limit mid-run on this worktree. Inspect `git status` and `git diff` first so you preserve valid in-progress edits, then complete the original task cleanly.

EOF
    cat "$COMBINED_PROMPT" >> "$fallback_prompt"
    prompt_in="$fallback_prompt"
  fi
  local claude_eff="${CLAUDE_EFFORT:-$EFFORT}"
  local claude_args=(-p --no-session-persistence --model "$CLAUDE_MODEL" --effort "$claude_eff")
  if [[ "$READ_ONLY" -eq 1 ]]; then
    claude_args+=(--tools "Read,Grep,Glob,WebSearch")
  else
    claude_args+=(--dangerously-skip-permissions)
  fi
  echo "SPAWN_CODEX_START backend=claude role=$ROLE model=$CLAUDE_MODEL effort=$claude_eff worktree=$WORKTREE log=$LOG_FILE out=$OUT_FILE"
  set +e
  "$claude_bin" "${claude_args[@]}" < "$prompt_in" > "$OUT_FILE" 2>> "$LOG_FILE" 9>&-
  local rc=$?
  set -e
  [[ -n "$fallback_prompt" ]] && rm -f "$fallback_prompt"
  cat "$OUT_FILE" >> "$LOG_FILE" 2>/dev/null || true
  return "$rc"
}

codex_hit_quota() {
  [[ -f "$LOG_FILE" ]] || return 1
  tail -n 80 "$LOG_FILE" | grep -Eiq '(usage[[:space:]_-]*limit|quota[[:space:]_-]*(exceeded|reached|exhausted)|rate[[:space:]_-]*limit[[:space:]]*(exceeded|reached|error)|too many requests|http[[:space:]]+429|status[[:space:]:=]*429\b|429[[:space:]]+too many|out of credits|limit exceeded|hit your limit)'
}

cd "$WORKTREE"
if [[ -n "${RSTACK_SCHEDULER_CMD:-}" && "$NO_QUEUE" -eq 0 ]]; then
  echo "SPAWN_CODEX_START scheduler=external backend=$BACKEND role=$ROLE model=$MODEL effort=$EFFORT worktree=$WORKTREE log=$LOG_FILE out=$OUT_FILE"
  set +e
  # shellcheck disable=SC2086
  $RSTACK_SCHEDULER_CMD codex exec "${SANDBOX_ARGS[@]}" "${WEB_SEARCH_ARGS[@]}" -m "$MODEL" --effort "$EFFORT" -C "$WORKTREE" -o "$OUT_FILE" - < "$COMBINED_PROMPT" > "$LOG_FILE" 2>&1
  RC=$?
  set -e
else
  if [[ "$NO_QUEUE" -eq 0 ]]; then
    acquire_slot "$QUEUE_CLASS" "$QUEUE_SLOTS"
    wait_for_memory_floor
  fi
  if [[ "$BACKEND" == "claude" ]]; then
    run_claude_cli
    RC=$?
  else
    echo "SPAWN_CODEX_START backend=codex role=$ROLE model=$MODEL effort=$EFFORT worktree=$WORKTREE log=$LOG_FILE out=$OUT_FILE"
    set +e
    codex exec "${SANDBOX_ARGS[@]}" "${WEB_SEARCH_ARGS[@]}" -m "$MODEL" --effort "$EFFORT" -C "$WORKTREE" -o "$OUT_FILE" - < "$COMBINED_PROMPT" > "$LOG_FILE" 2>&1 9>&-
    RC=$?
    set -e
    if [[ "$RC" -ne 0 && "$BACKEND" == "auto" ]] && codex_hit_quota; then
      echo "SPAWN_CODEX_FALLBACK backend=claude role=$ROLE reason=quota worktree=$WORKTREE"
      run_claude_cli 1
      RC=$?
    fi
  fi
fi
echo "SPAWN_CODEX_DONE exit=$RC role=$ROLE out=$OUT_FILE"
exit "$RC"
