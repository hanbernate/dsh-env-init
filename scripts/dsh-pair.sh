#!/usr/bin/env bash
# dsh-pair.sh —— DSH 设备配对请求审批终端（纯 Bash 实现）
#
# 用法：
#   node 版已替换为 Bash 版，入口：
#   scripts/dsh-pair.sh                      进入交互模式（REPL）
#   scripts/dsh-pair.sh list                 列出待审批的配对请求
#   scripts/dsh-pair.sh allow <编号|配对码>  批准（编号如 1，来自最近一次 list）
#   scripts/dsh-pair.sh deny  <编号|配对码>  拒绝
#   scripts/dsh-pair.sh --help               显示帮助
#
# 环境变量：
#   DSH_BASE   DSH Web 地址，默认 http://127.0.0.1:3080
#   DSH_HOME   DSH 数据目录，默认 ~/.dsh（读取其中的 .credentials.yaml）
#
# 认证：不需要 token。用本机 ~/.dsh/.credentials.yaml 中
# client-connection/browser-session 的 secret 自签一个 v1 Cookie：
#   body = base64url(JSON.stringify(payload))
#   value = "v1." + body + "." + base64url(HMAC-SHA256(secret, body))
#   payload.authority = DSH_BASE 的 host[:port]
#
# 依赖：bash（4+）、curl、openssl、awk、sed、base64、od、head、date。
# 都是 Linux 系统自带；不需要 node、jq 或任何第三方包。
#
# 退出码：0 成功；1 编号/配对码不存在、已过期或不可用；2 用法错误
# 必须在运行 DSH 的同一台机器上、用运行 DSH 的同一用户执行。

set -o pipefail

DEFAULT_BASE='http://127.0.0.1:3080'
SESSION_RECORD='client-connection/browser-session:'
COOKIE_TTL_MS=$(( 12 * 3600 * 1000 ))
REQUEST_TIMEOUT_SEC=15

# 运行时状态（DSH_BASE / DSH_HOME 从环境继承，不要在这里覆盖）
DSH_ORIGIN=''
authority=''
creds_path=''
keyhex=''
cookie=''
rpc_id=0
RPC_JSON=''
REPL_MODE=0
SNAPSHOT_VALID=0

# 当前列表（每次请求后覆盖）
R_IDS=()
R_CODES=()
R_SOURCES=()
R_EXPIRES=()
R_AUTHS=()
R_COUNT=0

# 最近一次 list 展示的列表（数字编号按它解析）
S_IDS=()
S_CODES=()
S_SOURCES=()
S_EXPIRES=()
S_AUTHS=()
S_COUNT=0

err() { printf '%s\n' "$*" >&2; }

print_usage() {
  cat <<EOF
DSH 设备配对审批

用法：
  scripts/dsh-pair.sh                    进入交互模式（REPL）
  scripts/dsh-pair.sh list               列出待审批的配对请求
  scripts/dsh-pair.sh allow <编号|配对码> 批准一条配对请求
  scripts/dsh-pair.sh deny <编号|配对码>  拒绝一条配对请求
  scripts/dsh-pair.sh --help             显示本帮助

交互命令：
  list（空回车也可）   列出待审批请求
  allow <编号|配对码>  批准（编号来自最近一次 list，如 allow 1）
  deny <编号|配对码>   拒绝
  help                 显示帮助
  quit | exit          退出

有新的配对请求时，重新输入 list 刷新列表和编号。

环境变量：
  DSH_BASE   DSH Web 地址，默认 ${DEFAULT_BASE}
  DSH_HOME   DSH 数据目录，默认 ~/.dsh（读取其中的 .credentials.yaml）

退出码：0 成功；1 编号/配对码不存在、已过期或不可用；2 用法错误
需在运行 DSH 的同一台机器上、用运行 DSH 的同一用户执行。
依赖：bash、curl、openssl、awk、sed、base64、od（系统自带即可）。
EOF
}

print_help() {
  cat <<'EOF'
命令：
  list（空回车也可）   列出待审批的配对请求
  allow <编号|配对码>  批准指定的请求，例如 allow 1 或 allow AB12-CD34
  deny <编号|配对码>   拒绝指定的请求
  help                 显示这份帮助
  quit | exit          退出

编号取自最近一次 list 输出；有新的配对请求时，重新输入 list 刷新。
EOF
}

credentials_hint() {
  local user
  user=$(id -un 2>/dev/null || printf '未知')
  err '这个脚本必须在运行 DSH 的同一台机器上、用运行 DSH 的同一用户执行。'
  err "当前用户：${user}，HOME=${HOME:-未知}"
  err "期望的凭据文件：${creds_path}"
  err '如果 DSH 的数据目录不是默认位置，用 DSH_HOME 指向它。'
}

setup_config() {
  DSH_BASE=${DSH_BASE:-$DEFAULT_BASE}
  [[ $DSH_BASE == *://* ]] || DSH_BASE="http://$DSH_BASE"
  if [[ ! $DSH_BASE =~ ^https?:// ]]; then
    err "错误：DSH_BASE 只支持 http/https：$DSH_BASE"
    exit 2
  fi
  local scheme rest hostport
  scheme=${DSH_BASE%%://*}
  rest=${DSH_BASE#*://}
  hostport=${rest%%/*}
  if [[ -z $hostport ]]; then
    err "错误：DSH_BASE 不是合法 URL：$DSH_BASE"
    exit 2
  fi
  authority=$hostport
  DSH_ORIGIN="$scheme://$hostport"

  local home=${DSH_HOME:-${HOME:-}/.dsh}
  home=${home/#\~/${HOME:-}}
  if [[ -z $home || $home == '/.dsh' ]]; then
    err '错误：无法确定 DSH 数据目录（HOME 未设置？可用 DSH_HOME 指定）。'
    exit 1
  fi
  creds_path="$home/.credentials.yaml"
}

b64url_encode() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

b64url_decode() {
  local s=$1
  s=${s//-/+}
  s=${s//_//}
  case $(( ${#s} % 4 )) in
    2) s+='==' ;;
    3) s+='=' ;;
  esac
  printf '%s' "$s" | base64 -d 2>/dev/null
}

hmac_b64url() {
  local key=$1 data=$2 out
  out=$(printf '%s' "$data" | openssl dgst -sha256 -mac HMAC -macopt "hexkey:$key" -binary 2>/dev/null | b64url_encode)
  [[ -n $out ]] || return 1
  printf '%s' "$out"
}

load_secret() {
  local secret bytes
  if [[ ! -e $creds_path ]]; then
    err "错误：找不到 DSH 凭据文件：$creds_path"
    credentials_hint
    return 1
  fi
  if [[ ! -r $creds_path ]]; then
    err "错误：没有读取权限：$creds_path"
    credentials_hint
    return 1
  fi

  secret=$(awk -v rec="$SESSION_RECORD" '
    index($0, rec) == 1 || $0 ~ ("^[[:space:]]*" rec "[[:space:]]*(#.*)?$") {
      found = 1; n = 0; next
    }
    found && n < 8 {
      n++
      if ($0 ~ /^[[:space:]]+secret:[[:space:]]*/) {
        sub(/^[[:space:]]+secret:[[:space:]]*/, "", $0)
        sub(/[[:space:]]+$/, "", $0)
        print
        exit
      }
    }
  ' "$creds_path")

  if [[ -z $secret ]]; then
    err "错误：凭据文件格式不对：$creds_path 里没有 ${SESSION_RECORD} 记录，或段落下 8 行内没有 secret。"
    credentials_hint
    return 1
  fi

  secret=${secret%\"}; secret=${secret#\"}
  secret=${secret%\'}; secret=${secret#\'}

  bytes=$(b64url_decode "$secret" | wc -c)
  if (( bytes != 32 )); then
    err "错误：凭据文件格式不对：secret 解码后应为 32 字节，实际 ${bytes} 字节。"
    credentials_hint
    return 1
  fi

  keyhex=$(b64url_decode "$secret" | od -An -v -tx1 | tr -d ' \n')
  if (( ${#keyhex} != 64 )); then
    err '错误：凭据文件格式不对：secret 解码结果异常。'
    credentials_hint
    return 1
  fi
  return 0
}

build_cookie() {
  local now exp nonce payload body name sig
  now=$(date +%s%3N 2>/dev/null)
  if [[ ! $now =~ ^[0-9]+$ ]]; then
    err '错误：当前系统的 date 不支持毫秒时间戳（需要 GNU date）。'
    return 1
  fi
  exp=$(( now + COOKIE_TTL_MS ))
  nonce=$(head -c 16 /dev/urandom | b64url_encode)
  payload=$(printf '{"version":1,"authority":"%s","issuedAt":%s,"expiresAt":%s,"deviceKind":"desktop","nonce":"%s"}' \
    "$authority" "$now" "$exp" "$nonce")
  body=$(printf '%s' "$payload" | b64url_encode)
  sig=$(hmac_b64url "$keyhex" "$body") || { err '错误：openssl HMAC 计算失败。'; return 1; }
  name=$(printf '%s' "$authority" | openssl dgst -sha256 -binary | b64url_encode)
  cookie="dsh-auth-${name}=v1.${body}.${sig}"
  [[ $cookie == *=v1.*.* ]] || { err '错误：生成 Cookie 失败。'; return 1; }
}

json_extract_string() {
  local json=$1 key=$2
  printf '%s' "$json" | sed -n 's/.*"'"$key"'":"\([^"]*\)".*/\1/p'
}

json_extract_number() {
  local json=$1 key=$2
  printf '%s' "$json" | sed -n 's/.*"'"$key"'":\(-\{0,1\}[0-9][0-9]*\).*/\1/p'
}

rpc() {
  local method=$1 args=$2 envelope response status json rc errfile errmsg
  rpc_id=$(( rpc_id + 1 ))
  envelope=$(printf '{"type":"client-request","rpcId":"%s","method":"%s","payload":{"args":%s}}' \
    "$rpc_id" "$method" "$args")
  build_cookie || return 1

  errfile=$(mktemp 2>/dev/null) || { err '错误：无法创建临时文件（mktemp）。'; return 1; }
  response=$(curl -sS --max-time "$REQUEST_TIMEOUT_SEC" -X POST "$DSH_ORIGIN/api/$method" \
    -H 'content-type: application/json' \
    -H 'accept: application/json' \
    -H "Cookie: $cookie" \
    --data-binary "$envelope" \
    -w '\n%{http_code}' 2>"$errfile")
  rc=$?
  errmsg=''
  [[ -s $errfile ]] && errmsg=$(<"$errfile")
  rm -f "$errfile"

  if (( rc != 0 )); then
    case $rc in
      7)
        err "错误：连不上 ${DSH_ORIGIN}（ECONNREFUSED）：DSH 似乎没有在 ${authority} 上运行。"
        err "请确认 DSH Web 正在本机 ${authority} 运行（默认 ${DEFAULT_BASE}；可用 DSH_BASE 覆盖）。"
        ;;
      6)
        err "错误：解析不了 ${authority}（curl 6）：检查 DSH_BASE 里的主机名是否正确。"
        ;;
      28)
        err "错误：请求 ${DSH_ORIGIN} 超时：DSH 可能卡住了，或地址/端口不对。"
        err "请确认 DSH Web 正在本机 ${authority} 运行（默认 ${DEFAULT_BASE}；可用 DSH_BASE 覆盖）。"
        ;;
      35|52|56)
        err "错误：与 ${DSH_ORIGIN} 的连接异常（curl ${rc}）：${errmsg:-无详细信息}。DSH 可能正在重启，稍后重试。"
        ;;
      *)
        err "错误：请求 ${DSH_ORIGIN} 失败（curl ${rc}）：${errmsg:-无详细信息}"
        ;;
    esac
    return 1
  fi

  status=${response##*$'\n'}
  json=${response%$'\n'*}
  if [[ ! $status =~ ^[0-9]{3}$ ]]; then
    err "错误：无法解析 DSH 响应（缺少 HTTP 状态码）：${response:0:300}"
    return 1
  fi

  if [[ $status != 200 ]]; then
    case $status in
      404)
        err "错误：HTTP 404：/api/${method} 不存在。确认 ${DSH_ORIGIN} 上跑的是 DSH Web，且版本支持设备配对。"
        ;;
      401|403)
        err "错误：HTTP ${status}：Cookie 被 DSH 拒绝。确认凭据来自同一台机器/同一用户，且 authority 与 DSH 实际监听地址一致（当前 ${authority}）。"
        credentials_hint
        ;;
      *)
        err "错误：DSH 返回 HTTP ${status}：${json:0:300}"
        ;;
    esac
    return 1
  fi

  if [[ $json != *'"ok":true'* ]]; then
    err "错误：${method} 调用失败：${json:0:300}"
    return 1
  fi
  RPC_JSON=$json
  return 0
}

load_requests() {
  local arr obj id
  rpc 'remoteConnection/pairingRequests' '{}' || return 1

  arr=$(printf '%s' "$RPC_JSON" | sed -n 's/.*"requests":\(\[.*\]\).*/\1/p')
  if [[ -z $arr ]]; then
    err "错误：响应里没有 requests 数组：${RPC_JSON:0:300}"
    return 1
  fi

  R_IDS=(); R_CODES=(); R_SOURCES=(); R_EXPIRES=(); R_AUTHS=(); R_COUNT=0
  while IFS= read -r obj; do
    [[ -z $obj ]] && continue
    id=$(json_extract_string "$obj" 'id')
    [[ -z $id ]] && continue
    R_IDS+=("$id")
    R_CODES+=("$(json_extract_string "$obj" 'code')")
    R_SOURCES+=("$(json_extract_string "$obj" 'sourceIp')")
    R_EXPIRES+=("$(json_extract_number "$obj" 'expiresInMs')")
    R_AUTHS+=("$(json_extract_string "$obj" 'authority')")
    R_COUNT=$(( R_COUNT + 1 ))
  done < <(printf '%s' "$arr" | grep -o '{[^}]*}')
  return 0
}

to_int() {
  local v=$1 neg=0
  [[ $v == -* ]] && { neg=1; v=${v#-}; }
  [[ $v =~ ^[0-9]+$ ]] || return 1
  v=$((10#$v))
  (( neg == 1 )) && v=$(( -v ))
  printf '%d' "$v"
}

format_duration() {
  local n
  if ! n=$(to_int "$1"); then
    printf '未知'
    return
  fi
  if (( n <= 0 )); then
    printf '已过期'
    return
  fi
  local total=$(( (n + 999) / 1000 ))
  if (( total < 60 )); then
    printf '%d 秒' "$total"
    return
  fi
  local m=$(( total / 60 )) s=$(( total % 60 ))
  if (( m < 60 )); then
    if (( s == 0 )); then printf '%d 分' "$m"; else printf '%d 分 %d 秒' "$m" "$s"; fi
    return
  fi
  local h=$(( m / 60 )) rm=$(( m % 60 ))
  if (( rm == 0 )); then printf '%d 小时' "$h"; else printf '%d 小时 %d 分' "$h" "$rm"; fi
}

print_request_list() {
  if (( R_COUNT == 0 )); then
    printf '没有待审批的配对请求。\n'
    return 0
  fi
  printf '待审批的配对请求（%d）:\n' "$R_COUNT"
  local i line code source auth
  for (( i = 0; i < R_COUNT; i++ )); do
    code=${R_CODES[i]}
    source=${R_SOURCES[i]}
    auth=${R_AUTHS[i]}
    line=$(printf '  %d) 配对码 %s  来源 %s  剩余 %s' \
      "$(( i + 1 ))" "${code:-(无配对码)}" "${source:-未知来源}" "$(format_duration "${R_EXPIRES[i]}")")
    [[ -n $auth ]] && line+="  authority: ${auth}"
    printf '%s\n' "$line"
  done
  printf '用 allow <编号|配对码> 批准，或用 deny <编号|配对码> 拒绝（如 allow 1）。\n'
}

snapshot_from_current() {
  S_IDS=("${R_IDS[@]}")
  S_CODES=("${R_CODES[@]}")
  S_SOURCES=("${R_SOURCES[@]}")
  S_EXPIRES=("${R_EXPIRES[@]}")
  S_AUTHS=("${R_AUTHS[@]}")
  S_COUNT=$R_COUNT
  SNAPSHOT_VALID=1
}

find_index_by_id() {
  local want=$1 i
  for (( i = 0; i < R_COUNT; i++ )); do
    if [[ ${R_IDS[i]} == "$want" ]]; then
      printf '%d' "$i"
      return 0
    fi
  done
  printf '%d' -1
}

find_index_by_code() {
  local want=${1,,} i
  for (( i = 0; i < R_COUNT; i++ )); do
    if [[ ${R_CODES[i],,} == "$want" ]]; then
      printf '%d' "$i"
      return 0
    fi
  done
  printf '%d' -1
}

do_list_repl() {
  load_requests || return 1
  snapshot_from_current
  print_request_list
  return 0
}

do_decision() {
  local decision=$1 token=$2
  local label idx=-1 n chosen_id chosen_code value args e en code
  if [[ $decision == allow ]]; then label='批准'; else label='拒绝'; fi

  load_requests || return 1
  code=''

  if [[ $token =~ ^[0-9]+$ ]]; then
    if (( ${#token} > 9 )); then n=1000000000; else n=$((10#$token)); fi
    if (( REPL_MODE == 1 )); then
      if (( SNAPSHOT_VALID == 0 || S_COUNT == 0 )); then
        printf '还没有可用的编号：先执行 list 查看带编号的列表，或直接输入配对码（例如 allow AB12-CD34）。\n'
        return 1
      fi
      if (( n < 1 || n > S_COUNT )); then
        printf '编号 %s 超出范围：最近一次列表只有 %d 条（用 list 刷新）。\n' "$token" "$S_COUNT"
        return 1
      fi
      chosen_id=${S_IDS[n-1]}
      chosen_code=${S_CODES[n-1]}
      idx=$(find_index_by_id "$chosen_id")
      if (( idx < 0 )); then
        printf '第 %d 条（配对码 %s）已不在待审批列表中，可能刚被处理或已过期；用 list 刷新后重试。\n' \
          "$n" "${chosen_code:-$chosen_id}"
        return 1
      fi
    else
      if (( R_COUNT == 0 )); then
        printf '待审批列表为空，没有可操作的编号。\n'
        return 1
      fi
      if (( n < 1 || n > R_COUNT )); then
        printf '编号 %s 超出范围：当前列表只有 %d 条（用 list 刷新）。\n' "$token" "$R_COUNT"
        return 1
      fi
      idx=$(( n - 1 ))
    fi
  else
    idx=$(find_index_by_code "$token")
    if (( idx < 0 )); then
      printf '找不到配对码 %s：可能已被处理、已过期，或配对码输错了。\n当前有 %d 条待审批请求，用 list 查看。\n' \
        "$token" "$R_COUNT"
      return 1
    fi
  fi

  code=${R_CODES[idx]}
  e=${R_EXPIRES[idx]}
  if en=$(to_int "$e"); then
    if (( en <= 0 )); then
      printf '配对码 %s 已过期（无法%s）。用 list 查看最新待审批请求。\n' "$code" "$label"
      return 1
    fi
  fi

  args=$(printf '{"id":"%s","decision":"%s"}' "${R_IDS[idx]}" "$decision")
  rpc 'remoteConnection/decidePairing' "$args" || return 1
  value=$(json_extract_string "$RPC_JSON" 'value')

  case $value in
    approved)
      printf '已批准配对码 %s（结果：approved）。\n' "$code" ;;
    denied)
      printf '已拒绝配对码 %s（结果：denied）。\n' "$code" ;;
    unavailable)
      printf '配对码 %s 已不可用（unavailable）：请求可能刚被处理或已过期，重新 list 看看最新状态。\n' "$code" ;;
    *)
      printf '配对码 %s 的操作结果未知：%s（请求的 decision 是 %s）。\n' "$code" "${value:-空}" "$decision"
      return 1 ;;
  esac

  if [[ $value == approved || $value == denied ]]; then
    if load_requests; then
      printf '当前还有 %d 条待审批请求。\n' "$R_COUNT"
      printf '列表可能已变化：重新输入 list 刷新编号。\n'
    fi
    return 0
  fi
  return 1
}

handle_line() {
  local line=$1 trimmed cmd rest token
  trimmed=${line#"${line%%[![:space:]]*}"}
  trimmed=${trimmed%"${trimmed##*[![:space:]]}"}

  if [[ -z $trimmed ]]; then
    do_list_repl
    return 0
  fi

  cmd=${trimmed%% *}
  rest=${trimmed#* }
  [[ $rest == "$trimmed" ]] && rest=''

  case $cmd in
    list)
      do_list_repl ;;
    allow|deny)
      token=${rest%% *}
      if [[ -z $token ]]; then
        printf '用法错误：%s <编号|配对码>，例如 %s 1 或 %s AB12-CD34（用 list 查看）。\n' "$cmd" "$cmd" "$cmd"
      else
        do_decision "$cmd" "$token"
      fi ;;
    help|\?)
      print_help ;;
    quit|exit)
      printf '再见。\n'
      return 1 ;;
    *)
      printf '未知命令：%s。输入 help 查看可用命令（list / allow / deny / quit）。\n' "$cmd" ;;
  esac
  return 0
}

run_repl() {
  REPL_MODE=1
  SNAPSHOT_VALID=0
  printf 'DSH 设备配对审批\n'
  printf 'Host: %s（authority: %s）\n' "$DSH_ORIGIN" "$authority"
  printf '输入 help 查看命令，quit 退出。\n'
  trap 'printf "\n"; exit 130' INT

  local line
  while true; do
    if [[ -t 0 ]]; then
      if ! IFS= read -e -r -p '> ' line; then
        printf '\n'
        break
      fi
    else
      printf '> '
      if ! IFS= read -r line; then
        printf '\n'
        break
      fi
    fi
    handle_line "$line" || break
  done
}

main() {
  setup_config

  case ${1:-} in
    ''|--help|-h|help|list|allow|deny) ;;
    *)
      printf '用法错误：未知子命令 "%s"。\n\n' "$1" >&2
      print_usage >&2
      exit 2 ;;
  esac

  case ${1:-} in
    --help|-h|help)
      print_usage
      exit 0 ;;
  esac

  load_secret || exit 1

  if (( $# == 0 )); then
    run_repl
    exit 0
  fi

  case $1 in
    list)
      load_requests || exit 1
      print_request_list
      exit 0 ;;
    allow|deny)
      if [[ -z ${2:-} ]]; then
        printf '用法错误：%s <编号|配对码>。\n\n' "$1" >&2
        print_usage >&2
        exit 2
      fi
      REPL_MODE=0
      if do_decision "$1" "$2"; then
        exit 0
      else
        exit 1
      fi ;;
  esac
}

main "$@"
