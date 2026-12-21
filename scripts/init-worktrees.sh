#!/usr/bin/env bash
# init-worktrees.sh — 初始化 git worktree 目录布局
#
# 布局（对齐 ~/dsh-worktree-init 的习惯）：
#   <dir>/
#     .bare/             # bare 仓库（git 目录本体）
#     worktrees/<name>/  # 各分支的 worktree 检出
#
# 用法：
#   init-worktrees.sh <dir> <repo-url|本地仓库路径> [<worktree-spec>...]
#   init-worktrees.sh <dir> --add <worktree-spec>...      # 给已有布局追加 worktree
#   init-worktrees.sh -h | --help                         # 打印本帮助
#
# worktree-spec：<分支名>  或  <目录名>:<分支名>
#   - 本地分支已存在            → 直接挂 worktree
#   - 仅 origin/<分支> 存在     → 以 -b <分支> origin/<分支> 创建
#   - 都不存在                  → 报错跳过（不影响其余 spec）
# 未给 spec 时：建默认分支（origin/HEAD → main → master）的 worktree，目录名 = 分支名。
#
# 示例：
#   # 新布局：clone 成 .bare，建默认分支 worktree
#   init-worktrees.sh ~/proj-x git@github.com:you/proj-x.git
#   # 指定分支建 worktree（目录名默认 = 分支名；可用 名:分支 改名）
#   init-worktrees.sh ~/proj-x git@github.com:you/proj-x.git main dev fx:feature-x
#   # 已有布局追加
#   init-worktrees.sh ~/proj-x --add hotfix
#
# 幂等：已存在的 worktree 自动跳过；重复执行安全。
# 退出码：全部成功 0；有 spec 失败 1；参数/环境错误 1。
set -uo pipefail

die() { echo "error: $*" >&2; exit 1; }

# 打印头部注释（到 set 行为止），文档与脚本不重复维护
print_help() { awk 'NR>1 && /^set /{exit} NR>1{sub(/^# ?/,""); print}' "$0"; }

usage() { print_help; exit 1; }

case "${1:-}" in -h|--help) print_help; exit 0 ;; esac
[ $# -ge 1 ] || usage
dir=$1; shift

bare="$dir/.bare"
wtroot="$dir/worktrees"

# ---------- 工具 ----------
bare_git() { git --git-dir="$bare" "$@"; }

abs() { # 尽量转绝对路径（目录可能尚不存在，用 cd 父目录法）
  local p=$1
  case $p in
    /*) echo "$p" ;;
    *)  echo "$PWD/${p#./}" ;;
  esac
}

default_branch() {
  local b
  b=$(bare_git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||') || true
  if [ -n "${b:-}" ]; then echo "$b"; return; fi
  for b in main master; do
    if bare_git show-ref --verify --quiet "refs/heads/$b"; then echo "$b"; return; fi
    if bare_git show-ref --verify --quiet "refs/remotes/origin/$b"; then echo "$b"; return; fi
  done
  # 兜底：第一个本地分支
  bare_git for-each-ref --format='%(refname:short)' --count=1 refs/heads/
}

add_worktree() {
  local spec=$1 name branch
  if [[ $spec == *:* ]]; then name=${spec%%:*}; branch=${spec#*:}; else name=$spec; branch=$spec; fi
  [ -n "$name" ] && [ -n "$branch" ] || die "非法 worktree-spec: $spec"

  if [ -e "$wtroot/$name" ]; then
    echo "skip: worktrees/$name 已存在"
    return 0
  fi

  local target; target=$(abs "$wtroot/$name")
  if bare_git show-ref --verify --quiet "refs/heads/$branch"; then
    bare_git worktree add "$target" "$branch" || {
      echo "error: worktrees/$name 创建失败（分支 $branch 可能已被其它 worktree 检出，git 不允许同分支双检出；可改用 目录名:新分支名）" >&2
      return 1
    }
  elif bare_git show-ref --verify --quiet "refs/remotes/origin/$branch"; then
    bare_git worktree add -b "$branch" "$target" "origin/$branch" || {
      echo "error: worktrees/$name 创建失败" >&2
      return 1
    }
  else
    echo "error: 分支 $branch 不存在（本地与 origin 均无），跳过" >&2
    return 1
  fi
  echo "ok: worktrees/$name ← $branch"
}

# ---------- 主流程 ----------
specs=()
if [ "${1:-}" = "--add" ]; then
  shift
  [ -d "$bare" ] || die "$dir/.bare 不存在，无法 --add"
  specs=("$@")
else
  [ $# -ge 1 ] || usage
  src=$1; shift
  specs=("$@")

  if [ ! -d "$bare" ]; then
    # URL（scheme://、git@host:path、ssh://）交给 git clone 校验；本地路径才用 -e
    case "$src" in
      *://*|git@*:*|ssh://*) ;;
      *) [ -e "$src" ] || die "源不存在: $src（本地路径或 git URL）" ;;
    esac
    mkdir -p "$(abs "$dir")"
    echo "clone: $src → $bare"
    git clone --bare "$src" "$bare" || die "clone 失败"
    # 让后续 fetch 维护 refs/remotes/origin/*（worktree 新分支要用）
    bare_git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
    bare_git fetch --prune
  else
    echo "skip: $bare 已存在，直接补 worktree"
  fi
fi

mkdir -p "$wtroot"

if [ ${#specs[@]} -eq 0 ]; then
  b=$(default_branch)
  [ -n "$b" ] || die "无法确定默认分支"
  echo "默认分支: $b"
  specs=("$b")
fi

rc=0
for s in "${specs[@]}"; do
  add_worktree "$s" || rc=1
done

echo "---"
bare_git worktree list
exit $rc
