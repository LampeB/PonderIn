#!/bin/bash
# Codex half of a review pass, run on Thomas's Windows PC from Git Bash
# (docs/pr-validation.md, "Codex depuis le PC de Thomas").
#
# Usage, from the main clone, always with the version of origin/main (never
# the one of the PR under review):
#   git fetch origin main
#   MSYS_NO_PATHCONV=1 git show origin/main:tool/codex-review.sh | bash -s -- <wt-name> <sha>
# <sha> is the commit the pass reads (7 characters at least); the four
# profiles always run together: a Codex pass is never rebuilt profile by
# profile.
#
# Before: create the worktree $REVIEW_ROOT\<wt-name> on the commit to review
# (git worktree add --detach), run `flutter pub get` in it once with the
# review SDK and pub cache below (outside the sandbox), and write the pass
# instructions to $REVIEW_ROOT\<wt-name>-out\consigne.txt.
#
# Each profile's instructions are read from origin/main (the base, never the
# PR under review), copied next to its report and put in the prompt. The
# reviewers run in parallel; each writes <profile>.md in the output folder,
# and timings.csv records start, end, duration, tokens and verdict.
#
# The script stops before running if a report of the pass is already there
# (move the previous pass away first), and exits non-zero if a profile is
# missing, if the worktree is not on <sha>, if codex fails, if a report has
# no final verdict, or if the worktree or the review SDK changed. A pass whose
# script did not exit 0 does not count.
#
# Sandbox: workspace-write, so that flutter analyze and flutter test can run;
# the reviewers are read-only by instruction, as on Claude. The model is the
# PC's Codex default (~/.codex/config.toml). The reviewers can write to the
# Flutter SDK and the pub cache they use, and code of the PR runs there
# (flutter test): both are copies kept for the review, never the SDK and the
# cache Thomas uses, and the SDK copy must stay a clean git checkout.
#
# Settings (environment, with defaults for Thomas's PC):
#   REVIEW_ROOT   folder of the worktrees and outputs  (E:\tmp\review)
#   FLUTTER_SDK   review copy of the Flutter SDK       ($REVIEW_ROOT\flutter-sdk)
#   PUB_CACHE_DIR review pub cache                     ($REVIEW_ROOT\pub-cache)
set -u
export MSYS_NO_PATHCONV=1   # keeps "origin/main:.codex/..." intact in Git Bash
[ "$#" -eq 2 ] || { echo "usage: codex-review.sh <wt-name> <sha>" >&2; exit 1; }
N="$1"; SHA="$(printf '%s' "$2" | tr 'A-F' 'a-f')"
[[ "$SHA" =~ ^[0-9a-f]{7,40}$ ]] || { echo "<sha> must be a commit id (7 to 40 hex characters)" >&2; exit 1; }
BS='\'
REPO="$(git rev-parse --show-toplevel)" || exit 1
REVIEW_ROOT="${REVIEW_ROOT:-E:\\tmp\\review}"
FLUTTER_SDK="${FLUTTER_SDK:-${REVIEW_ROOT}\\flutter-sdk}"
PUB_CACHE_DIR="${PUB_CACHE_DIR:-${REVIEW_ROOT}\\pub-cache}"
REVIEW_DIR="$(cygpath -u "$REVIEW_ROOT")"
SDK_DIR="$(cygpath -u "$FLUTTER_SDK")"
WT="${REVIEW_ROOT}${BS}${N}"
OUT="${REVIEW_ROOT}${BS}${N}-out"
cd "$REVIEW_DIR/$N-out" || exit 1
[ -s consigne.txt ] || { echo "consigne.txt missing or empty in $OUT" >&2; exit 1; }
git -C "$REPO" fetch -q origin main || exit 1
# State that must not change during the pass: the commit read, a clean
# worktree, and the review SDK checkout.
state() {
  local head sdk
  head="$(git -C "$REVIEW_DIR/$N" rev-parse HEAD)" || return 1
  sdk="$(git -C "$SDK_DIR" rev-parse HEAD)" || return 1
  [ -z "$(git -C "$REVIEW_DIR/$N" status --porcelain)" ] || { echo "worktree $WT is not clean" >&2; return 1; }
  [ -z "$(git -C "$SDK_DIR" status --porcelain)" ] || { echo "review SDK $FLUTTER_SDK is not a clean checkout" >&2; return 1; }
  echo "$head $sdk"
}
BEFORE="$(state)" || exit 1
case "${BEFORE%% *}" in
  "$SHA"*) ;;
  *) echo "worktree $WT is on ${BEFORE%% *}, not on $SHA" >&2; exit 1 ;;
esac
echo "Codex pass on ${BEFORE%% *}"

# Lets flutter run in the Codex sandbox (tried on 8 December 2026): write
# access to the SDK and the pub cache, git trusts the SDK repository, APPDATA
# and LOCALAPPDATA moved to allowed folders, no network pub get.
APPDATA_DIR="${REVIEW_ROOT}${BS}flutter-appdata"
LOCALAPPDATA_DIR="${REVIEW_ROOT}${BS}flutter-localappdata"
mkdir -p "$(cygpath -u "$APPDATA_DIR")" "$(cygpath -u "$LOCALAPPDATA_DIR")"
FLUTTER_DIRS=(--add-dir "$FLUTTER_SDK" --add-dir "$PUB_CACHE_DIR" --add-dir "$APPDATA_DIR" --add-dir "$LOCALAPPDATA_DIR")
fwd() { printf '%s' "$1" | tr '\\' '/'; }
FLUTTER_ENV="shell_environment_policy.set={GIT_CONFIG_COUNT=\"1\",GIT_CONFIG_KEY_0=\"safe.directory\",GIT_CONFIG_VALUE_0=\"$(fwd "$FLUTTER_SDK")\",APPDATA=\"$(fwd "$APPDATA_DIR")\",LOCALAPPDATA=\"$(fwd "$LOCALAPPDATA_DIR")\",PUB_CACHE=\"$(fwd "$PUB_CACHE_DIR")\",FLUTTER_SUPPRESS_ANALYTICS=\"true\"}"

PROFILES="pr-correctness-tests-reviewer pr-product-contract-reviewer pr-code-quality-reviewer pr-security-delivery-reviewer"
for p in $PROFILES; do
  [ ! -e "$p.md" ] || { echo "$p.md already exists: move the previous pass out of $OUT first" >&2; exit 1; }
  mkdir -p "$p"
  # The profile of the base, never the one of the PR.
  git -C "$REPO" show "origin/main:.codex/agents/$p.toml" > "$p/profile.toml" && [ -s "$p/profile.toml" ] \
    || { echo "$p: no profile on origin/main" >&2; exit 1; }
done
[ -f timings.csv ] || echo "relecteur,debut,fin,duree_s,tokens,verdict" > timings.csv

run_one() {
  p="$1"
  { echo "Ton profil, copié depuis origin/main (il prime sur la version du dossier relu) :"
    echo; cat "$p/profile.toml"
    echo; echo "Ton dossier de sortie (tests jetables uniquement ici) : ${OUT}${BS}${p}${BS}"
    echo; cat consigne.txt
    echo; echo "Flutter : le réseau est coupé et les paquets sont déjà installés ; lance toujours 'flutter test --no-pub ...' et 'flutter analyze --no-pub'."
  } > "prompt-$p.txt"
  log="log-$p-$(date +%H%M%S).txt"
  t0=$(date +%s); d0=$(date +%H:%M:%S)
  codex exec -C "$WT" -s workspace-write --add-dir "${OUT}${BS}${p}" "${FLUTTER_DIRS[@]}" -c "$FLUTTER_ENV" --ephemeral --color never -o "$p.md" - < "prompt-$p.txt" > "$log" 2>&1
  rc=$?
  t1=$(date +%s)
  tok=$(grep -A1 "tokens used" "$log" | tail -1 | tr -d ' ,\r')
  v=$(grep -oE "PROPRE|BLOQUÉ|BLOQUE" "$p.md" 2>/dev/null | tail -1)
  echo "$p,$d0,$(date +%H:%M:%S),$((t1-t0)),$tok,$v" >> timings.csv
  [ "$rc" -eq 0 ] || { echo "$p: codex exited with $rc (see $log)" >&2; return 1; }
  grep -qE '^[*_ ]*Verdict final[*_ ]*:[*_ ]*(PROPRE|BLOQUÉ|BLOQUE)' "$p.md" 2>/dev/null \
    || { echo "$p: no line 'Verdict final : PROPRE|BLOQUÉ' in $p.md" >&2; return 1; }
}

pids=()
for p in $PROFILES; do run_one "$p" & pids+=("$!"); sleep 5; done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
AFTER="$(state)" || failed=1
if [ "$failed" -eq 0 ] && [ "$AFTER" != "$BEFORE" ]; then
  echo "the worktree or the review SDK moved during the pass ($BEFORE -> $AFTER)" >&2
  failed=1
fi
cat timings.csv
[ "$failed" -eq 0 ] || { echo "PASS NOT VALID: at least one Codex reviewer failed" >&2; exit 1; }
echo "Codex pass OK: 4 reports on ${BEFORE%% *} in $OUT"
