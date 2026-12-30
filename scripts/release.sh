#!/usr/bin/env bash
# Sets the package version in Cargo.toml and Cargo.lock, commits it and creates the tag v<version>.
# If the current commit already sets that version, only the tag is created.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: scripts/release.sh [--push] [--force] <version>

  <version>  new version as X.Y.Z, without a leading "v", e.g. 0.2.0
  --push     push main (including any other unpushed commits) and the tag to
             origin, which makes CI publish the release
  --force    tag the current commit even if it is not the one that set the
             version, moving the tag if it already exists locally; a tag that
             is already on origin is always refused
USAGE
}

die() {
  echo "error: $*" >&2
  exit 1
}

SEMVER='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

# Reads a Cargo.toml from stdin. Keep in sync with the version check in .github/workflows/build.yml.
manifest_version() {
  sed -n 's/^version = "\(.*\)"/\1/p' | head -1
}

# Reads a Cargo.lock from stdin.
lock_version() {
  sed -n '/^name = "zmk-battery-applet"$/{n;s/^version = "\(.*\)"/\1/p;}'
}

# Succeeds if version $1 is lower than version $2.
is_lower() {
  local a b i
  IFS=. read -r -a a <<<"$1"
  IFS=. read -r -a b <<<"$2"
  for i in 0 1 2; do
    if ((a[i] != b[i])); then
      ((a[i] < b[i]))
      return
    fi
  done
  return 1
}

# Succeeds if HEAD changed the version to $VERSION, in Cargo.toml or in a separate lockfile commit.
head_sets_version() {
  local toml lock
  toml="$(git show HEAD^:Cargo.toml 2>/dev/null | manifest_version)" || return 1
  lock="$(git show HEAD^:Cargo.lock 2>/dev/null | lock_version)" || return 1
  [[ "$toml" != "$VERSION" || "$lock" != "$VERSION" ]]
}

# Safe because the script only starts with a clean tree.
undo_bump() {
  echo "error: release failed, restoring Cargo.toml and Cargo.lock" >&2
  git restore --staged --worktree Cargo.toml Cargo.lock ||
    echo "error: could not restore them; run: git restore --staged --worktree Cargo.toml Cargo.lock" >&2
}

PUSH=false
FORCE=false
VERSION=""
for arg in "$@"; do
  case "$arg" in
    --push) PUSH=true ;;
    --force) FORCE=true ;;
    -h | --help) usage; exit 0 ;;
    -*) usage >&2; die "unknown option $arg" ;;
    *)
      [[ -z "$VERSION" ]] || die "more than one version given"
      VERSION="$arg"
      ;;
  esac
done
[[ -n "$VERSION" ]] || { usage >&2; exit 1; }
[[ "$VERSION" =~ $SEMVER ]] || die "version must look like 1.2.3, got '$VERSION'"

cd "$(dirname "$0")/.."
TAG="v$VERSION"

[[ "$(git branch --show-current)" == main ]] || die "releases are made from main"
# Assigned separately so that a failing git status stops the script.
CHANGES="$(git status --porcelain --untracked-files=no)"
[[ -z "$CHANGES" ]] || die "there are uncommitted changes"

CURRENT="$(manifest_version < Cargo.toml)"
[[ "$CURRENT" =~ $SEMVER ]] || die "could not read an X.Y.Z version from Cargo.toml, got '$CURRENT'"
if is_lower "$VERSION" "$CURRENT"; then
  die "$VERSION is lower than the current version $CURRENT"
fi

# ls-remote exits with 0 if the tag exists and 2 if it does not; anything else is a failure.
status=0
git ls-remote --exit-code origin "refs/tags/$TAG" >/dev/null || status=$?
case "$status" in
  0) die "$TAG already exists on origin" ;;
  2) ;;
  *) die "could not check origin for $TAG" ;;
esac

git fetch --quiet --no-tags origin main || die "could not fetch main from origin"
git merge-base --is-ancestor FETCH_HEAD HEAD ||
  die "main does not contain all commits of origin/main; run git pull --rebase first"

HEAD_COMMIT="$(git rev-parse HEAD)"
OLD_TAG="$(git rev-parse --quiet --verify "refs/tags/$TAG^{commit}" || true)"

if [[ "$FORCE" == false ]]; then
  if [[ -n "$OLD_TAG" ]]; then
    # Fine if the tag already marks this release, e.g. when pushing in a second step.
    [[ "$OLD_TAG" == "$HEAD_COMMIT" && "$CURRENT" == "$VERSION" ]] ||
      die "$TAG already exists locally but does not mark this release; use --force to move it"
  elif [[ "$CURRENT" == "$VERSION" ]]; then
    head_sets_version ||
      die "the version is already $VERSION, but was not set by the current commit; use --force to tag it anyway"
  fi
fi

if [[ "$CURRENT" != "$VERSION" ]]; then
  trap undo_bump EXIT
  # Not sed -i, whose syntax differs between Linux and macOS.
  MANIFEST="$(sed "s/^version = \"$CURRENT\"/version = \"$VERSION\"/" Cargo.toml)"
  printf '%s\n' "$MANIFEST" > Cargo.toml
  # Only touches the entry of this package, not the dependencies.
  cargo update --workspace
fi

# CI builds with --locked, so an outdated lockfile would break the release.
cargo metadata --locked --format-version 1 >/dev/null ||
  die "Cargo.lock does not match Cargo.toml; run cargo update --workspace and commit the result"

if [[ "$CURRENT" != "$VERSION" ]]; then
  git commit --quiet -m "release $TAG" -- Cargo.toml Cargo.lock
  trap - EXIT
  echo "Updated version $CURRENT -> $VERSION"
  HEAD_COMMIT="$(git rev-parse HEAD)"
fi

if [[ "$OLD_TAG" != "$HEAD_COMMIT" ]]; then
  # --no-sign keeps the tag lightweight even with tag.gpgSign, which would ask for a message.
  git tag --force --no-sign "$TAG" ||
    die "the version is committed, but $TAG was not created; fix the problem and run the same command again"
fi
echo "$TAG is at $(git log -1 --format='%h %s')"

if [[ "$PUSH" == true ]]; then
  # Atomic, so the tag is not pushed if main is rejected.
  git push --atomic origin refs/heads/main "refs/tags/$TAG" ||
    die "push failed; the commit and $TAG only exist locally. Run the same command again," \
      "with --force if you had to rebase or merge main"
else
  echo "Not pushed. To publish, run: scripts/release.sh --push $VERSION"
fi
