#!/usr/bin/env bash
# probe-model.sh — 探测任意 LLM provider 的模型可用性（不止 opencode）
#
# 对每个模型发一次最小 chat/completions 补全（"hi", max_tokens=16），
# 报告 ok / 延迟 / HTTP 码 / 错误。数据来源为 DSH settings 里的 llm-pi-ai providers，
# 或命令行显式指定的任意 OpenAI 兼容端点。
#
# 用法：
#   probe-model.sh                                   # 探测 settings 里全部 provider 的全部模型
#   probe-model.sh <provider>                        # 只探某 provider 的全部模型
#   probe-model.sh <provider> <model>                # 只探某个模型
#   probe-model.sh --base-url URL --model ID[,ID...] # 任意 OpenAI 兼容端点（不读 settings）
#   probe-model.sh -h | --help                       # 打印本帮助
#
# 示例：
#   probe-model.sh opencode-go deepseek-v4.1-flash --timeout 30 --max-tokens 8
#   probe-model.sh --base-url https://api.x.ai/v1 --model grok-x --api-key-env XAI_KEY
#   probe-model.sh --settings ~/.dsh/settings.yaml.imported
#
# 选项：
#   --settings PATH   DSH settings YAML；默认 ~/.dsh/settings.yaml，
#                     不存在则回退 ~/.dsh/settings.yaml.imported
#   --base-url URL    手动指定端点（POST <URL>/chat/completions）
#   --api-key-env ENV 手动指定 key 的环境变量名（默认 OPENAI_API_KEY）
#   --api-key KEY     直接给 key（优先级最高，不推荐留在 shell history 里）
#   --model ID[,ID...] 手动指定模型（配合 --base-url）
#   --header 'K: V'   追加自定义请求头（可重复；值里的 {{session}} 会替换成探针会话 id）
#   --timeout N       单请求超时秒数（默认 60）
#   --max-tokens N    补全上限（默认 16）
#
# Key 解析顺序：--api-key > 环境变量 $apiKeyEnv > 运行中 dsh web 进程的 environ
# （老 probe-model.sh 从 /proc/<pid>/environ 取 OPENCODE_API_KEY 的习惯，泛化到任意 key）。
#
# 退出码：全部 ok 为 0，任一失败为 1，配置/环境错误为 2。
set -uo pipefail

die() { echo "error: $*" >&2; exit 2; }

# ---------- 参数 ----------
SETTINGS="${DSH_SETTINGS:-$HOME/.dsh/settings.yaml}"
BASE_URL=""
API_KEY_ENV="OPENAI_API_KEY"
API_KEY=""
MODELS=""
TIMEOUT=60
MAX_TOKENS=16
FILTER_PROVIDER=""
FILTER_MODEL=""
EXTRA_HEADERS=()

while [ $# -gt 0 ]; do
  case $1 in
    --settings)     SETTINGS=$2; shift 2 ;;
    --base-url)     BASE_URL=$2; shift 2 ;;
    --api-key-env)  API_KEY_ENV=$2; shift 2 ;;
    --api-key)      API_KEY=$2; shift 2 ;;
    --model)        MODELS=$2; shift 2 ;;
    --header)       EXTRA_HEADERS+=("$2"); shift 2 ;;
    --timeout)      TIMEOUT=$2; shift 2 ;;
    --max-tokens)   MAX_TOKENS=$2; shift 2 ;;
    -h|--help)      awk 'NR>1 && /^set /{exit} NR>1{sub(/^# ?/,""); print}' "$0"; exit 0 ;;
    -*)             die "未知选项: $1" ;;
    *)
      if [ -z "$FILTER_PROVIDER" ]; then FILTER_PROVIDER=$1
      elif [ -z "$FILTER_MODEL" ]; then FILTER_MODEL=$1
      else die "多余参数: $1"; fi
      shift ;;
  esac
done

# ---------- key 解析 ----------
key_from_running_dsh() { # 从运行中 dsh web 进程 environ 里取指定变量
  local name=$1 pid kc
  for pid in $(pgrep -f 'dsh web|bin\.ts web' 2>/dev/null); do
    kc=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | grep -E "^${name}=" | head -1 | cut -d= -f2-) || true
    [ -n "${kc:-}" ] && { echo "$kc"; return 0; }
  done
  return 1
}

resolve_key() { # $1 = 变量名；输出 key（可能为空）
  local name=$1 out=""
  [ -n "$API_KEY" ] && { echo "$API_KEY"; return 0; }
  eval "out=\${$name:-}"
  if [ -z "$out" ]; then
    out=$(key_from_running_dsh "$name" || true)
  fi
  echo "$out"
}

# ---------- 单模型探测 ----------
probe_one() { # $1=provider $2=baseURL $3=keyEnv $4=model $5=自定义headers("K=V|K2=V2")
  local prov=$1 base=$2 keyenv=$3 model=$4 hdrs=${5:-}
  local key http t body
  key=$(resolve_key "$keyenv")

  local auth=(-H "Authorization: Bearer ${key}")
  [ -z "$key" ] && auth=()

  # 自定义 headers（settings 的 provider.headers 或 --header；{{session}} 已在生成时替换）
  local hargs=() has_session=0 kv
  IFS='|' read -ra _hdrs <<< "$hdrs"
  for kv in "${_hdrs[@]}"; do
    [ -n "$kv" ] || continue
    hargs+=(-H "${kv%%=*}: ${kv#*=}")
    [[ "${kv,,}" == x-opencode-session=* ]] && has_session=1
  done
  # opencode 端点路由要求 x-opencode-session，未显式给则自动注入一个探针会话 id
  if [[ "$base" == *opencode.ai* ]] && [ $has_session -eq 0 ]; then
    hargs+=(-H "x-opencode-session: probe-$(date +%s)-$$")
  fi

  body=$(printf '{"model":"%s","messages":[{"role":"user","content":"hi"}],"max_tokens":%s,"stream":false}' "$model" "$MAX_TOKENS")

  local start end
  start=$(date +%s.%N)
  http=$(curl -sS -m "$TIMEOUT" -o /tmp/.probe-model-body.$$ -w '%{http_code}' \
    -X POST "${base%/}/chat/completions" \
    -H 'Content-Type: application/json' \
    "${auth[@]}" "${hargs[@]}" \
    -d "$body" 2>/tmp/.probe-model-err.$$) || http="ERR"
  end=$(date +%s.%N)
  t=$(awk -v a="$start" -v b="$end" 'BEGIN{printf "%.1f", b-a}')

  local detail
  if [ "$http" = "200" ]; then
    detail=$(python3 -c "
import json
d = json.load(open('/tmp/.probe-model-body.$$'))
c = (d.get('choices') or [{}])[0]
msg = c.get('message') or {}
txt = msg.get('content') or c.get('text') or ''
if not txt and msg.get('reasoning_content'):
    txt = '(reasoning)' + msg['reasoning_content']
print(('ok ' + repr(txt[:24])) if txt else 'ok(空回复)')
" 2>/dev/null || echo "ok(响应解析失败)")
    printf '%-16s %-32s %-6s %5ss  %s\n' "$prov" "$model" "OK" "$t" "$detail"
    rm -f /tmp/.probe-model-body.$$ /tmp/.probe-model-err.$$
    return 0
  else
    detail=$(head -c 160 /tmp/.probe-model-err.$$ 2>/dev/null || true)
    [ -z "$detail" ] && detail=$(head -c 160 /tmp/.probe-model-body.$$ 2>/dev/null | tr '\n' ' ')
    [ -z "$key" ] && detail="无 key($keyenv)；$detail"
    printf '%-16s %-32s %-6s %5ss  %s\n' "$prov" "$model" "FAIL($http)" "$t" "$detail"
    rm -f /tmp/.probe-model-body.$$ /tmp/.probe-model-err.$$
    return 1
  fi
}

# ---------- 目标枚举 ----------
# 输出行：provider<TAB>baseURL<TAB>apiKeyEnv<TAB>model<TAB>headers("K=V|K2=V2")
targets_from_settings() {
  local f=$1
  [ -f "$f" ] || return 1
  python3 - "$f" <<'PY'
import sys
try:
    import yaml
except ImportError:
    sys.stderr.write("需要 python3 + PyYAML 解析 settings；或改用 --base-url 手动模式\n")
    sys.exit(2)
import uuid
data = yaml.safe_load(open(sys.argv[1])) or {}
providers = (data.get('llm-pi-ai') or {}).get('providers') or {}
for name, p in providers.items():
    if not isinstance(p, dict):
        continue
    base = p.get('baseURL') or p.get('baseUrl') or ''
    keyenv = p.get('apiKeyEnv') or 'OPENAI_API_KEY'
    hdrs = p.get('headers') or {}
    if isinstance(hdrs, dict):
        sess = 'probe-' + uuid.uuid4().hex[:12]
        hstr = '|'.join(
            f"{k}={str(v).replace('{{{{session}}}}', sess)}" for k, v in hdrs.items() if v is not None
        )
    else:
        hstr = ''
    models = p.get('models') or []
    for m in models:
        mid = m.get('id') if isinstance(m, dict) else m
        if mid:
            print(f"{name}\t{base}\t{keyenv}\t{mid}\t{hstr}")
PY
}

headers_serialize() { # 把 EXTRA_HEADERS("K: V") 序列化为 "K=V|K2=V2"，替换 {{session}}
  local out="" kv k v sess="probe-$(date +%s)-$$"
  for kv in "${EXTRA_HEADERS[@]}"; do
    k=${kv%%:*}; v=${kv#*:}; k=${k%"${k##*[![:space:]]}"}; v=${v#"${v%%[![:space:]]*}"}
    v=${v//\{\{session\}\}/$sess}
    out="${out:+$out|}$k=$v"
  done
  printf '%s' "$out"
}

targets=""
if [ -n "$BASE_URL" ]; then
  [ -n "$MODELS" ] || die "--base-url 需要配合 --model"
  hstr=$(headers_serialize)
  for m in ${MODELS//,/ }; do
    targets="${targets}manual"$'\t'"${BASE_URL}"$'\t'"${API_KEY_ENV}"$'\t'"${m}"$'\t'"${hstr}"$'\n'
  done
else
  eff_settings=$SETTINGS
  [ -f "$eff_settings" ] || eff_settings="$HOME/.dsh/settings.yaml.imported"
  [ -f "$eff_settings" ] || die "settings 不存在（$SETTINGS），用 --base-url/--model 手动模式"
  echo "# settings: $eff_settings"
  targets=$(targets_from_settings "$eff_settings") || die "解析 settings 失败（缺 PyYAML？）"
  [ -n "$targets" ] || die "settings 里没有 llm-pi-ai.providers 模型"
fi

# 过滤
filtered=""
while IFS=$'\t' read -r prov base keyenv model hdrs; do
  [ -n "$prov" ] || continue
  [ -n "$FILTER_PROVIDER" ] && [ "$prov" != "$FILTER_PROVIDER" ] && continue
  [ -n "$FILTER_MODEL" ] && [ "$model" != "$FILTER_MODEL" ] && continue
  filtered="${filtered}${prov}"$'\t'"${base}"$'\t'"${keyenv}"$'\t'"${model}"$'\t'"${hdrs:-}"$'\n'
done <<< "$targets"

[ -n "$filtered" ] || die "没有匹配的 provider/model（provider=${FILTER_PROVIDER:-*} model=${FILTER_MODEL:-*}）"

# ---------- 执行 ----------
echo "# 探测开始 $(date '+%F %T')  timeout=${TIMEOUT}s"
printf '%-16s %-32s %-6s %6s  %s\n' "PROVIDER" "MODEL" "状态" "延迟" "详情"
printf '%s\n' "--------------------------------------------------------------------------------"

fail=0
while IFS=$'\t' read -r prov base keyenv model hdrs; do
  [ -n "$prov" ] || continue
  probe_one "$prov" "$base" "$keyenv" "$model" "${hdrs:-}" || fail=1
done <<< "$filtered"

echo "--------------------------------------------------------------------------------"
[ $fail -eq 0 ] && echo "全部通过" || echo "存在失败项"
exit $fail
