#!/bin/sh
set -eu

SCRIPT="${1:?usage: test-disable-services.sh <path-to-script>}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/labels.txt" <<'EOF'
# comment line
com.apple.already
com.apple.active
com.apple.idle
EOF

cat > "$TMP/launchctl" <<EOF
#!/bin/sh
echo "\$*" >> "$TMP/calls.log"
case "\$1" in
  print-disabled)
    printf '\t"com.apple.already" => disabled\n'
    ;;
  print)
    case "\$2" in
      system/com.apple.active|gui/502/com.apple.active) exit 0 ;;
      *) exit 113 ;;
    esac
    ;;
esac
EOF
chmod +x "$TMP/launchctl"

# 1. When SIP is enabled, no launchctl calls are made and stderr explains recovery.
cat > "$TMP/csrutil-enabled" <<'EOF'
#!/bin/sh
echo "System Integrity Protection status: enabled."
EOF
chmod +x "$TMP/csrutil-enabled"

stderr_out=$(CSRUTIL="$TMP/csrutil-enabled" LAUNCHCTL="$TMP/launchctl" \
  "$SCRIPT" --domain system --labels-file "$TMP/labels.txt" --host seiran-vm1 2>&1)
if [ -f "$TMP/calls.log" ]; then
  echo "FAIL: launchctl was invoked while SIP was enabled" >&2
  exit 1
fi
case "$stderr_out" in
  *"csrutil disable"*) ;;
  *)
    echo "FAIL: missing recovery guidance in stderr: $stderr_out" >&2
    exit 1
    ;;
esac

# 2. When SIP is disabled, only non-disabled services are disabled and only loaded ones booted out.
cat > "$TMP/csrutil-disabled" <<'EOF'
#!/bin/sh
echo "System Integrity Protection status: disabled."
EOF
chmod +x "$TMP/csrutil-disabled"

CSRUTIL="$TMP/csrutil-disabled" LAUNCHCTL="$TMP/launchctl" \
  "$SCRIPT" --domain system --labels-file "$TMP/labels.txt" --host seiran-vm1 2>/dev/null

if grep -Fq "disable system/com.apple.already" "$TMP/calls.log"; then
  echo "FAIL: already-disabled label was disabled again" >&2
  exit 1
fi
if ! grep -Fq "disable system/com.apple.active" "$TMP/calls.log"; then
  echo "FAIL: active label was not disabled" >&2
  exit 1
fi
if ! grep -Fq "disable system/com.apple.idle" "$TMP/calls.log"; then
  echo "FAIL: idle label was not disabled" >&2
  exit 1
fi
if ! grep -Fq "bootout system/com.apple.active" "$TMP/calls.log"; then
  echo "FAIL: running label was not booted out" >&2
  exit 1
fi
if grep -Fq "bootout system/com.apple.idle" "$TMP/calls.log"; then
  echo "FAIL: unloaded label was booted out" >&2
  exit 1
fi

# 3. For user/<uid>, disables in user/<uid> (works before GUI login) and boots out gui/<uid> if active.
rm -f "$TMP/calls.log"
CSRUTIL="$TMP/csrutil-disabled" LAUNCHCTL="$TMP/launchctl" \
  "$SCRIPT" --domain user/502 --labels-file "$TMP/labels.txt" --host seiran-vm1 2>/dev/null

if ! grep -Fq "disable user/502/com.apple.active" "$TMP/calls.log"; then
  echo "FAIL: user/502 active label was not disabled" >&2
  exit 1
fi
if ! grep -Fq "bootout gui/502/com.apple.active" "$TMP/calls.log"; then
  echo "FAIL: gui/502 running label was not booted out for user/502 domain" >&2
  exit 1
fi
