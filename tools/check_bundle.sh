#!/bin/bash
# SPDX-License-Identifier: MPL-2.0
# Checks a built app: that it depends only on macOS, that the keyboard has what
# the system needs to load it, and that it starts and stays running.
set -euo pipefail
app=$1
keyboard="$app/Contents/Resources/Shuvro Keyboard.app"
binary="$keyboard/Contents/MacOS/ShuvroKeyboard"
info="$keyboard/Contents/Info.plist"
fail() { echo "check failed: $1" >&2; exit 1; }

for b in "$binary" "$app/Contents/MacOS/Shuvro"; do
    [ "$(lipo -archs "$b")" = arm64 ] || fail "$b is not arm64 only"
    if otool -L "$b" | tail -n +2 | grep -vE '^\s+(/System/Library/|/usr/lib/|@rpath/libswift)'; then
        fail "$b needs a library that is not part of macOS"
    fi
done
class=$(plutil -extract InputMethodServerControllerClass raw "$info")
# Not grep -q: closing the pipe early would fail nm.
[ "$(nm "$binary" | grep -c "_OBJC_CLASS_\$_$class")" -gt 0 ] ||
    [ "$(strings "$binary" | grep -cx "$class")" -gt 0 ] || fail "$class is not in the keyboard"
icon=$(plutil -extract tsInputMethodIconFileKey raw "$info")
[ -f "$keyboard/Contents/Resources/$icon" ] || fail "$icon is missing"
case $(plutil -extract CFBundleIdentifier raw "$info") in
    *.inputmethod.*) ;;
    *) fail "the identifier must contain .inputmethod." ;;
esac

home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
SHUVRO_HOME=$home "$binary" &
pid=$!
sleep 3
kill -0 $pid 2>/dev/null || fail "the keyboard did not stay running"
kill $pid
wait $pid 2>/dev/null || true
echo "Checks passed"
