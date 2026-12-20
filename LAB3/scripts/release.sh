#!/usr/bin/env bash
# Release the smokeping-probe module and point infra/ at the new tag.
#
#   1. Checks that main is clean and pushed (the workflow releases origin/main,
#      so unpushed commits would silently not be in the release).
#   2. Computes the next version like the workflow does and checks that
#      CHANGELOG.md has a section for it.
#   3. Starts the lab3-release workflow (CI -> tag -> GitHub release), waits
#      for it and fails if it fails.
#   4. Bumps ?ref= in both module calls in infra/main.tf (and the README
#      example) to the new tag, then runs terraform init + validate.
#
# It does not commit, push or deploy: it prints those commands so you can
# read the diff and the plan first.
#
# Usage: ./scripts/release.sh patch|minor|major
set -euo pipefail

bump="${1:-}"
case "$bump" in
  patch | minor | major) ;;
  *) echo "usage: $0 patch|minor|major" >&2; exit 1 ;;
esac

cd "$(dirname "$0")/.."
changelog=modules/smokeping-probe/CHANGELOG.md

step() { echo; echo "== $* =="; }
die() { echo "error: $*" >&2; exit 1; }

step "check git"
[[ "$(git branch --show-current)" == main ]] || die "not on main"
[[ -z "$(git status --porcelain)" ]] || die "uncommitted changes: commit and push them first"
git fetch --quiet --tags origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] ||
  die "main and origin/main differ: git pull / git push first"
echo "main is clean and pushed at $(git rev-parse --short HEAD)"

step "compute version"
latest="$(git tag -l 'lab3-v*' --sort=-v:refname | head -n1)"
current="${latest#lab3-v}"
IFS=. read -r major minor patch <<<"${current:-0.0.0}"
case "$bump" in
  major) major=$((major + 1)); minor=0; patch=0 ;;
  minor) minor=$((minor + 1)); patch=0 ;;
  patch) patch=$((patch + 1)) ;;
esac
version="${major}.${minor}.${patch}"
tag="lab3-v${version}"
echo "${latest:-none} -> ${tag} (${bump})"

grep -qF "## [${version}]" "$changelog" ||
  die "no '## [${version}] - YYYY-MM-DD' section in $changelog: add it, commit, push, rerun"

step "run lab3-release workflow"
# Run ids only go up, so the new run is the one with an id above the last one.
last_id="$(gh run list --workflow lab3-release.yml --limit 1 \
  --json databaseId --jq '.[0].databaseId // 0')"
gh workflow run lab3-release.yml --ref main -f bump="$bump"

run_id=""
for _ in $(seq 30); do
  run_id="$(gh run list --workflow lab3-release.yml --event workflow_dispatch --limit 5 \
    --json databaseId \
    --jq "[.[] | select(.databaseId > ${last_id:-0})][0].databaseId // empty")"
  [[ -n "$run_id" ]] && break
  sleep 2
done
[[ -n "$run_id" ]] || die "workflow run not found; check: gh run list --workflow lab3-release.yml"

gh run watch "$run_id" --exit-status --interval 10 ||
  die "release failed: gh run view $run_id --log-failed"

git fetch --quiet --tags origin
git rev-parse -q --verify "refs/tags/${tag}" >/dev/null || die "tag ${tag} not found after the release"
echo "released ${tag}: $(gh release view "$tag" --json url --jq .url)"

step "point infra/ at ${tag}"
perl -pi -e "s/ref=lab3-v[0-9]+\.[0-9]+\.[0-9]+\"/ref=${tag}\"/g" infra/main.tf README.md
[[ "$(grep -c "ref=${tag}\"" infra/main.tf)" == 2 ]] || die "expected 2 module refs in infra/main.tf"
# Plain init downloads the new module tag but keeps the locked AWS provider.
terraform -chdir=infra init -input=false >/dev/null
terraform -chdir=infra validate

cat <<EOF

Released ${tag} and bumped infra/. Next:

  git diff
  git commit -am "Deploy ${tag} to infra" && git push
  ./scripts/deploy.sh

git diff should show both module refs at ${tag}. Read the plan before typing yes.
EOF
