#!/usr/bin/env bash
# CONTRACT: references/verification-contract.md v1 - behaviour is specified
# there, not here. Any change must land in three files: the contract, this
# script and verify-citations.ps1, plus fixtures/expected.txt.
set -euo pipefail

CONTRACT_VERSION=1
SCRIPT_VERSION=1.0.0
IMPL=bash

if [ "${BASH_VERSINFO[0]}" -lt 4 ]; then
  printf 'verify-citations: bash 4 or newer required (found %s)\n' "${BASH_VERSION}" >&2
  exit 2
fi

usage_error() { printf 'verify-citations: %s\n' "$1" >&2; exit 2; }

# ------------------------------------------------------------------ defaults
TRANSCRIPT=""
DOCS_ARG=""
ROOT="."
ONLY="citations,paths,links,stats"
FORMAT="text"
STRICT=0
ALLOW_MISSING=""
IGNORE="node_modules/**,dist/**,build/**,coverage/**,.venv/**,.git/**"
SPEAKER_PATTERN='^\[([0-9]{2}:[0-9]{2})\][[:space:]]+([^:]+):'
SELFTEST=0
BANNER_ROOT=""

for arg in "$@"; do
  case "$arg" in
    --transcript=*)     TRANSCRIPT="${arg#*=}" ;;
    --docs=*)           DOCS_ARG="${arg#*=}" ;;
    --root=*)           ROOT="${arg#*=}" ;;
    --only=*)           ONLY="${arg#*=}" ;;
    --format=*)         FORMAT="${arg#*=}" ;;
    --strict)           STRICT=1 ;;
    --allow-missing=*)  ALLOW_MISSING="${arg#*=}" ;;
    --ignore=*)         IGNORE="${arg#*=}" ;;
    --speaker-pattern=*) SPEAKER_PATTERN="${arg#*=}" ;;
    --selftest)         SELFTEST=1 ;;
    --version)          printf 'verify-citations %s (contract v%s) [%s]\n' "$SCRIPT_VERSION" "$CONTRACT_VERSION" "$IMPL"; exit 0 ;;
    -h|--help)          sed -n '1,4p' "$0"; printf '\nSee references/verification-contract.md for the full specification.\n'; exit 0 ;;
    *)                  usage_error "unknown flag: $arg" ;;
  esac
done

case "$FORMAT" in text|json) ;; *) usage_error "unknown format: $FORMAT" ;; esac

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ "$SELFTEST" -eq 1 ]; then
  FIXDIR="$SCRIPT_DIR/fixtures"
  [ -d "$FIXDIR" ] || usage_error "fixtures directory not found: $FIXDIR"
  TRANSCRIPT="$FIXDIR/transcript.md"
  DOCS_ARG="$FIXDIR/doc.md,$FIXDIR/other.md,$FIXDIR/tracker.md"
  ROOT="$FIXDIR"
  ONLY="citations,paths,links,stats"
  FORMAT="text"
  STRICT=0
  ALLOW_MISSING=""
  BANNER_ROOT="<fixtures>"
fi

[ -n "$DOCS_ARG" ]   || usage_error "--docs is required"
[ -n "$TRANSCRIPT" ] || usage_error "--transcript is required"
[ -r "$TRANSCRIPT" ] || usage_error "cannot read transcript: $TRANSCRIPT"
[ -d "$ROOT" ]       || usage_error "root is not a directory: $ROOT"

ROOT_ABS="$(cd "$ROOT" && pwd)"
[ -n "$BANNER_ROOT" ] || BANNER_ROOT="$ROOT"

want() { case ",$ONLY," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }
for c in ${ONLY//,/ }; do
  case "$c" in citations|paths|links|stats) ;; *) usage_error "unknown check: $c" ;; esac
done

# ------------------------------------------------------------------ helpers

# Display form of a path: forward slashes, no leading "./", ROOT_ABS prefix
# stripped when present. Sets the global RELPATH (no fork at the call site).
#
# The input is deliberately the path as supplied or discovered, never an
# absolutized one: absolutizing first makes every document that lives outside
# --root print its full filesystem path, which destroys column alignment and
# leaks machine-specific strings into output that the two implementations are
# supposed to produce identically.
RELPATH=""
relpath() {
  local p="${1//\\//}"
  case "$p" in
    "$ROOT_ABS"/*) p="${p#"$ROOT_ABS"/}" ;;
  esac
  p="${p#./}"
  RELPATH="$p"
}

matches_any_glob() {
  local tok="$1" list="$2" g
  [ -n "$list" ] || return 1
  for g in ${list//,/ }; do
    # shellcheck disable=SC2053
    [[ $tok == $g ]] && return 0
  done
  return 1
}

# Collect code regions for one line into REGIONS.
# Inside a fence the whole line is a region; outside, only inline code spans.
REGIONS=""
extract_regions() {
  local line="$1" fenced="$2" rest span
  REGIONS=""
  if [ "$fenced" -eq 1 ]; then
    REGIONS="$line"
    return
  fi
  rest="$line"
  # Each iteration consumes at least one backtick, so this always terminates.
  while [ "${rest#*\`}" != "$rest" ]; do
    rest="${rest#*\`}"
    span="${rest%%\`*}"
    if [ "$span" = "$rest" ]; then break; fi   # unbalanced backtick: stop
    REGIONS="$REGIONS $span"
    rest="${rest#*\`}"
  done
}

MIME_TOPS=" application text image audio video multipart font model message "

# Regexes live in variables: inside [[ =~ ]] an inline backslash-quote would be
# eaten by the shell before the regex engine ever sees it.
RE_CITATION="\[([0-9]{2}:[0-9]{2})\]([[:space:]]+([A-Z][A-Za-z'-]*))?"
RE_LINK="\]\(([^)]+)\)"
RE_EXT="\.[A-Za-z0-9]{1,8}$"
RE_MIME="^([a-z]+)/[^/]+$"
RE_ROWID="^[A-Z][A-Za-z0-9]*-[A-Za-z0-9-]*$"
RE_TOTAL="\|[[:space:]]*Total rows[[:space:]]*\|[[:space:]]*([0-9]+)"
RE_TRANSCRIPT_PCT="\|[[:space:]]*Rows with .Source = TRANSCRIPT.[[:space:]]*\|[[:space:]]*([0-9]+)[[:space:]]*\(([0-9.]+)%"
RE_CODE="\|[[:space:]]*Rows with .Source = CODE.[[:space:]]*\|[[:space:]]*([0-9]+)"
RE_COVERAGE="^\*\*Coverage:\*\*[[:space:]]+([0-9]+)[[:space:]]+rows"

is_candidate_path() {
  local tok="$1"
  case "$tok" in */*) ;; *) return 1 ;; esac
  # extension on the final segment, or a trailing slash
  if [[ ! $tok =~ $RE_EXT ]] && [ "${tok: -1}" != "/" ]; then return 1; fi
  case "$tok" in
    *://*) return 1 ;;
    /*)    return 1 ;;
    *\<*|*\>*|*\{*|*\}*|*\**|*\$*|*\|*|*\\*) return 1 ;;
    */:*)  return 1 ;;
  esac
  # documented belt-and-braces: two-segment MIME types
  if [[ $tok =~ $RE_MIME ]] && [[ $MIME_TOPS == *" ${BASH_REMATCH[1]} "* ]]; then
    return 1
  fi
  matches_any_glob "$tok" "$IGNORE" && return 1
  return 0
}

# Sets the global TOKEN rather than echoing: a $(...) call site here would fork
# once per whitespace-separated token in every code span in every document,
# which on Windows costs more than the entire rest of the run.
TOKEN=""
strip_token() {
  local t="$1"
  t="${t%%,}"; t="${t%%;}"; t="${t%.}"
  t="${t#\(}"; t="${t%\)}"
  t="${t#\[}"; t="${t%\]}"
  t="${t#\{}"; t="${t%\}}"
  t="${t#\"}"; t="${t%\"}"
  t="${t#\'}"; t="${t%\'}"
  t="${t%:}"
  TOKEN="$t"
}

# ------------------------------------------------------- transcript indexing
declare -A TURNS=()
declare -A SPEAKERS_AT=()
TURN_COUNT=0

while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"
  if [[ $line =~ $SPEAKER_PATTERN ]]; then
    ts="${BASH_REMATCH[1]}"
    spk="${BASH_REMATCH[2]}"
    spk="${spk#"${spk%%[![:space:]]*}"}"
    spk="${spk%"${spk##*[![:space:]]}"}"
    TURNS["$ts|$spk"]=1
    TURN_COUNT=$((TURN_COUNT + 1))
    if [ -z "${SPEAKERS_AT[$ts]:-}" ]; then
      SPEAKERS_AT["$ts"]="$spk"
    else
      case ", ${SPEAKERS_AT[$ts]}," in
        *", $spk,"*) ;;
        *) SPEAKERS_AT["$ts"]="${SPEAKERS_AT[$ts]}, $spk" ;;
      esac
    fi
  fi
done < "$TRANSCRIPT"

if [ "$TURN_COUNT" -eq 0 ]; then
  usage_error "no speaker turns indexed in $TRANSCRIPT - check the transcript format or pass --speaker-pattern"
fi

SPEAKER_COUNT=0
declare -A SEEN_SPEAKER=()
for key in "${!TURNS[@]}"; do
  name="${key#*|}"
  if [ -z "${SEEN_SPEAKER[$name]:-}" ]; then
    SEEN_SPEAKER["$name"]=1
    SPEAKER_COUNT=$((SPEAKER_COUNT + 1))
  fi
done

# ------------------------------------------------------------ document list
DOCS=()
for entry in ${DOCS_ARG//,/ }; do
  if [ -d "$entry" ]; then
    while IFS= read -r f; do DOCS+=("$f"); done < <(find "$entry" -type f -name '*.md' | LC_ALL=C sort)
  elif [ -f "$entry" ]; then
    DOCS+=("$entry")
  elif [ -f "$ROOT/$entry" ]; then
    DOCS+=("$ROOT/$entry")
  else
    usage_error "docs entry not found: $entry"
  fi
done
[ "${#DOCS[@]}" -gt 0 ] || usage_error "--docs matched no files"

# ------------------------------------- pass 1: run-scoped new-file registry
declare -A DECLARED_NEW=()
for doc in "${DOCS[@]}"; do
  fenced=0
  p1_docdir="$(cd "$(dirname "$doc")" && pwd)"
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "${line#"${line%%[![:space:]]*}"}" in '```'*) fenced=$((1 - fenced)); continue ;; esac
    lower="${line,,}"
    case "$lower" in
      *'(new)'*|*'<!-- verify:new -->'*) ;;
      *) continue ;;
    esac
    extract_regions "$line" "$fenced"
    for raw in $REGIONS; do
      strip_token "$raw"
      is_candidate_path "$TOKEN" || continue
      # A path that already resolves needs no exemption. Registering it would
      # both pollute the report and mask its later deletion.
      [ -e "$ROOT_ABS/$TOKEN" ] && continue
      [ -e "$p1_docdir/$TOKEN" ] && continue
      DECLARED_NEW["$TOKEN"]=1
    done
  done < "$doc"
done
for g in ${ALLOW_MISSING//,/ }; do
  [ -n "$g" ] && DECLARED_NEW["$g"]=1
done

declared_new_covers() {
  local tok="$1" key
  [ -n "${DECLARED_NEW[$tok]:-}" ] && return 0
  for key in "${!DECLARED_NEW[@]}"; do
    case "$key" in
      */) case "$tok" in "$key"*) return 0 ;; esac ;;
      *)  # shellcheck disable=SC2053
          [[ $tok == $key ]] && return 0 ;;
    esac
  done
  return 1
}

# --------------------------------------------------------- pass 2: analysis
FINDINGS=()
declare -A CHECKED=() FAILED=() WARNED=()
for c in citations paths links stats; do CHECKED[$c]=0; FAILED[$c]=0; WARNED[$c]=0; done
CHECK_INDEX_citations=1; CHECK_INDEX_paths=2; CHECK_INDEX_links=3; CHECK_INDEX_stats=4

add_finding() {
  local sev="$1" check="$2" doc="$3" ln="$4" subject="$5" detail="$6" idx rec
  eval "idx=\$CHECK_INDEX_$check"
  printf -v rec '%s\t%s\t%08d\t%s\t%s\t%s' "$idx" "$doc" "$ln" "$subject" "$sev" "$detail"
  FINDINGS+=("$rec")
  if [ "$sev" = "FAIL" ]; then FAILED[$check]=$((FAILED[$check] + 1)); else WARNED[$check]=$((WARNED[$check] + 1)); fi
}

STAT_SKIPPED=0

for doc in "${DOCS[@]}"; do
  relpath "$doc"; docrel="$RELPATH"
  docdir="$(cd "$(dirname "$doc")" && pwd)"
  fenced=0
  lineno=0
  dr_total=0; dr_transcript=0; dr_code=0
  STAT_CLAIMS=()

  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    lineno=$((lineno + 1))
    trimmed="${line#"${line%%[![:space:]]*}"}"

    case "$trimmed" in '```'*) fenced=$((1 - fenced)); continue ;; esac

    # ---- citations
    if want citations; then
      rest="$line"
      while [[ $rest =~ $RE_CITATION ]]; do
        whole="${BASH_REMATCH[0]}"
        ts="${BASH_REMATCH[1]}"
        name="${BASH_REMATCH[3]:-}"
        CHECKED[citations]=$((CHECKED[citations] + 1))
        if [ -z "$name" ]; then
          add_finding WARN citations "$docrel" "$lineno" "[$ts]" "bare timestamp, no speaker"
        elif [ -n "${TURNS["$ts|$name"]:-}" ]; then
          :
        elif [ -n "${SPEAKERS_AT[$ts]:-}" ]; then
          add_finding FAIL citations "$docrel" "$lineno" "[$ts] $name" "spoke at $ts: ${SPEAKERS_AT[$ts]}"
        else
          add_finding FAIL citations "$docrel" "$lineno" "[$ts] $name" "no turn at $ts"
        fi
        rest="${rest#*"$whole"}"
      done
    fi

    # ---- paths
    if want paths; then
      extract_regions "$line" "$fenced"
      for raw in $REGIONS; do
        strip_token "$raw"
        tok="$TOKEN"
        is_candidate_path "$tok" || continue
        CHECKED[paths]=$((CHECKED[paths] + 1))
        if [ -e "$ROOT_ABS/$tok" ] || [ -e "$docdir/$tok" ]; then
          continue
        fi
        declared_new_covers "$tok" && continue
        add_finding FAIL paths "$docrel" "$lineno" "$tok" "not found under root or alongside doc"
      done
    fi

    # ---- links
    # Skipped inside a fence: a "](" sequence in a code block is example text,
    # not a link. Documentation quoting a regex would otherwise report itself.
    if want links && [ "$fenced" -eq 0 ]; then
      rest="$line"
      while [[ $rest =~ $RE_LINK ]]; do
        whole="${BASH_REMATCH[0]}"
        target="${BASH_REMATCH[1]}"
        rest="${rest#*"$whole"}"
        target="${target%% \"*}"
        target="${target%%#*}"
        [ -n "$target" ] || continue
        case "$target" in
          http://*|https://*|mailto:*|*://*) continue ;;
          # placeholder targets in document templates
          *'{'*|*'}'*|*'<'*|*'>'*|*'...'*) continue ;;
        esac
        CHECKED[links]=$((CHECKED[links] + 1))
        [ -e "$docdir/$target" ] || add_finding FAIL links "$docrel" "$lineno" "$target" "target does not resolve"
      done
    fi

    # ---- stats: accumulate row counts and stash self-claims
    if want stats; then
      case "$line" in
        '|'*)
          first="${line#|}"; first="${first%%|*}"
          first="${first#"${first%%[![:space:]]*}"}"; first="${first%"${first##*[![:space:]]}"}"
          if [[ $first =~ $RE_ROWID ]]; then
            dr_total=$((dr_total + 1))
            IFS='|' read -r -a cells <<< "$line"
            for cell in "${cells[@]}"; do
              cell="${cell#"${cell%%[![:space:]]*}"}"; cell="${cell%"${cell##*[![:space:]]}"}"
              case "$cell" in
                TRANSCRIPT) dr_transcript=$((dr_transcript + 1)) ;;
                CODE)       dr_code=$((dr_code + 1)) ;;
              esac
            done
          fi
          ;;
      esac
      if [[ $line =~ $RE_TOTAL ]]; then
        STAT_CLAIMS+=("$lineno|Total rows|${BASH_REMATCH[1]}|")
      elif [[ $line =~ $RE_TRANSCRIPT_PCT ]]; then
        STAT_CLAIMS+=("$lineno|Rows with TRANSCRIPT|${BASH_REMATCH[1]}|${BASH_REMATCH[2]}")
      elif [[ $line =~ $RE_CODE ]]; then
        STAT_CLAIMS+=("$lineno|Rows with CODE|${BASH_REMATCH[1]}|")
      elif [[ $line =~ $RE_COVERAGE ]]; then
        STAT_CLAIMS+=("$lineno|Coverage|${BASH_REMATCH[1]}|")
      fi
    fi
  done < "$doc"

  # ---- stats: compare stashed claims against the recount
  if want stats; then
    if [ "${#STAT_CLAIMS[@]}" -eq 0 ]; then
      STAT_SKIPPED=$((STAT_SKIPPED + 1))
    else
      for claim in "${STAT_CLAIMS[@]}"; do
        IFS='|' read -r cln clabel cval cpct <<< "$claim"
        CHECKED[stats]=$((CHECKED[stats] + 1))
        case "$clabel" in
          "Total rows"|"Coverage")     actual=$dr_total ;;
          "Rows with TRANSCRIPT")      actual=$dr_transcript ;;
          "Rows with CODE")            actual=$dr_code ;;
          *)                           actual="" ;;
        esac
        if [ -z "$actual" ]; then
          add_finding WARN stats "$docrel" "$cln" "$clabel" "cannot be recounted"
          continue
        fi
        if [ "$cval" -ne "$actual" ]; then
          add_finding FAIL stats "$docrel" "$cln" "$clabel" "declared $cval, actual $actual"
          continue
        fi
        if [ -n "$cpct" ] && [ "$dr_total" -gt 0 ]; then
          if ! awk -v d="$cpct" -v a="$actual" -v t="$dr_total" \
               'BEGIN { p = 100*a/t; exit ((p-d <= 0.1 && d-p <= 0.1) ? 0 : 1) }'; then
            realpct="$(awk -v a="$actual" -v t="$dr_total" 'BEGIN { printf "%.1f", 100*a/t }')"
            add_finding FAIL stats "$docrel" "$cln" "$clabel" "declared $cpct%, actual $realpct%"
          fi
        fi
      done
    fi
  fi
done

# ------------------------------------------------------------------- output
TOTAL_FAIL=0; TOTAL_WARN=0
for c in citations paths links stats; do
  TOTAL_FAIL=$((TOTAL_FAIL + FAILED[$c]))
  TOTAL_WARN=$((TOTAL_WARN + WARNED[$c]))
done

if [ "$TOTAL_FAIL" -gt 0 ]; then RESULT=FAIL; else RESULT=PASS; fi

DECLARED_LIST=""
if [ "${#DECLARED_NEW[@]}" -gt 0 ]; then
  DECLARED_LIST="$(printf '%s\n' "${!DECLARED_NEW[@]}" | LC_ALL=C sort | paste -sd, - | sed 's/,/, /g')"
fi

render_text() {
  printf 'verify-citations %s (contract v%s) [%s]\n' "$SCRIPT_VERSION" "$CONTRACT_VERSION" "$IMPL"
  relpath "$TRANSCRIPT"
  printf 'transcript: %s  (%d speakers, %d turns)\n' "$RELPATH" "$SPEAKER_COUNT" "$TURN_COUNT"
  printf 'root:       %s\n' "$BANNER_ROOT"
  printf 'docs:       %d file(s)\n' "${#DOCS[@]}"
  printf 'checks:     %s\n' "${ONLY//,/, }"

  if [ "${#FINDINGS[@]}" -gt 0 ]; then
    printf '\n'
    printf '%s\n' "${FINDINGS[@]}" \
      | LC_ALL=C sort -t"$(printf '\t')" -k1,1n -k2,2 -k3,3n -k4,4 \
      | while IFS=$'\t' read -r _idx fdoc fln fsub fsev fdet; do
          case "$_idx" in 1) cname=citations ;; 2) cname=paths ;; 3) cname=links ;; 4) cname=stats ;; esac
          printf '%-4s  %-9s  %-24s  %-17s  %s\n' "$fsev" "$cname" "$fdoc:$((10#$fln))" "$fsub" "$fdet"
        done
  fi

  printf '\n'
  printf '%-10s %7s %5s %5s\n' "check" "checked" "fail" "warn"
  for c in citations paths links stats; do
    want "$c" || continue
    printf '%-10s %7d %5d %5d\n' "$c" "${CHECKED[$c]}" "${FAILED[$c]}" "${WARNED[$c]}"
  done

  printf '\n'
  if [ -n "$DECLARED_LIST" ]; then
    printf 'new-file declarations: %d  (%s)\n' "${#DECLARED_NEW[@]}" "$DECLARED_LIST"
  else
    printf 'new-file declarations: 0\n'
  fi
  if want stats && [ "$STAT_SKIPPED" -gt 0 ]; then
    printf 'stats: SKIP on %d document(s) with no self-reported count\n' "$STAT_SKIPPED"
  fi
  printf 'RESULT: %s  (%d failure(s), %d warning(s))\n' "$RESULT" "$TOTAL_FAIL" "$TOTAL_WARN"
}

json_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

render_json() {
  printf '{\n'
  printf '  "version": "%s",\n' "$SCRIPT_VERSION"
  printf '  "contract": %s,\n' "$CONTRACT_VERSION"
  printf '  "root": "%s",\n' "$(json_escape "$BANNER_ROOT")"
  relpath "$TRANSCRIPT"
  printf '  "transcript": { "path": "%s", "speakers": %d, "turns": %d },\n' \
    "$(json_escape "$RELPATH")" "$SPEAKER_COUNT" "$TURN_COUNT"
  printf '  "summary": {'
  local sep=""
  for c in citations paths links stats; do
    want "$c" || continue
    printf '%s\n    "%s": { "checked": %d, "fail": %d, "warn": %d }' "$sep" "$c" "${CHECKED[$c]}" "${FAILED[$c]}" "${WARNED[$c]}"
    sep=","
  done
  printf '\n  },\n'
  printf '  "declaredNew": ['
  if [ -n "$DECLARED_LIST" ]; then
    printf '%s' "$(printf '%s\n' "${!DECLARED_NEW[@]}" | LC_ALL=C sort | sed 's/.*/"&"/' | paste -sd, - | sed 's/,/, /g')"
  fi
  printf '],\n'
  printf '  "result": "%s",\n' "$RESULT"
  printf '  "findings": ['
  if [ "${#FINDINGS[@]}" -gt 0 ]; then
    printf '%s\n' "${FINDINGS[@]}" \
      | LC_ALL=C sort -t"$(printf '\t')" -k1,1n -k2,2 -k3,3n -k4,4 \
      | awk -F'\t' 'BEGIN { s="" }
          { name = ($1==1?"citations":($1==2?"paths":($1==3?"links":"stats")));
            gsub(/\\/,"\\\\",$4); gsub(/"/,"\\\"",$4);
            gsub(/\\/,"\\\\",$6); gsub(/"/,"\\\"",$6);
            printf "%s\n    { \"check\": \"%s\", \"severity\": \"%s\", \"doc\": \"%s\", \"line\": %d, \"subject\": \"%s\", \"detail\": \"%s\" }", s, name, $5, $2, $3+0, $4, $6;
            s="," }
          END { if (s != "") printf "\n  " }'
  fi
  printf ']\n'
  printf '}'
  printf '\n'
}

OUTPUT=""
if [ "$FORMAT" = "json" ]; then
  OUTPUT="$(render_json)"
else
  OUTPUT="$(render_text)"
fi

if [ "$SELFTEST" -eq 1 ]; then
  EXPECTED="$SCRIPT_DIR/fixtures/expected.txt"
  if [ ! -r "$EXPECTED" ]; then
    printf 'verify-citations: selftest oracle missing: %s\n' "$EXPECTED" >&2
    exit 2
  fi
  # The oracle carries "[IMPL]" where the banner names the implementation, so
  # one expected.txt serves both scripts.
  DIFF_OUT="$(diff -u <(tr -d '\r' < "$EXPECTED" | sed "s/\[IMPL\]/[$IMPL]/") <(printf '%s\n' "$OUTPUT") || true)"
  if [ -z "$DIFF_OUT" ]; then
    printf 'SELFTEST OK - verify-citations %s (contract v%s) [%s]\n' "$SCRIPT_VERSION" "$CONTRACT_VERSION" "$IMPL"
    exit 0
  fi
  printf 'SELFTEST FAILED - output differs from fixtures/expected.txt\n\n'
  printf '%s\n' "$DIFF_OUT"
  exit 1
fi

printf '%s\n' "$OUTPUT"

if [ "$TOTAL_FAIL" -gt 0 ]; then exit 1; fi
if [ "$STRICT" -eq 1 ] && [ "$TOTAL_WARN" -gt 0 ]; then exit 3; fi
exit 0
