#!/usr/bin/env bash
# Standalone service installation. Pairing is a separate local command.
set +x
set -euo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
fail() { printf '%s\n' "$1" >&2; exit 1; }
[[ $EUID == 0 && -t 0 ]] || fail 'Run in an interactive root terminal on the target Debian host.'
[[ $# -le 1 ]] || fail 'Usage: bash install-agent.sh [VERSION]'
version=${1:-}
[[ -e /etc/debian_version && -d /run/systemd/system ]] || fail 'Debian with systemd is required.'
case "$(dpkg --print-architecture)" in
  amd64) arch=amd64 ;;
  arm64) arch=arm64 ;;
  *) fail 'Only Linux amd64 and arm64 are supported.' ;;
esac
for tool in curl openssl sha256sum base64; do
  command -v "$tool" >/dev/null || fail "Missing prerequisite: $tool"
done

dir=$(mktemp -d /root/.netpop-agent.XXXXXXXX)
trap 'rm -rf -- "$dir"' EXIT
cd "$dir"
cat > release.pub <<'KEY'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEADc1RwPZxQEspX0dmYDjGT5U1dZ+/h60kEooh5nlXz5I=
-----END PUBLIC KEY-----
KEY
base=https://raw.githubusercontent.com/OLOrz996/netpop/main
fetch() {
  curl -q -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 300 \
    --retry 2 --max-filesize "$3" --output "$2" "$base/$1"
  (( $(stat -c %s "$2") <= $3 )) || fail 'Unexpected download size.'
}
if [[ -z $version ]]; then
  # The tag workflow updates the installer and the default release atomically.
  fetch compose.yaml compose.yaml 65536
  version=$(sed -n 's/^    image: olorz\/netpop-center:${NETPOP_VERSION:-\([^}]*\)}$/\1/p' compose.yaml)
fi
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ ]] || fail 'Invalid release version.'
base="https://github.com/OLOrz996/netpop/releases/download/v$version"
fetch manifest.json manifest.json 8192

# Public manifest.json is exactly two compact, independently signed objects.
manifests=$(<manifest.json)
pair='^\[(\{[^{}]+\}),(\{[^{}]+\})\]$'
[[ $manifests =~ $pair ]] || fail 'Invalid release manifest.'
entries=("${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}")
format='^\{"version":"([^"]+)","os":"linux","arch":"(amd64|arm64)","sha256":"([0-9a-f]{64})","size":([1-9][0-9]{0,8}),"agent_schema":[1-9][0-9]*,"upgrade_protocol":2,"signature":"([a-zA-Z0-9+/]{86}==)"\}$'
sha=
for manifest in "${entries[@]}"; do
  [[ $manifest =~ $format ]] || fail 'Invalid release manifest.'
  [[ $version == "${BASH_REMATCH[1]}" ]] || fail 'Unexpected release version.'
  target=${BASH_REMATCH[2]} digest=${BASH_REMATCH[3]} bytes=${BASH_REMATCH[4]} signature=${BASH_REMATCH[5]}
  (( bytes <= 134217728 )) || fail 'Unexpected Agent size.'
  printf '%s' "$signature" | base64 --decode > signature
  printf 'netpop-agent-release-v1\n%s' "${manifest/"$signature"/}" > message
  openssl pkeyutl -verify -pubin -inkey release.pub -rawin -in message -sigfile signature >/dev/null || fail 'Release signature rejected.'
  if [[ $target == "$arch" ]]; then
    [[ -z $sha ]] || fail 'Duplicate release target.'
    sha=$digest size=$bytes
  fi
done
[[ -n $sha ]] || fail 'Missing release target.'
fetch "netpop-agent-linux-$arch" netpop-agent "$size"
[[ $(stat -c %s netpop-agent) == "$size" ]] || fail 'Agent size mismatch.'
printf '%s  netpop-agent\n' "$sha" | sha256sum -c - >/dev/null || fail 'Agent digest mismatch.'
chmod 0700 netpop-agent

./netpop-agent install -enable -start
