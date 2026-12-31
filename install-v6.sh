#!/usr/bin/env bash
# Install a signed release, optionally pairing through the controlling terminal.
set +x
set +a
set -euo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077

dir=
downloadPID=
stage=检查安装环境
step() { stage=$1; printf '\n==> %s\n' "$stage" >&2; }
fail() { printf '%s\n' "$1" >&2; exit 1; }
cleanup() {
  local result=$?
  if [[ -n ${downloadPID:-} ]]; then kill "$downloadPID" 2>/dev/null || :; wait "$downloadPID" || :; fi
  if [[ -n $dir ]]; then rm -rf -- "$dir"; fi
  if (( result != 0 )); then printf '未完成：%s。请检查上方错误后重试。\n' "$stage" >&2; fi
}
trap cleanup EXIT

step "$stage"
[[ $EUID == 0 && -t 0 ]] || fail '请在目标 Debian 主机的 root 交互终端执行。'
usage='用法：bash install-v6.sh [VERSION] [--connect|--upgrade] [--accelerate [--sources gh-proxy.org,ghfast.top,ghproxy.net,gh-proxy.com] | --ghfast] [--fallback]'
version=
connect=no
upgrade=no
fallback=no
accelerate=no
custom=
while (( $# )); do
  arg=$1
  shift
  case "$arg" in
    --accelerate)
      [[ $accelerate == no ]] || fail "$usage"
      accelerate=yes ;;
    --sources)
      [[ -z $custom && $# -gt 0 && $1 =~ ^[a-z0-9.-]+(,[a-z0-9.-]+){0,3}$ ]] || fail "$usage"
      custom=$1
      shift ;;
    --ghfast)
      [[ $accelerate == no ]] || fail "$usage"
      accelerate=ghfast ;;
    --fallback)
      [[ $fallback == no ]] || fail "$usage"
      fallback=yes ;;
    --upgrade)
      [[ $upgrade == no && $connect == no ]] || fail "$usage"
      upgrade=yes ;;
    --connect)
      [[ $connect == no && $upgrade == no ]] || fail "$usage"
      connect=yes ;;
    *)
      [[ -z $version && $arg =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ ]] || fail "$usage"
      version=$arg ;;
  esac
done
[[ -z $custom || $accelerate == yes ]] || fail "$usage"
[[ $fallback == no || $accelerate != no ]] || fail "$usage"
sources=()
if [[ $accelerate != no ]]; then
  [[ $accelerate != ghfast ]] || custom=ghfast.top
  IFS=, read -ra selected <<< "${custom:-gh-proxy.org,ghfast.top,ghproxy.net,gh-proxy.com}"
  for name in "${selected[@]}"; do
    case "$name" in
      gh-proxy.org|ghfast.top|ghproxy.net|gh-proxy.com) ;;
      *) fail "$usage" ;;
    esac
    [[ " ${sources[*]} " != *" $name "* ]] || fail "$usage"
    sources+=("$name")
  done
fi
if [[ $accelerate == no || $fallback == yes ]]; then sources+=(GitHub); fi
# A verified bootstrap can skip failed prefixes, never add another origin.
sourceIndex=0
if [[ -n ${NETPOP_INSTALL_SOURCE:-} ]]; then
  while [[ ${sources[sourceIndex]} != "$NETPOP_INSTALL_SOURCE" ]]; do
    sourceIndex=$((sourceIndex+1))
    (( sourceIndex < ${#sources[@]} )) || fail "$usage"
  done
fi
unset NETPOP_INSTALL_SOURCE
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
  local code profile rest credential attempt left
  unset code profile rest credential
  for attempt in 1 2 3; do
    left=$((3 - attempt))
    printf '请粘贴 Center 生成的接入码（输入不回显，Ctrl+C 退出），然后按回车：' >&2
    IFS= read -rs code </dev/tty || fail '无法读取接入码，请使用交互终端。'
    printf '\n' >&2
    code=${code//$'\r'/}
    code=${code#$'\033[200~'}
    code=${code%$'\033[201~'}
    code=${code#"${code%%[![:space:]]*}"}
    code=${code%"${code##*[![:space:]]}"}
    if [[ -z $code ]]; then
      if (( left > 0 )); then
        printf '未检测到输入，请粘贴完整的接入码（还可重试 %d 次）。\n' "$left" >&2
        continue
      fi
      fail '未检测到输入，已退出。请重新执行后粘贴完整接入码。'
    fi
    case "$code" in
      curl\ *|bash\ *|sh\ *|mktemp\ *|for\ *|\(f=*|http://*|https://*)
        if (( left > 0 )); then
          printf '检测到粘贴的似乎是安装命令而非接入码，请回到 Center 复制第 ② 步的「接入码」（还可重试 %d 次）。\n' "$left" >&2
          continue
        fi
        fail '检测到粘贴的似乎是安装命令而非接入码，请回到 Center 复制第 ② 步的「接入码」。' ;;
    esac
    if [[ $code == *[[:space:]]* ]]; then
      profile=${code%%[[:space:]]*}
      rest=${code#"$profile"}
      rest=${rest#"${rest%%[![:space:]]*}"}
      credential=$rest
    else
      profile=
      credential=
    fi
    # Keep a complete line within Linux's canonical terminal input buffer.
    if [[ ${#code} -le 4094 && $profile =~ ^eyJ[a-zA-Z0-9+/]+={0,2}$ && $((${#profile} % 4)) == 0 &&
          $credential =~ ^[a-zA-Z0-9_-]{42}[AEIMQUYcgkosw048]$ ]]; then
      break
    fi
    unset code profile rest credential
    if (( left > 0 )); then
      printf '接入码格式错误，请复制 Center 第 ② 步完整的一行接入码（还可重试 %d 次）。\n' "$left" >&2
      continue
    fi
    fail '接入码格式错误，请复制完整的一行接入码。'
  done
  unset code rest
  # Bash built-in printf keeps the credential out of process arguments.
  builtin printf '%s\n' "$credential" | "$agent" connect "${mode[@]}" -data "$profile" -token-stdin
  unset credential
  printf '本机接入流程已完成，请在 Center 核对最新心跳。\n' >&2
}

debian=no
if [[ -f /etc/os-release ]]; then
  while IFS= read -r os_line || [[ -n $os_line ]]; do
    os_line=${os_line%$'\r'}
    if [[ $os_line =~ ^ID=(\"|\')?debian(\"|\')?$ ]]; then
      debian=yes
      break
    fi
  done < /etc/os-release
fi
[[ $debian == yes && -d /run/systemd/system ]] || fail '仅支持运行 systemd 的 Debian 系统（不支持 Ubuntu 或其他发行版）。'
if [[ -e $agent || -L $agent ]]; then
  [[ -f $agent && ! -L $agent && -x $agent && -O $agent ]] && (( (8#$(stat -c %a "$agent") & 022) == 0 )) ||
    fail '现有 Agent 文件类型或权限异常，请核对 /usr/local/sbin/netpop-agent。'
  if [[ $upgrade == no ]]; then
    installed_ver=$("$agent" version 2>/dev/null | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 || true)
    if [[ -n $installed_ver && -n $version && $installed_ver != "$version" ]]; then
      step "已安装 Agent（当前 $installed_ver，目标 $version），复用本机程序；如需原地升级请在 Center 触发远程升级或使用 --upgrade"
    elif [[ -n $installed_ver ]]; then
      step "已安装 Agent（当前 $installed_ver），复用本机程序；如需原地升级请单独使用 --upgrade"
    else
      step '已安装 Agent，复用本机程序；如需原地升级请单独使用 --upgrade'
    fi
    if [[ $connect == yes ]]; then pair existing; fi
    exit 0
  fi
elif [[ $upgrade == yes ]]; then
  fail '尚未安装 Agent，不能原地升级。'
fi
case "$(dpkg --print-architecture)" in
  amd64) arch=amd64 ;;
  arm64) arch=arm64 ;;
  *) fail '仅支持 Linux amd64 和 arm64 架构。' ;;
esac
for tool in curl openssl sha256sum base64; do
  command -v "$tool" >/dev/null || fail "缺少必备工具：$tool，请先安装后重试。"
done

dir=$(mktemp -d /root/.netpop-agent.XXXXXXXX)
cd "$dir"
cat > release.pub <<'KEY'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEADc1RwPZxQEspX0dmYDjGT5U1dZ+/h60kEooh5nlXz5I=
-----END PUBLIC KEY-----
KEY
base=https://raw.githubusercontent.com/OLOrz996/netpop/main
columns=80
if [[ -t 2 ]]; then
  read -r _ width < <(stty size <&2 2>/dev/null) || :
  if [[ ${width:-} =~ ^[1-9][0-9]{0,3}$ ]]; then columns=$width; fi
fi
# One compact status line on a TTY. Pipes and logs only receive stage messages.
progress() {
  [[ -t 2 ]] || return 0
  local done=$1 total=$2 speed=$3 eta=--
  if (( speed > 0 )); then eta=$(( (total-done+speed-1) / speed ))s; fi
  local line
  if (( columns < 55 )); then
    printf -v line '%d%% %dK/s %s' "$((done*100/total))" "$((speed/1024))" "$eta"
  else
    printf -v line '%3d%%  %d/%d KiB  %d KiB/s  ETA %s' \
      "$((done*100/total))" "$((done/1024))" "$((total/1024))" "$((speed/1024))" "$eta"
  fi
  printf '\r\033[K%.*s' "$((columns-1))" "$line" >&2
}

# curl handles stalls. Only abandon slow-but-live downloads if another source
# remains. Keep each response separate until we have checked the final headers.
download() {
  local url=$1 limit=$2 offset=$3 binary=$4 another=$5
  local range=() timeout=45 start=$SECONDS last=$SECONDS n=0 window=$SECONDS previous=0
  rc=0
  if [[ $binary == yes ]]; then
    timeout=3600
    if (( offset )); then range=(--range "$offset-"); fi
  fi
  curl -q -fsL --http1.1 --proto '=https' --proto-redir '=https' --connect-timeout 5 \
    --max-time "$timeout" --speed-limit 1 --speed-time 15 --max-filesize "$limit" \
    --dump-header headers "${range[@]}" --output chunk "$url" &
  downloadPID=$!
  if [[ $binary == yes ]]; then
    progress "$offset" "$limit" 0
    while kill -0 "$downloadPID" 2>/dev/null; do
      sleep .25
      if (( SECONDS == last )); then continue; fi
      last=$SECONDS
      if [[ -f chunk ]]; then n=$(stat -c %s chunk); fi
      if (( n > limit )); then kill "$downloadPID" 2>/dev/null || :; fail '下载文件超过大小限制。'; fi
      progress "$((offset+n > limit ? limit : offset+n))" "$limit" "$((n/(last-start)))"
      if (( another && last-window >= 30 )); then
        if (( n-previous < (last-window)*32768 )); then
          if kill "$downloadPID" 2>/dev/null; then rc=28; fi
          break
        fi
        window=$last
        previous=$n
      fi
    done
  fi
  local result=0
  wait "$downloadPID" || result=$?
  downloadPID=
  if (( rc == 0 )); then rc=$result; fi
  bytes=0
  if [[ -f chunk ]]; then bytes=$(stat -c %s chunk); fi
  if [[ $binary == yes && -t 2 ]]; then printf '\r\033[K' >&2; fi
  (( bytes <= limit )) || fail '下载文件超过大小限制。'
  # Discard redirect, interim and proxy response headers. Reject duplicate
  # Content-Range values, including trailers. Never evaluate header text.
  status=000
  contentRange=
  if [[ -f headers ]]; then
    local header
    while IFS= read -r header; do
      header=${header%$'\r'}
      if [[ $header =~ ^HTTP/[0-9.]+[[:space:]]([0-9]{3})([[:space:]]|$) ]]; then
        status=${BASH_REMATCH[1]}
        contentRange=
      elif [[ ${header,,} == content-range:* ]]; then
        contentRange+="${header#*:};"
      fi
    done < headers
  fi
}

fetch() {
  local name=$1 file=$2 limit=$3 offset=0 binary=no retries=0
  local rc status bytes contentRange prefix source another start=$SECONDS
  if [[ $file == netpop-agent ]]; then binary=yes; fi
  while :; do
    source=${sources[sourceIndex]}
    another=$((${#sources[@]}-sourceIndex-1))
    prefix=
    if [[ $source != GitHub ]]; then prefix=https://$source/; fi
    printf '下载 %s · %s' "$name" "$source" >&2
    if (( offset )); then printf ' · 从 %d 字节续传' "$offset" >&2; fi
    printf '\n' >&2
    rm -f -- chunk headers
    download "$prefix$base/$name" "$limit" "$offset" "$binary" "$another"
    case "$rc:$status" in
      0:200|0:206|5:*|6:*|7:*|18:*|28:*|52:*|55:*|56:*|22:408|22:429|22:5??) ;;
      35:*|60:*|22:403|22:404|22:451)
        (( another )) || fail "下载 $name 失败（curl $rc，HTTP $status）。" ;;
      *) fail "下载 $name 失败（curl $rc，HTTP $status）。" ;;
    esac
    if [[ $status == 206 ]]; then
      [[ $binary == yes && $offset != 0 && $contentRange =~ ^[[:space:]]*bytes[[:space:]]$offset-$((limit-1))/$limit[[:space:]]*\;$ ]] &&
        (( offset+bytes <= limit )) || fail '续传 Content-Range 与签名清单不符。'
      if (( bytes )); then cat chunk >> "$file"; fi
      offset=$((offset+bytes))
    elif [[ $status == 200 ]]; then
      [[ -z $contentRange ]] || fail '完整响应不应包含 Content-Range。'
      # A server ignoring Range sent a new full response, never a suffix.
      if (( bytes )); then
        mv -- chunk "$file"
        if [[ $binary == yes ]]; then offset=$bytes; fi
      fi
    fi
    if (( rc == 0 )); then
      (( bytes > 0 )) || fail '响应为空。'
      if [[ $binary == yes ]]; then
        (( offset == limit )) || fail 'Agent 文件大小与签名清单不符。'
        local elapsed=$((SECONDS-start))
        printf '下载完成 · %s · 平均 %d KiB/s\n' "$source" "$((offset/1024/(elapsed>0?elapsed:1)))" >&2
      fi
      return 0
    fi
    if (( offset == limit )); then fail '传输异常，拒绝使用未确认完整的响应。'; fi
    printf '下载中断（curl %s，HTTP %s）。' "$rc" "$status" >&2
    if (( another )); then
      # A failed endpoint is skipped for the rest of this invocation.
      sourceIndex=$((sourceIndex+1))
      printf '切换至 %s。\n' "${sources[sourceIndex]}" >&2
    else
      retries=$((retries+1))
      (( retries < 3 )) || fail "下载 $name 连续失败 3 次，请检查网络。"
      printf '%d 秒后重试。\n' "$retries" >&2
      sleep "$retries"
    fi
  done
}
if [[ -z $version ]]; then
  # The tag workflow updates the installer and the default release atomically.
  step "查询默认发行版本"
  fetch compose.yaml compose.yaml 65536
  version=$(sed -n 's/^    image: olorz\/netpop-center:${NETPOP_VERSION:-\([^}]*\)}$/\1/p' compose.yaml)
fi
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[1-9][0-9]*)?$ ]] || fail '发行版本号格式无效。'
base="https://github.com/OLOrz996/netpop/releases/download/v$version"
step "下载 Agent $version 签名清单"
fetch manifest.json manifest.json 8192

# Public manifest.json is exactly two compact, independently signed objects.
step "验证两个架构的发行签名"
manifests=$(<manifest.json)
manifest_pair='^\[(\{[^{}]+\}),(\{[^{}]+\})\]$'
[[ $manifests =~ $manifest_pair ]] || fail '发行清单格式无效。'
entries=("${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}")
format='^\{"version":"([^"]+)","os":"linux","arch":"(amd64|arm64)","sha256":"([0-9a-f]{64})","size":([1-9][0-9]{0,8}),"agent_schema":[1-9][0-9]*,"upgrade_protocol":2,"signature":"([a-zA-Z0-9+/]{86}==)"\}$'
sha=
for manifest in "${entries[@]}"; do
  [[ $manifest =~ $format ]] || fail '发行清单格式无效。'
  [[ $version == "${BASH_REMATCH[1]}" ]] || fail '发行清单版本与目标版本不符。'
  target=${BASH_REMATCH[2]} digest=${BASH_REMATCH[3]} bytes=${BASH_REMATCH[4]} signature=${BASH_REMATCH[5]}
  (( bytes <= 134217728 )) || fail 'Agent 体积超出允许上限。'
  printf '%s' "$signature" | base64 --decode > signature
  printf 'netpop-agent-release-v1\n%s' "${manifest/"$signature"/}" > message
  openssl pkeyutl -verify -pubin -inkey release.pub -rawin -in message -sigfile signature >/dev/null || fail '发行签名校验未通过，已停止安装。'
  if [[ $target == "$arch" ]]; then
    [[ -z $sha ]] || fail '发行清单包含重复架构条目。'
    sha=$digest size=$bytes
  fi
done
[[ -n $sha ]] || fail '发行清单缺少当前架构条目。'
step "下载 Agent $version（linux/$arch，$size 字节）"
fetch "netpop-agent-linux-$arch" netpop-agent "$size"
step "校验 Agent 文件大小和 SHA-256"
[[ $(stat -c %s netpop-agent) == "$size" ]] || fail 'Agent 文件大小与签名清单不符。'
printf '%s  netpop-agent\n' "$sha" | sha256sum -c - >/dev/null || fail 'Agent SHA-256 摘要校验失败。'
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
