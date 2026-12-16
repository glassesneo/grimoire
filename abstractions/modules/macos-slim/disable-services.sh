#!/bin/sh
set -eu

CSRUTIL="${CSRUTIL:-/usr/bin/csrutil}"
LAUNCHCTL="${LAUNCHCTL:-/bin/launchctl}"

domain=""
labels_file=""
host_name="this host"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --domain)
      domain="$2"
      shift 2
      ;;
    --labels-file)
      labels_file="$2"
      shift 2
      ;;
    --host)
      host_name="$2"
      shift 2
      ;;
    *)
      echo "usage: disable-services.sh --domain <domain> --labels-file <file> [--host <name>]" >&2
      exit 2
      ;;
  esac
done

if [ -z "$domain" ] || [ -z "$labels_file" ]; then
  echo "disable-services.sh: --domain and --labels-file are required" >&2
  exit 2
fi

sip_status=$("$CSRUTIL" status 2>&1 || true)
case "$sip_status" in
  *disabled*) ;;
  *)
    echo "macos-slim: SIP is enabled; skipping ${domain} Apple service pruning. Boot into Recovery Mode (tart run --recovery ${host_name}) and run 'csrutil disable', then re-run switch." >&2
    exit 0
    ;;
esac

disabled_snapshot=$("$LAUNCHCTL" print-disabled "$domain" 2>/dev/null || true)

# `user/<uid>` persists disabled overrides even before a GUI login, while
# running Aqua agents live in `gui/<uid>` when a console session is active.
bootout_domains="$domain"
case "$domain" in
  user/*)
    bootout_domains="$domain gui/${domain#user/}"
    ;;
esac

disabled_count=0
while IFS= read -r label || [ -n "$label" ]; do
  [ -z "$label" ] && continue
  case "$label" in
    \#*) continue ;;
  esac

  if ! printf '%s\n' "$disabled_snapshot" | grep -Fq "\"${label}\" => disabled"; then
    "$LAUNCHCTL" disable "${domain}/${label}" >/dev/null 2>&1 || true
    disabled_count=$((disabled_count + 1))
  fi

  # Stop a service that is still running so the reduction takes effect before reboot.
  for bdomain in $bootout_domains; do
    if "$LAUNCHCTL" print "${bdomain}/${label}" >/dev/null 2>&1; then
      "$LAUNCHCTL" bootout "${bdomain}/${label}" >/dev/null 2>&1 || true
    fi
  done
done < "$labels_file"

if [ "$disabled_count" -gt 0 ]; then
  echo "macos-slim: disabled ${disabled_count} launchd service(s) in ${domain}" >&2
fi
