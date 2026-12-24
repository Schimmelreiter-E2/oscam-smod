#!/bin/bash
#
# Builds oscam for Windows with Cygwin and packs the binary together with the
# Cygwin DLLs it needs into one 7z archive. Called by the workflow
# .github/workflows/windows-cygwin.yml and meant to run in a Cygwin shell.
#
# Private builds: the card list patch holds card keys and is not part of this
# repository. If the secret CARDLIST_PATCH (the patch, gzip + base64) is set,
# it is applied before the build. A binary built that way contains these keys,
# so its archive is encrypted with the secret PACKAGE_PASSWORD.
#
# Nothing of the patch may get into the log: no command here prints it, and
# cardlist.c is compiled with the compiler output hidden, because compiler
# messages quote source lines.

set -Eeuo pipefail

die()
{
	echo "error: $*" >&2
	exit 1
}

# No silent end: say where it stopped (the line only, commands can contain secrets)
trap 'echo "error: stopped in line $LINENO of ${BASH_SOURCE[0]##*/}" >&2' ERR

cygwin=0
case "$(uname -s)" in
	CYGWIN*)
		cygwin=1
		# Cygwin tools only: the runner has other compilers, another make, patch and git in its PATH
		PATH=/usr/bin:$(cygpath "$SYSTEMROOT")/system32
		export PATH
		mkdir -p "$HOME"
		# the checkout was made by another git, as another owner
		git config --global --add safe.directory '*'
		# The checkout was made by Git for Windows. Write the files again with this git and
		# without any conversion of line endings: the first run of this job could not apply
		# the card list patch to the checkout as it was, and could after this.
		echo "Files checked out with CRLF instead of LF: $(git ls-files --eol | grep -c 'i/lf *w/crlf' || true)"
		git config core.autocrlf false
		git checkout-index --force --all
		;;
esac

# Take the secrets out of the environment of everything that is started from here
cardlist_patch=${CARDLIST_PATCH:-}
package_password=${PACKAGE_PASSWORD:-}
unset CARDLIST_PATCH PACKAGE_PASSWORD
# as typed, without a line end the form may have added
package_password=${package_password%$'\n'}
package_password=${package_password%$'\r'}

make_args=(USE_SSL=1 USE_LIBUSB=1 USE_PCSC=1)

# The runner images have the Android NDK installed and say so in the environment. The Makefile
# takes these variables for an Android build and then doesn't link the built-in SoftCam.Key,
# which the code still expects: undefined references to _binary_SoftCam_Key_start.
unset ANDROID_NDK ANDROID_STANDALONE_TOOLCHAIN

private=0
if [ -n "$cardlist_patch" ]; then
	[ -n "$package_password" ] || die "CARDLIST_PATCH is set, but PACKAGE_PASSWORD is not: not building a package with the card list in it"
	private=1
fi

if [ "$private" = 1 ]; then
	echo "Applying the card list patch"
	patch_file=$(mktemp)
	trap 'rm -f "$patch_file"' EXIT
	printf '%s' "$cardlist_patch" | base64 -d 2> /dev/null | gunzip > "$patch_file" 2> /dev/null \
		|| die "CARDLIST_PATCH can't be decoded (expected: the patch, gzip, then base64)"
	# try it first: a patch that fails half way leaves parts of itself in reject files
	patch -p1 -s --dry-run < "$patch_file" > /dev/null 2>&1 \
		|| die "the card list patch doesn't apply to this source (cardlist.c: $(git ls-files --eol cardlist.c | tr -s ' \t' ' '))"
	patch -p1 -s --no-backup-if-mismatch < "$patch_file" > /dev/null 2>&1 \
		|| die "the card list patch doesn't apply to this source"
	rm -f "$patch_file"

	echo "Compiling cardlist.c (compiler output hidden)"
	objdir=$(make "${make_args[@]}" -pn 2> /dev/null | sed -n 's/^OBJDIR := //p' | head -n 1 || true)
	[ -n "$objdir" ] || die "can't find out the object directory"
	mkdir -p "$objdir"
	make "${make_args[@]}" "$objdir/cardlist.o" > /dev/null 2>&1 \
		|| die "cardlist.c doesn't compile with the patch"
fi

echo "Building"
make "${make_args[@]}" -j"$(nproc)"

# The stripped binary, whatever suffix the build gave it
find_bin()
{
	local f
	for f in Distribution/"$1"-*; do
		case "$f" in
			*.debug | *.debug.exe) ;;
			*)
				if [ -f "$f" ]; then
					echo "$f"
					return 0
				fi
				;;
		esac
	done
	return 0
}

echo "Packing"
oscam_bin=$(find_bin oscam)
[ -n "$oscam_bin" ] || die "no oscam binary in Distribution/"
smargo_bin=$(find_bin list_smargo)

# oscam-<version>-<target>, without the ".exe" the Makefile puts into the name
name=$(basename "$oscam_bin")
name=${name//.exe/}

stage=$(mktemp -d)

# Does the binary start at all? Here it still uses the DLLs of this Cygwin installation.
"$oscam_bin" -V > "$stage/version.txt" 2>&1 || {
	code=$?
	cat "$stage/version.txt" >&2
	[ "$cygwin" = 0 ] || cygcheck "$oscam_bin" >&2 || true
	die "the built oscam doesn't start (exit code $code)"
}

cp "$oscam_bin" "$stage/oscam.exe"
[ -z "$smargo_bin" ] || cp "$smargo_bin" "$stage/list_smargo.exe"

if [ "$cygwin" = 1 ]; then
	# The Cygwin DLLs the binaries are linked to
	dlls=$(ldd "$stage"/*.exe | awk '$3 ~ /^\/usr\/bin\/.*\.dll$/ { print $3 }' | sort -u) \
		|| die "can't find out which DLLs the binaries need"
	[ -n "$dlls" ] || die "the binaries need no Cygwin DLL at all, that can't be right"
	for dll in $dlls; do
		cp "$dll" "$stage/"
	done

	# The real test of the package: started by Windows itself, with nothing of Cygwin in the
	# PATH, oscam.exe has to find all it needs next to itself. (Started from this shell it
	# would be a child of another copy of cygwin1.dll, which doesn't work.)
	(cd "$stage" && PATH=$(cygpath "$SYSTEMROOT")/system32 cmd /c 'oscam.exe -V') > "$stage/started.txt" 2>&1 || {
		code=$?
		cat "$stage/started.txt" >&2
		ls -l "$stage" >&2
		cygcheck "$stage/oscam.exe" >&2 || true
		die "the packed oscam.exe doesn't start on its own (exit code $code)"
	}
	rm -f "$stage/started.txt"
fi

{
	echo "$name"
	echo
	echo "commit:    $(git rev-parse HEAD)"
	echo "built:     $(date -u '+%Y-%m-%d %H:%M UTC')"
	if [ "$private" = 1 ]; then
		echo "card list: private patch applied"
	else
		echo "card list: as in the repository"
	fi
	if [ "$cygwin" = 1 ]; then
		echo
		echo "Cygwin DLLs:"
		for dll in "$stage"/*.dll; do
			printf '  %-22s %s\n' "$(basename "$dll")" "$(cygcheck -f "/usr/bin/$(basename "$dll")" 2> /dev/null | head -n 1 || true)"
		done
	fi
	echo
	cat "$stage/version.txt"
} > "$stage/BUILD.txt"
rm -f "$stage/version.txt"
cat "$stage/BUILD.txt"

mkdir -p upload
archive=upload/$name.7z
rm -f "$archive"
pack_log=$(mktemp)
pack()
{
	# Not from inside $stage: a Cygwin program started there loads the copy of cygwin1.dll
	# that lies in it instead of the one of this installation, and dies without a word.
	7z a -t7z "$@" "$archive" "$stage"/* > "$pack_log" 2>&1 && return 0
	cat "$pack_log" >&2
	die "7z failed"
}
if [ "$private" = 1 ]; then
	pack -mhe=on -p"$package_password"
	7z t -p"$package_password" "$archive" > /dev/null 2>&1 || die "the archive can't be read back"
	echo "Packed and encrypted: $archive"
else
	pack
	echo "Packed: $archive"
fi
rm -rf "$stage" "$pack_log"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
	output=$GITHUB_OUTPUT
	[ "$cygwin" = 0 ] || output=$(cygpath -u "$output")
	echo "archive=$archive" >> "$output"
fi
