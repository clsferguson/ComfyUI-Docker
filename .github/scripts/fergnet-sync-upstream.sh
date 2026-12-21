#!/usr/bin/env bash
set -euo pipefail
: "${SYNC_COMMIT:?Missing verified upstream commit}"
: "${PUSH_TOKEN:?Missing CR_PAT}"
[[ "$SYNC_COMMIT" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid upstream revision" >&2; exit 1; }
# Fast-forward the starting point to the current trusted branch (including after a failed primary build).
git fetch origin master
git checkout -B master origin/master
base=$(git rev-parse HEAD)
git remote add upstream https://github.com/comfyanonymous/ComfyUI.git 2>/dev/null || git remote set-url upstream https://github.com/comfyanonymous/ComfyUI.git
git fetch upstream master
git merge-base --is-ancestor "$SYNC_COMMIT" upstream/master || { echo "Verified upstream commit no longer on upstream/master" >&2; exit 1; }
if ! git merge --no-commit --no-ff "$SYNC_COMMIT" --allow-unrelated-histories; then
  git rev-parse -q --verify MERGE_HEAD >/dev/null || exit 1
fi
if git rev-parse -q --verify MERGE_HEAD >/dev/null; then
  # Restore the complete local CI tree, Dockerfile, and README, even when upstream added or deleted files.
  # Explicitly remove unmerged index entries before restoring the trusted tree.
  git rm -r -f --ignore-unmatch -- .github Dockerfile README.md
  git checkout "$base" -- .github Dockerfile README.md
  if [[ -n "$(git diff --name-only --diff-filter=U)" ]]; then
    echo "Upstream merge conflicts require manual review; aborting without pushing." >&2
    git merge --abort
    exit 1
  fi
  git diff --cached --quiet "$base" -- .github Dockerfile README.md
  git commit -m "Merge verified upstream revision, preserve local CI and Dockerfile"
fi
# Do not persist credentials in the checkout's git config or remote URL.
auth=$(printf 'x-access-token:%s' "$PUSH_TOKEN" | base64 -w0)
echo "::add-mask::$auth"
git -c "http.https://github.com/.extraheader=AUTHORIZATION: basic $auth" push origin HEAD:master
