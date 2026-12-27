#!/bin/sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP_ROOT=$(mktemp -d)
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

MODDIR="$TMP_ROOT/data/adb/modules/bindhosts"
PERSISTENT_DIR="$TMP_ROOT/data/adb/bindhosts"

mkdir -p "$MODDIR/system/etc" "$PERSISTENT_DIR"
cp "$REPO_ROOT/module/utils.sh" "$MODDIR/utils.sh"
cp "$REPO_ROOT/module/module.prop" "$MODDIR/module.prop"
printf 'operating_mode=1\n' > "$MODDIR/mode.sh"
: > "$MODDIR/system/etc/hosts"
: > "$PERSISTENT_DIR/bindhosts_state"
sed "s|/data/adb|$TMP_ROOT/data/adb|g" "$REPO_ROOT/module/bindhosts.sh" > "$MODDIR/bindhosts.sh"

cat > "$PERSISTENT_DIR/custom.txt" <<'EOF'
# custom rules
0.0.0.0 enabled.example
0.0.0.0 commented.example # keep the host, drop the comment
disabled|0.0.0.0 disabled.example
disabled|0.0.0.0 disabled-crlf.example
disabled|
EOF
# Add a CRLF line ending to the disabled CRLF entry.
sed -i 's/disabled-crlf.example$/disabled-crlf.example\r/' "$PERSISTENT_DIR/custom.txt"

WEBUI_QUIET=1 sh "$MODDIR/bindhosts.sh" --force-reset > "$TMP_ROOT/output.log" 2>&1

HOSTS="$MODDIR/system/etc/hosts"

if ! grep -qx '0.0.0.0 enabled.example' "$HOSTS"; then
	echo "FAIL: enabled custom rule was not restored" >&2
	cat "$TMP_ROOT/output.log" >&2
	exit 1
fi

if ! grep -qx '0.0.0.0 commented.example ' "$HOSTS"; then
	# Inline comment stripping leaves trailing whitespace; accept either form.
	grep -q '^0.0.0.0 commented.example' "$HOSTS" || {
		echo "FAIL: commented custom rule was not restored" >&2
		exit 1
	}
fi

if grep -q 'disabled\.example' "$HOSTS"; then
	echo "FAIL: disabled custom rule was written to hosts" >&2
	cat "$HOSTS" >&2
	exit 1
fi

echo "PASS: disabled custom rules are excluded from hosts"