#!/bin/bash
#
# git-up.sh - update oscam-smod from oscam-master (via the oscam-emu mirror)
#
# Replaces svn-up.sh: oscam is no longer maintained in SVN (oscam-trunk) but in
# git (oscam-master, https://git.streamboard.info/common/oscam). The emulator is
# maintained on top of it by https://github.com/oscam-mirror/oscam-emu, so we
# merge that.
#
# Usage: scripts/git-up.sh [--master-only] [target-commit]
#   --master-only  merge plain oscam-master instead of the oscam-emu mirror
#                  (the former name --trunk-only still works)
#   target-commit  merge up to this commit/tag (default: latest)
#
# On branches whose name contains "family-cak7" the Nagra CAK7 files are kept
# as they are (family forum patch); oscam-master changes to them are skipped and
# listed.
# On any other conflict the script stops; resolve, "git add", "git commit".

set -e
cd "$(git rev-parse --show-toplevel)"

OSCAM_URL="https://git.streamboard.info/common/oscam.git"
EMU_URL="https://github.com/oscam-mirror/oscam-emu.git"
CAK7_FILES="reader-nagracak7.c reader-nagra-common.c reader-nagra-common.h reader-nagra.c csctapi/icc_async.c"

SOURCE=emu
if [ "$1" = "--master-only" ] || [ "$1" = "--trunk-only" ]; then SOURCE=oscam-master; shift; fi

# the remote was called "trunk" before
if git remote get-url trunk >/dev/null 2>&1 && ! git remote get-url oscam-master >/dev/null 2>&1; then
	git remote rename trunk oscam-master
fi
git remote get-url oscam-master >/dev/null 2>&1 || git remote add oscam-master "$OSCAM_URL"
git remote get-url emu   >/dev/null 2>&1 || git remote add emu "$EMU_URL"

if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
	echo "Working tree not clean - commit or stash first." >&2
	exit 1
fi

echo "Fetching oscam-master ..."
git fetch --quiet --tags oscam-master master
if [ "$SOURCE" = "emu" ]; then
	echo "Fetching oscam-emu mirror ..."
	git fetch --quiet --no-tags emu master
fi

TARGET=${1:-$SOURCE/master}
if git merge-base --is-ancestor "$TARGET" HEAD; then
	echo "Already up to date ($(git rev-parse --short "$TARGET"))."
	exit 0
fi

# oscam-master revision of the target: CS_VERSION in globals.h ends with the revision
REV=$(git show "$TARGET:globals.h" | sed -n 's/^#define CS_VERSION[[:space:]]*"[^"]*-\([0-9]*\)".*/\1/p' | head -1)
echo "Merging $SOURCE $(git rev-parse --short "$TARGET") (oscam-master r${REV:-?}) ..."

BRANCH=$(git branch --show-current)
if git merge --no-ff --no-commit "$TARGET" -m "[oscam-master] Sync with r${REV:-?}"; then
	:
fi

if [[ "$BRANCH" == *family-cak7* ]]; then
	for f in $CAK7_FILES; do
		if ! git diff --quiet HEAD -- "$f" 2>/dev/null || git ls-files -u -- "$f" | grep -q .; then
			git checkout HEAD -- "$f"
			git add -- "$f"
			echo "  kept family CAK7 version of $f (oscam-master changes skipped)"
		fi
	done
fi

if git ls-files -u | grep -q .; then
	echo
	echo "Conflicts - resolve these files, then 'git add' them and 'git commit':"
	git diff --name-only --diff-filter=U | sed 's/^/  /'
	exit 2
fi

git commit --no-edit
echo "Done: now at oscam-master r${REV:-?}."
echo "patches-ahead/ still belongs to the old state: see patches-ahead/README.md (scripts/patches.sh rebase)."
