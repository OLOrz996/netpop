#!/usr/bin/env bash
# Install a signed release, optionally pairing through the controlling terminal.
set +x
set +a
set -euo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077

dir=
stage=检查安装环境
step() { stage=$1; printf '\n==> %s\n' "$stage" >&2; }
fail() { printf '%s\n' "$1" >&2; exit 1; }
cleanup() {
  local result=$?
  if [[ -n $dir ]]; then rm -rf -- "$dir"; fi
  if (( result != 0 )); then printf '未完成：%s。请检查上方错误后重试。\n' "$stage" >&2; fi
}
trap cleanup EXIT

step "$stage"
[[ $EUID == 0 && -t 0 ]] || fail '请在目标 Debian 主机的 root 交互终端执行。'
usage='用法：bash install-v4.sh [VERSION] [--connect|--upgrade] [--ghfast [--fallback]]'
version=
connect=no
upgrade=no
fallback=no
prefix=
for arg in "$@"; do
  case "$arg" in
    --fallback)
      [[ $fallback == no ]] || fail "$usage"
      fallback=yes ;;
    --upgrade)
      [[ $upgrade == no && $connect == no ]] || fail "$usage"
      upgrade=yes ;;
    --connect)
      [[ $connect == no && $upgrade == no ]] || fail "$usage"
      connect=yes ;;
    --ghfast)
      [[ -z $prefix ]] || fail "$usage"
      prefix=https://ghfast.top/ ;;
    *)
      [[ -z $version && $arg =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ ]] || fail "$usage"
      version=$arg ;;
  esac
done
[[ $fallback == no || -n $prefix ]] || fail "$usage"
agent=/usr/local/sbin/netpop-agent

pair() {
  local mode=()
  if "$agent" supports-personal >/dev/null 2>&1; then
    mode=(-personal)
    if [[ $1 == existing ]] && "$agent" supports-personal -waiting >/dev/null 2>&1; then
      step '检查待接入主机的依赖'
      "$agent" install -prepare-only -personal
    fi
    printf '首次接入时，粘贴接入码并回车即同意按本机计划由该 Center 持续托管网络。仅使用你信任的 Center 的接入码。\n' >&2
  else
    printf '沿用原版 Agent 接入流程，不升级程序或增加网络授权。\n' >&2
  fi
  step '接入 Center'
  local code profile credential
  unset code credential
  printf '请粘贴 Center 生成的接入码（输入不回显），然后按回车：' >&2
  IFS= read -rs code </dev/tty || fail '无法读取接入码，请使用交互终端。'
  printf '\n' >&2
  profile=${code%% *}
  credential=${code#* }
  # Keep a complete line within Linux's canonical terminal input buffer.
  [[ ${#code} -le 4094 && $profile =~ ^eyJ[a-zA-Z0-9+/]+={0,2}$ && $((${#profile} % 4)) == 0 &&
     $credential =~ ^[a-zA-Z0-9_-]{42}[AEIMQUYcgkosw048]$ ]] || fail '接入码格式错误，请复制完整的一行接入码。'
  unset code
  # Bash built-in printf keeps the credential out of process arguments.
  builtin printf '%s\n' "$credential" | "$agent" connect "${mode[@]}" -data "$profile" -token-stdin
  unset credential
  printf '本机接入流程已完成，请在 Center 核对最新心跳。\n' >&2
}

[[ -e /etc/debian_version && -d /run/systemd/system ]] || fail '需要运行 systemd 的 Debian。'
if [[ -e $agent || -L $agent ]]; then
  [[ -f $agent && ! -L $agent && -x $agent && -O $agent ]] && (( (8#$(stat -c %a "$agent") & 022) == 0 )) ||
    fail '现有 Agent 文件类型或权限异常，请核对 /usr/local/sbin/netpop-agent。'
  if [[ $upgrade == no ]]; then
    step '已安装 Agent，复用本机程序；如需原地升级请单独使用 --upgrade'
    if [[ $connect == yes ]]; then pair existing; fi
    exit 0
  fi
elif [[ $upgrade == yes ]]; then
  fail '尚未安装 Agent，不能原地升级。'
fi
case "$(dpkg --print-architecture)" in
  amd64) arch=amd64 ;;
  arm64) arch=arm64 ;;
  *) fail 'Only Linux amd64 and arm64 are supported.' ;;
esac
for tool in curl openssl sha256sum base64; do
  command -v "$tool" >/dev/null || fail "Missing prerequisite: $tool"
done

dir=$(mktemp -d /root/.netpop-agent.XXXXXXXX)
cd "$dir"
cat > release.pub <<'KEY'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEADc1RwPZxQEspX0dmYDjGT5U1dZ+/h60kEooh5nlXz5I=
-----END PUBLIC KEY-----
KEY
if [[ -n $prefix ]]; then
  step '通过 GHFast 下载公开文件，仍在本机验证发行签名和程序摘要'
fi
step "下载源 ${prefix:-GitHub}"
base=https://raw.githubusercontent.com/OLOrz996/netpop/main
fetch() {
  local attempt rc status file=$2 limit=$3 source=$prefix
  for attempt in 1 2 3; do
    printf '下载 %s（第 %d/3 次）\n' "$1" "$attempt" >&2
    if status=$(curl -q -fL --http1.1 --progress-bar --show-error --proto '=https' --proto-redir '=https' \
        --connect-timeout 15 --max-time 300 --speed-limit 1024 --speed-time 30 --max-filesize "$limit" \
        --write-out '%{http_code} %{speed_download}' --output "$file" "$source$base/$1"); then
      (( $(stat -c %s "$file") <= limit )) || fail '下载文件超过大小限制。'
      printf '完成 %s，平均速度 %s B/s\n' "$1" "${status#* }" >&2
      return 0
    else
      rc=$?
    fi
    status=${status%% *}
    rm -f -- "$file"
    case "$rc:$status" in
      5:*|6:*|7:*|18:*|28:*|52:*|55:*|56:*|22:408|22:429|22:5??) ;;
      *) fail "下载 $1 失败（curl $rc，HTTP $status）。" ;;
    esac
    (( attempt < 3 )) || fail "下载 $1 连续失败 3 次（curl $rc，HTTP $status）。请检查到 GitHub 的连接。"
    if [[ $fallback == yes && -n $source ]]; then
      printf 'GHFast 网络不可用，本次文件改由 GitHub 官方地址下载。\n' >&2
      source=
    fi
    printf '下载中断（curl %s，HTTP %s），%d 秒后重新下载。\n' "$rc" "$status" "$attempt" >&2
    sleep "$attempt"
  done
}
if [[ -z $version ]]; then
  # The tag workflow updates the installer and the default release atomically.
  step "查询默认发行版本"
  fetch compose.yaml compose.yaml 65536
  version=$(sed -n 's/^    image: olorz\/netpop-center:${NETPOP_VERSION:-\([^}]*\)}$/\1/p' compose.yaml)
fi
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ ]] || fail 'Invalid release version.'
base="https://github.com/OLOrz996/netpop/releases/download/v$version"
step "下载 Agent $version 签名清单"
fetch manifest.json manifest.json 8192

# Public manifest.json is exactly two compact, independently signed objects.
step "验证两个架构的发行签名"
manifests=$(<manifest.json)
manifest_pair='^\[(\{[^{}]+\}),(\{[^{}]+\})\]$'
[[ $manifests =~ $manifest_pair ]] || fail 'Invalid release manifest.'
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
step "下载 Agent $version（linux/$arch，$size 字节）"
fetch "netpop-agent-linux-$arch" netpop-agent "$size"
step "校验 Agent 文件大小和 SHA-256"
[[ $(stat -c %s netpop-agent) == "$size" ]] || fail 'Agent size mismatch.'
printf '%s  netpop-agent\n' "$sha" | sha256sum -c - >/dev/null || fail 'Agent digest mismatch.'
chmod 0700 netpop-agent

if [[ $upgrade == yes ]]; then
  step "由已验证的新程序检查现有安装并原地升级，保留身份、配置和数据"
  ./netpop-agent upgrade --from-installer
  exit 0
fi

step "检查依赖、安装 Agent 并启动 systemd 服务"
prepare=()
if ./netpop-agent supports-personal >/dev/null 2>&1; then
  if [[ $connect == yes ]]; then prepare=(-personal); else prepare=(-prepare); fi
fi
./netpop-agent install -enable -start "${prepare[@]}"
if [[ $connect == yes ]]; then pair fresh; fi
