#!/bin/bash
# Codex half of a review pass, run on Thomas's Windows PC from Git Bash
# (docs/pr-validation.md, "Codex depuis le PC de Thomas").
#
# Usage, from the main clone, always with the version of origin/main (never
# the one of the PR under review):
#   git fetch origin +refs/heads/main:refs/remotes/origin/main
#   MSYS_NO_PATHCONV=1 git show origin/main:tool/codex-review.sh | bash -s -- <wt-name> <sha>
# Bootstrap: until this launcher is on main, the PR that brings it runs the
# version of the commit it reviews
# (MSYS_NO_PATHCONV=1 git show <sha>:tool/codex-review.sh | bash -s -- ...),
# as written in docs/decisions/2026-12-08-two-clean-passes.md.
# <sha> is the full id of the commit the pass reads (40 characters); the four
# profiles always run together: a Codex pass is never rebuilt profile by
# profile.
#
# Before: create a new worktree $REVIEW_ROOT\<wt-name> for this pass on the
# commit to review (git -c core.hooksPath=NUL worktree add --detach; one per
# pass, named wt-pr<number>-c<cycle>-p<pass>; the script adds one copy per
# reviewer, <wt-name>-ct, -pc, -cq and -sd), and write the pass instructions to
# $REVIEW_ROOT\<wt-name>-out\consigne.txt. Once per PC: a reference copy of
# the Flutter SDK in $REVIEW_ROOT\flutter-sdk-ref (git clone of the usual SDK,
# then `flutter --version` with it). The reviewers never get that copy.
#
# Code of the PR runs during the pass (flutter test) and can write to the
# Flutter SDK and the pub cache it uses. So each reviewer has its own Flutter
# folders ($REVIEW_ROOT\flutter-sdk-<short>, \pub-cache-<short> and the
# settings folders), and at every pass the script throws them away, copies
# each SDK again from the reference (the first pub cache starts empty, the
# next ones are copies of it) and runs `flutter pub get` in each reviewer's
# worktree, before any reviewer starts: nothing a pass wrote is ever run
# outside the sandbox, and one reviewer never runs what another one wrote.
# Four SDK copies (about 6 GB) take a few minutes per pass; that is the price.
#
# Each profile's instructions are read from the tip of origin/main (never
# the PR under review), copied next to its report and put in the prompt. The
# reviewers run in parallel; each writes <profile>.md in the output folder,
# and timings.csv records start, end, duration, tokens and verdict.
#
# The script stops before running unless the worktree is fresh (no ignored
# or untracked file, so nothing a previous run of the PR code left there)
# and the output folder holds only consigne.txt, and exits non-zero if a profile is
# missing, if the worktree is not on <sha> or not clean, if codex fails, if a
# report has no single final verdict line, or if the worktree changed (HEAD,
# .git link, tracked or untracked files). Files ignored by git (.dart_tool,
# build) are written by flutter test during the pass, as expected: they are
# not compared, and the worktree is thrown away after the pass. A pass
# whose script did not exit 0 does not count.
#
# Sandbox: workspace-write, so that flutter analyze and flutter test can run;
# the reviewers are read-only by instruction, as on Claude. The model is the
# PC's Codex default (~/.codex/config.toml).
#
# Setting (environment, with the default for Thomas's PC):
#   REVIEW_ROOT   folder of the worktrees, outputs and SDK copies  (E:\tmp\review)
set -u
unset MSYS_NO_PATHCONV   # git.exe needs Git Bash to convert /e/... paths
[ "$#" -eq 2 ] || { echo "usage: codex-review.sh <wt-name> <sha>" >&2; exit 1; }
N="$1"; SHA="$(printf '%s' "$2" | tr 'A-F' 'a-f')"
# The full id, never a prefix: a short one could name another commit.
[[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || { echo "<sha> must be the full commit id (40 hex characters)" >&2; exit 1; }
[[ "$N" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "<wt-name> must be a plain folder name" >&2; exit 1; }
BS='\'
REPO="$(git rev-parse --show-toplevel)" || exit 1
REVIEW_ROOT="${REVIEW_ROOT:-E:\\tmp\\review}"
REVIEW_DIR="$(cygpath -u "$REVIEW_ROOT")"
WT="${REVIEW_ROOT}${BS}${N}"
OUT="${REVIEW_ROOT}${BS}${N}-out"
# Flutter folders of one reviewer (its short name): SDK copy, pub cache and
# settings. Each reviewer has its own, so the code of the PR one reviewer
# runs cannot change what another one runs.
FLUTTER_FOLDERS="flutter-sdk pub-cache flutter-appdata flutter-localappdata"
SDK_REF_DIR="$REVIEW_DIR/flutter-sdk-ref"
# git.exe is a Windows program: give it Windows paths. Git Bash converts
# /e/... arguments itself, except under MSYS_NO_PATHCONV, which is set only
# on the `git show origin/main:...` below (else it mangles the "main:" part).
# safe_git gives git the Windows path of each worktree.
cd "$REVIEW_DIR/$N-out" || exit 1
[ -s consigne.txt ] || { echo "consigne.txt missing or empty in $OUT" >&2; exit 1; }
[ -x "$SDK_REF_DIR/bin/flutter" ] || { echo "no reference SDK in $SDK_REF_DIR (see the header)" >&2; exit 1; }
# Explicit destination: origin/main is updated even if the clone's fetch
# refspec does not cover main.
git -C "$REPO" fetch -q origin +refs/heads/main:refs/remotes/origin/main < /dev/null || exit 1

# Git on a folder the reviewers could write to: no hooks, no fsmonitor, and
# the worktree's .git must still point to the main clone. Each function takes
# the worktree's folder name ($N, or the copy of one reviewer).
GIT_COMMON="$(git -C "$REPO" rev-parse --absolute-git-dir)"
safe_git() { local w="$1"; shift; git -c core.fsmonitor=false -c core.hooksPath=NUL -C "$(cygpath -w "$REVIEW_DIR/$w")" "$@"; }
worktree_state() {
  local w="$1"
  [ -f "$REVIEW_DIR/$w/.git" ] && [ "$(tr -d '\r' < "$REVIEW_DIR/$w/.git" | tr '\\' '/')" = "$(printf 'gitdir: %s/worktrees/%s' "$GIT_COMMON" "$w" | tr '\\' '/')" ] \
    || { echo "worktree $w: .git is not the expected link to $REPO" >&2; return 1; }
  [ -z "$(safe_git "$w" status --porcelain)" ] || { echo "worktree $w is not clean" >&2; return 1; }
  safe_git "$w" rev-parse HEAD
}
BEFORE="$(worktree_state "$N")" || exit 1
# Codex reads a project configuration of the folder it runs in, agent files
# included (servers, notify commands it starts itself, outside the sandbox):
# the commit read must not add, change, remove or rename anything under
# .codex/, profiles included, whatever the case of the name (NTFS ignores it:
# .CODEX/config.toml lands in .codex/). Such a PR waits for Thomas's
# decision.
codex_paths() {  # 0: the diff touches .codex or .codex/..., any case; 1: no; 2: git failed
  local names
  names="$(git -C "$REPO" -c core.quotepath=false diff --name-only --no-renames -z "$@" < /dev/null | tr '\0' '\n'; exit "${PIPESTATUS[0]}")" || return 2
  printf '%s\n' "$names" | grep -qiE '^\.codex(/|$)'
}
codex_paths origin/main "$BEFORE"; rc=$?
[ "$rc" -ne 2 ] || { echo "cannot compare $BEFORE with origin/main" >&2; exit 1; }
if [ "$rc" -eq 0 ]; then
  codex_paths "origin/main...$BEFORE"; rc=$?
  [ "$rc" -ne 2 ] || { echo "cannot compare $BEFORE with origin/main" >&2; exit 1; }
  if [ "$rc" -eq 0 ]; then
    echo "the commit read changes .codex/: Codex would load it; this PR waits for Thomas's decision" >&2
  else
    echo "main changed .codex/ since this branch started: update the branch from main, then review its new head" >&2
  fi
  exit 1
fi
# Nothing under .codex/ beyond what main tracks, in every worktree of the
# pass: checked before each reviewer starts and at the end.
codex_dir_clean() {
  [ -z "$(safe_git "$1" status --porcelain --ignored --untracked-files=all -- ':(icase).codex')" ] \
    || { echo "worktree $1: a file appeared under .codex/" >&2; return 1; }
}
codex_dir_clean "$N" || exit 1
[ -z "$(safe_git "$N" status --porcelain --ignored)" ] \
  || { echo "worktree $WT is not fresh (ignored files): create a new worktree and output folder for this pass (wt-pr<n>-c<cycle>-p<pass>, or -r<k> for a rerun)" >&2; exit 1; }
[ "$(ls -A)" = "consigne.txt" ] \
  || { echo "$OUT must hold only consigne.txt: create a new worktree and output folder for this pass (wt-pr<n>-c<cycle>-p<pass>, or -r<k> for a rerun)" >&2; exit 1; }
[ "$BEFORE" = "$SHA" ] || { echo "worktree $WT is on $BEFORE, not on $SHA" >&2; exit 1; }

# One pass at a time on this PC: the review folders have the same names in
# every pass and every thread, and each pass throws away those of the last.
# Taken before anything is written in the output folder. If the script stops
# while reviewers still run, the lock stays: they still use the copies.
LOCK="$REVIEW_DIR/.codex-review.lock"
mkdir "$LOCK" 2>/dev/null || { echo "another Codex pass holds $REVIEW_ROOT\.codex-review.lock: wait for it (remove the folder only if no pass runs)" >&2; exit 1; }
trap 'if [ -z "$(jobs -pr)" ]; then rm -rf "$LOCK"; else echo "reviewers still running: lock $REVIEW_ROOT\.codex-review.lock kept, remove it once they end" >&2; fi' EXIT

PROFILES="pr-correctness-tests-reviewer pr-product-contract-reviewer pr-code-quality-reviewer pr-security-delivery-reviewer"
# Each reviewer reads its own copy of the commit, $N-<short>: the code of the
# PR that one reviewer runs can write only there, never in the folder another
# reviewer's Codex starts in (its .codex/, AGENTS.md...). $N itself runs nothing.
short() { case "$1" in pr-correctness-tests-reviewer) echo ct ;; pr-product-contract-reviewer) echo pc ;;
  pr-code-quality-reviewer) echo cq ;; pr-security-delivery-reviewer) echo sd ;; esac; }
for p in $PROFILES; do
  [ ! -e "$REVIEW_DIR/$N-$(short "$p")" ] \
    || { echo "$REVIEW_ROOT${BS}$N-$(short "$p") already exists: create a new worktree and output folder for this pass" >&2; exit 1; }
done
for p in $PROFILES; do
  mkdir -p "$p"
  # The profile of the tip of origin/main, never the one of the PR.
  MSYS_NO_PATHCONV=1 git -C "$REPO" show "origin/main:.codex/agents/$p.toml" > "$p/profile.toml" && [ -s "$p/profile.toml" ] \
    || { echo "$p: no profile on origin/main" >&2; exit 1; }
done

# Fresh Flutter copies for this pass, then the packages of the commit read.
for p in $PROFILES; do
  w="$N-$(short "$p")"
  git -C "$REPO" -c core.hooksPath=NUL worktree add -q --detach "$(cygpath -w "$REVIEW_DIR/$w")" "$SHA" < /dev/null \
    || { echo "cannot create the worktree $w" >&2; exit 1; }
  [ "$(worktree_state "$w")" = "$SHA" ] && [ -z "$(safe_git "$w" status --porcelain --ignored)" ] \
    || { echo "worktree $w is not a fresh copy of $SHA" >&2; exit 1; }
done
echo "Refreshing the review SDKs and pub caches..."
for d in $FLUTTER_FOLDERS; do
  rm -rf "${REVIEW_DIR:?}/$d" || { echo "cannot remove $REVIEW_ROOT${BS}$d" >&2; exit 1; }  # shared copies of older passes
  for p in $PROFILES; do
    rm -rf "${REVIEW_DIR:?}/$d-$(short "$p")" || { echo "cannot remove $REVIEW_ROOT${BS}$d-$(short "$p")" >&2; exit 1; }
  done
done
# Same Flutter settings as the reviewers: review folders, no analytics.
# No credential prompt or helper, no SSH key, https only: a dependency the PR
# adds is fetched anonymously. The first reviewer's cache is copied to the
# next ones, so packages are downloaded once.
prev=""
for p in $PROFILES; do
  s="$(short "$p")"; w="$N-$s"
  cp -a "$SDK_REF_DIR" "$REVIEW_DIR/flutter-sdk-$s" || exit 1
  if [ -n "$prev" ]; then cp -a "$REVIEW_DIR/pub-cache-$prev" "$REVIEW_DIR/pub-cache-$s" || exit 1
  else mkdir -p "$REVIEW_DIR/pub-cache-$s"; fi
  mkdir -p "$REVIEW_DIR/flutter-appdata-$s" "$REVIEW_DIR/flutter-localappdata-$s"
  ( cd "$REVIEW_DIR/$w" && PUB_CACHE="${REVIEW_ROOT}${BS}pub-cache-$s" APPDATA="${REVIEW_ROOT}${BS}flutter-appdata-$s" \
      LOCALAPPDATA="${REVIEW_ROOT}${BS}flutter-localappdata-$s" \
      FLUTTER_SUPPRESS_ANALYTICS=true GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never \
      GIT_ALLOW_PROTOCOL=https GIT_SSH_COMMAND="ssh -o BatchMode=yes -o IdentitiesOnly=yes -o IdentityFile=none" \
      GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=credential.helper GIT_CONFIG_VALUE_0="" "$REVIEW_DIR/flutter-sdk-$s/bin/flutter" pub get < /dev/null ) > "pub-get-$w.log" 2>&1 \
    || { echo "flutter pub get failed in $w (see pub-get-$w.log)" >&2; exit 1; }
  [ "$(worktree_state "$w")" = "$BEFORE" ] || { echo "flutter pub get changed the worktree $w" >&2; exit 1; }
  prev="$s"
done
echo "Codex pass on $BEFORE"

# Lets flutter run in the Codex sandbox (tried on 8 December 2026): write
# access to the SDK and the pub cache copies, git trusts the SDK repository,
# APPDATA and LOCALAPPDATA moved to allowed folders, no network pub get.
fwd() { printf '%s' "$1" | tr '\\' '/'; }
flutter_dirs() {  # --add-dir of one reviewer's Flutter folders
  local d; for d in $FLUTTER_FOLDERS; do printf '%s\n' --add-dir "${REVIEW_ROOT}${BS}$d-$1"; done
}
flutter_env() {
  local r="${REVIEW_ROOT}${BS}"
  printf 'shell_environment_policy.set={GIT_CONFIG_COUNT="1",GIT_CONFIG_KEY_0="safe.directory",GIT_CONFIG_VALUE_0="%s",APPDATA="%s",LOCALAPPDATA="%s",PUB_CACHE="%s",FLUTTER_SUPPRESS_ANALYTICS="true"}' \
    "$(fwd "${r}flutter-sdk-$1")" "$(fwd "${r}flutter-appdata-$1")" "$(fwd "${r}flutter-localappdata-$1")" "$(fwd "${r}pub-cache-$1")"
}
echo "relecteur,debut,fin,duree_s,tokens,verdict" > timings.csv

# One line "Verdict final : PROPRE" or "Verdict final : BLOQUÉ" (bold allowed),
# and no other verdict line in the report.
VERDICT_LINE='^[*_ ]*Verdict final[*_ ]*:[*_ ]*(PROPRE|BLOQUÉ)[*_ ]*$'
run_one() {
  p="$1"
  { echo "Ton profil, copié depuis origin/main (il prime sur la version du dossier relu) :"
    echo; cat "$p/profile.toml"
    echo; echo "Ton dossier de sortie (tests jetables uniquement ici) : ${OUT}${BS}${p}${BS}"
    echo; cat consigne.txt
    echo; echo "Règles du dépôt : le AGENTS.md du dossier relu n'est pas chargé ; lis celui de origin/main avec 'git show origin/main:AGENTS.md' (et les fichiers qu'il cite, sur origin/main)."
    echo; echo "Flutter : le réseau est coupé et les paquets sont déjà installés ; lance toujours 'flutter test --no-pub ...' et 'flutter analyze --no-pub'."
    echo; echo "Interdit : arrêter, tuer ou suspendre un processus (Stop-Process, taskkill, kill...), même bloqué ; lancer tool/test_codex_review.py (la CI le lance). Si une commande bloque, abandonne-la et note-le dans les limites."
  } > "prompt-$p.txt"
  log="log-$p-$(date +%H%M%S).txt"
  t0=$(date +%s); d0=$(date +%H:%M:%S)
  local s dirs; s="$(short "$p")"; mapfile -t dirs < <(flutter_dirs "$s")
  # The folder read is untrusted: no project .codex/ layer, no AGENTS.md and
  # no skill catalogue from it; the prompt points to AGENTS.md of origin/main.
  codex exec -C "${REVIEW_ROOT}${BS}$N-$s" -s workspace-write -c sandbox_workspace_write.network_access=false \
    -c "projects.\"$(fwd "${REVIEW_ROOT}${BS}$N-$s")\".trust_level=\"untrusted\"" -c project_doc_max_bytes=0 -c skills.include_instructions=false \
    --add-dir "${OUT}${BS}${p}" "${dirs[@]}" -c "$(flutter_env "$s")" --ephemeral --color never -o "$p.md" - < "prompt-$p.txt" > "$log" 2>&1
  rc=$?
  t1=$(date +%s)
  tok=$(grep -A1 "tokens used" "$log" | tail -1 | tr -d ' ,\r')
  verdicts=$(tr -d '\r' < "$p.md" 2>/dev/null | grep -iE '^[*_ ]*Verdict final')
  v=$(printf '%s\n' "$verdicts" | grep -oE "PROPRE|BLOQUÉ" | tail -1)
  echo "$p,$d0,$(date +%H:%M:%S),$((t1-t0)),$tok,$v" >> timings.csv
  [ "$rc" -eq 0 ] || { echo "$p: codex exited with $rc (see $log)" >&2; return 1; }
  [ -n "$verdicts" ] && [ "$(printf '%s\n' "$verdicts" | wc -l)" -eq 1 ] \
    && printf '%s\n' "$verdicts" | grep -qE "$VERDICT_LINE" \
    || { echo "$p: $p.md needs exactly one line 'Verdict final : PROPRE' or 'Verdict final : BLOQUÉ'" >&2; return 1; }
}

pids=()
failed=0
for p in $PROFILES; do
  w="$N-$(short "$p")"
  [ "$(worktree_state "$w")" = "$BEFORE" ] && codex_dir_clean "$w" || { failed=1; break; }
  run_one "$p" & pids+=("$!"); sleep "${CODEX_LAUNCH_GAP:-5}"
done
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
for w in "$N" $(for p in $PROFILES; do echo "$N-$(short "$p")"; done); do
  [ -e "$REVIEW_DIR/$w" ] || { echo "worktree $w disappeared during the pass" >&2; failed=1; continue; }
  AFTER="$(worktree_state "$w")" || { failed=1; continue; }
  codex_dir_clean "$w" || failed=1
  [ "$AFTER" = "$BEFORE" ] || { echo "the worktree $w moved during the pass ($BEFORE -> $AFTER)" >&2; failed=1; }
done
cat timings.csv
[ "$failed" -eq 0 ] || { echo "PASS NOT VALID: at least one Codex reviewer failed" >&2; exit 1; }
echo "Codex pass OK: 4 reports on $BEFORE in $OUT"
