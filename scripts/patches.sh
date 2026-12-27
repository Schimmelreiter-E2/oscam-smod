#!/bin/bash
#
# The patch series in patches-ahead/: oscam-master + all patches = oscam-smod.
#
#   scripts/patches.sh check             apply the series to its base and compare the result
#                                        with HEAD (everything except patches-ahead/ itself)
#   scripts/patches.sh worktree N DIR    put the base with the first N patches into DIR
#   scripts/patches.sh import            make the branch patches-work: the base with one
#                                        commit for every patch
#   scripts/patches.sh export [BASE]     write the series from the commits of patches-work
#                                        (BASE: the commit of oscam-master the branch starts
#                                        at, needed after a rebase)
#   scripts/patches.sh fold NAME         put what the series lacks compared with HEAD into
#                                        the patch NAME (the file name without number and
#                                        ".patch")
#   scripts/patches.sh rebase NEWBASE    move the series to another commit of oscam-master
#
# See patches-ahead/README.md for how the series is kept up to date.

set -e
cd "$(git rev-parse --show-toplevel)"

DIR=patches-ahead
WORK=patches-work

die() { echo "patches.sh: $*" >&2; exit 1; }

base() {
	[ -f $DIR/BASE ] || die "$DIR/BASE is missing"
	local b
	b=$(head -n 1 $DIR/BASE | cut -d' ' -f1)
	git cat-file -e "$b^{commit}" 2>/dev/null || die "the base $b is not in this repository (a shallow clone? fetch the full history)"
	echo "$b"
}

series() { ls $DIR/[0-9][0-9][0-9][0-9]-*.patch; }

# Subject and description of a patch: what stands before the first line with "---"
subject() { sed -n '1s/^Subject: //p' "$1"; }
body() { sed -n '2,/^---$/p' "$1" | sed '$d' | sed '1{/^$/d}'; }

DIFF="git -c core.quotepath=off -c diff.algorithm=myers diff --no-color --no-ext-diff --no-renames --full-index --src-prefix=a/ --dst-prefix=b/"

case "$1" in
check)
	BASE=$(base)
	git merge-base --is-ancestor "$BASE" HEAD || die "the base $BASE is not part of HEAD"
	TMP=$(mktemp -d)
	trap 'rm -rf "$TMP"' EXIT
	export GIT_INDEX_FILE="$TMP/index"
	git read-tree "$BASE"
	n=0
	for p in $(series); do
		git apply --cached --whitespace=nowarn "$p" || die "$p does not apply"
		n=$((n + 1))
	done
	got=$(git write-tree)
	git read-tree HEAD
	git rm -r -q --cached $DIR
	want=$(git write-tree)
	if [ "$got" = "$want" ]; then
		echo "ok: $(git rev-parse --short "$BASE") + $n patches = $(git rev-parse --short HEAD)"
	else
		echo "The series does not give this tree. From the series to the tree:"
		git --no-pager diff --stat "$got" "$want"
		exit 1
	fi
	;;

worktree)
	[ -n "$2" ] && [ -n "$3" ] || die "usage: patches.sh worktree N DIR"
	BASE=$(base)
	git worktree add -q --detach "$3" "$BASE"
	n=0
	for p in $(series); do
		[ $n -lt "$2" ] || break
		git -C "$3" apply --whitespace=nowarn "$PWD/$p" || die "$p does not apply"
		n=$((n + 1))
	done
	echo "$3: $(git rev-parse --short "$BASE") + $n patches"
	;;

import)
	BASE=$(base)
	git show-ref -q --verify refs/heads/$WORK && die "the branch $WORK exists already, delete it first"
	TMP=$(mktemp -d)
	trap 'rm -rf "$TMP"' EXIT
	export GIT_INDEX_FILE="$TMP/index"
	git read-tree "$BASE"
	parent=$BASE
	for p in $(series); do
		git apply --cached --whitespace=nowarn "$p" || die "$p does not apply"
		name=$(basename "$p" .patch)
		{ subject "$p"; echo; body "$p"; echo; echo "Patch-Name: ${name#[0-9][0-9][0-9][0-9]-}"; } > "$TMP/msg"
		parent=$(git commit-tree "$(git write-tree)" -p "$parent" -F "$TMP/msg")
	done
	git branch $WORK "$parent"
	echo "$WORK: $(git rev-parse --short "$BASE") + $(git rev-list --count "$BASE..$WORK") commits"
	;;

export)
	git show-ref -q --verify refs/heads/$WORK || die "there is no branch $WORK"
	BASE=${2:-$(base)}
	BASE=$(git rev-parse --verify "$BASE^{commit}")
	git merge-base --is-ancestor "$BASE" $WORK || die "$BASE is not part of $WORK, give the base the branch starts at"
	rm -f $DIR/[0-9][0-9][0-9][0-9]-*.patch
	n=0
	for c in $(git rev-list --reverse "$BASE..$WORK"); do
		n=$((n + 1))
		name=$(git log -1 --format=%B "$c" | sed -n 's/^Patch-Name: //p' | tail -n 1)
		[ -n "$name" ] || die "commit $(git rev-parse --short "$c") has no Patch-Name: line"
		f=$(printf '%s/%04d-%s.patch' $DIR $n "$name")
		{
			echo "Subject: $(git log -1 --format=%s "$c")"
			echo
			git log -1 --format=%b "$c" | sed '/^Patch-Name: /d' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}'
			echo "---"
			git --no-pager -c core.quotepath=off diff --no-color --no-renames --stat=100 "$c~1" "$c"
			echo
			$DIFF "$c~1" "$c"
		} > "$f"
	done
	echo "$BASE" > $DIR/BASE
	echo "$n patches on $(git rev-parse --short "$BASE") written to $DIR/"
	;;

fold)
	[ -n "$2" ] || die "usage: patches.sh fold NAME"
	BASE=$(base)
	target=$(ls $DIR/[0-9][0-9][0-9][0-9]-"$2".patch 2>/dev/null) || die "there is no patch named $2"
	TMP=$(mktemp -d)
	trap 'rm -rf "$TMP"' EXIT
	export GIT_INDEX_FILE="$TMP/index"
	git read-tree "$BASE"
	for p in $(series); do
		git apply --cached --whitespace=nowarn "$p" || die "$p does not apply"
	done
	got=$(git write-tree)
	git read-tree HEAD
	git rm -r -q --cached $DIR
	want=$(git write-tree)
	[ "$got" != "$want" ] || { echo "nothing to do: the series gives this tree already"; exit 0; }
	$DIFF "$got" "$want" > "$TMP/rest.diff"
	# once more, with the rest right after the chosen patch
	git read-tree "$BASE"
	for p in $(series); do
		before=$(git write-tree)
		git apply --cached --whitespace=nowarn "$p" 2>/dev/null || die "$p does not apply any more once $2 has the change - use import and export"
		if [ "$p" = "$target" ]; then
			git apply --cached --whitespace=nowarn "$TMP/rest.diff" 2>/dev/null || die "the difference does not apply right after $2, it needs a later patch - use import and export"
		fi
		after=$(git write-tree)
		{
			sed -n '1,/^---$/p' "$p"
			git --no-pager -c core.quotepath=off diff --no-color --no-renames --stat=100 "$before" "$after"
			echo
			$DIFF "$before" "$after"
		} > "$TMP/new"
		cmp -s "$TMP/new" "$p" || { cp "$TMP/new" "$p"; echo "changed: $p"; }
	done
	[ "$(git write-tree)" = "$want" ] || die "the result is not this tree - use import and export"
	;;

rebase)
	[ -n "$2" ] || die "usage: patches.sh rebase NEWBASE"
	BASE=$(base)
	NEW=$(git rev-parse --verify "$2^{commit}") || die "$2 is not a commit"
	git show-ref -q --verify refs/heads/$WORK || "$0" import
	TMP=$(mktemp -d)
	trap 'rm -rf "$TMP"' EXIT
	export GIT_INDEX_FILE="$TMP/index"
	git read-tree "$NEW"
	parent=$NEW
	for c in $(git rev-list --reverse "$BASE..$WORK"); do
		$DIFF "$c~1" "$c" > "$TMP/p"
		git apply --cached --3way --whitespace=nowarn "$TMP/p" 2>"$TMP/err" || {
			cat "$TMP/err" >&2
			die "\"$(git log -1 --format=%s "$c")\" needs a hand: git rebase --onto $(git rev-parse --short "$NEW") $(git rev-parse --short "$BASE") $WORK, then: patches.sh export $(git rev-parse --short "$NEW")"
		}
		git log -1 --format=%B "$c" > "$TMP/msg"
		parent=$(git commit-tree "$(git write-tree)" -p "$parent" -F "$TMP/msg")
	done
	git branch -f $WORK "$parent"
	unset GIT_INDEX_FILE
	"$0" export "$NEW"
	echo "now see what \"patches.sh check\" says"
	;;

*)
	sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'
	exit 1
	;;
esac
