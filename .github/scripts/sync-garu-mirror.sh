#!/usr/bin/env bash
#: sync-garu-mirror.sh - update the old garu/Clone repository from cpan-authors/Clone
#:
#: WHY
#:   Clone moved from https://github.com/garu/Clone to
#:   https://github.com/cpan-authors/Clone. The old repository stays up to
#:   date so that tools which still watch it (such as security scanners) see
#:   the current code. It also tells visitors that the project has moved.
#:
#: HOW IT WORKS
#:   garu/master = upstream/master + 1 commit that adds .github/README.md
#:   (the "this repository has moved" banner).
#:   - GitHub shows .github/README.md before the root README.md, so the
#:     banner is the front page of garu/Clone.
#:   - upstream never has .github/README.md, so the rebase never conflicts.
#:   The banner commit lives on a local branch (garu-banner by default).
#:   If that branch is missing, the script makes it again from garu/master.
#:
#: STEPS
#:   1. Stop if the working tree has uncommitted changes.
#:   2. Fetch the upstream and mirror remotes.
#:   3. Rebase the banner branch on upstream/master.
#:   4. Push it to mirror/master with --force-with-lease: the push stops if
#:      someone else changed mirror/master after the fetch in step 2.
#:   5. Check out the branch you started on again.
#:
#: ONE-TIME SETUP
#:   git remote add upstream git@github.com:cpan-authors/Clone.git
#:   git remote add garu     git@github.com:garu/Clone.git
#:   You need push access to garu/Clone.
#:
#: USAGE
#:   .github/scripts/sync-garu-mirror.sh             update garu/master
#:   DRY_RUN=1 .github/scripts/sync-garu-mirror.sh   do everything except the push
#:   .github/scripts/sync-garu-mirror.sh --help      show this help
#:
#: SETTINGS (environment variables, with defaults)
#:   UPSTREAM_REMOTE=upstream    remote for cpan-authors/Clone
#:   MIRROR_REMOTE=garu          remote for garu/Clone
#:   BANNER_BRANCH=garu-banner   local branch that holds the banner commit
#:   DRY_RUN=0                   set to 1 to skip the push
#:
#: TO CHANGE THE BANNER
#:   git checkout garu-banner
#:   edit .github/README.md, then: git commit --amend -a
#:   git checkout master
#:   run this script

set -euo pipefail

# Print the "#:" lines at the top of this file.
usage() {
    sed -n 's/^#: \{0,1\}//p' "$0"
}

UPSTREAM_REMOTE="${UPSTREAM_REMOTE:-upstream}"
MIRROR_REMOTE="${MIRROR_REMOTE:-garu}"
BANNER_BRANCH="${BANNER_BRANCH:-garu-banner}"
DRY_RUN="${DRY_RUN:-0}"

die() {
    echo "error: $*" >&2
    exit 1
}

# All the work is in main(). Bash reads the whole function before it runs it,
# so the script keeps working when the checkout below changes this file on disk.
main() {
    case "${1:-}" in
        -h | --help)
            usage
            return 0
            ;;
        "") ;;
        *)
            usage >&2
            die "unknown argument: $1"
            ;;
    esac

    cd "$(git rev-parse --show-toplevel)"

    if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
        die "the working tree has changes; commit or stash them first"
    fi

    local start_branch
    start_branch="$(git symbolic-ref --quiet --short HEAD)" \
        || die "you are on a detached HEAD; check out a branch first"

    echo "==> Fetching $UPSTREAM_REMOTE and $MIRROR_REMOTE"
    git fetch "$UPSTREAM_REMOTE"
    git fetch "$MIRROR_REMOTE"

    # The push below only goes through if the mirror is still at this commit.
    local mirror_tip
    mirror_tip="$(git rev-parse "$MIRROR_REMOTE/master")"

    if ! git rev-parse --verify --quiet "refs/heads/$BANNER_BRANCH" >/dev/null; then
        echo "==> Creating $BANNER_BRANCH from $MIRROR_REMOTE/master"
        git branch "$BANNER_BRANCH" "$MIRROR_REMOTE/master"
    fi

    echo "==> Rebasing $BANNER_BRANCH on $UPSTREAM_REMOTE/master"
    git rebase "$UPSTREAM_REMOTE/master" "$BANNER_BRANCH"

    echo "==> Commits on $BANNER_BRANCH that are not on $UPSTREAM_REMOTE/master:"
    git log --oneline "$UPSTREAM_REMOTE/master..$BANNER_BRANCH"

    local push_args=(--force-with-lease="master:$mirror_tip")
    if [ "$DRY_RUN" = "1" ]; then
        push_args+=(--dry-run)
        echo "==> DRY_RUN=1: nothing is pushed"
    fi

    echo "==> Pushing $BANNER_BRANCH to $MIRROR_REMOTE/master"
    git push "${push_args[@]}" "$MIRROR_REMOTE" "$BANNER_BRANCH:master"

    echo "==> Going back to $start_branch"
    git checkout --quiet "$start_branch"

    echo "==> Done"
}

main "$@"
