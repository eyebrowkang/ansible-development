#!/usr/bin/env bash
# Release PR 流程的共用逻辑：release-prepare.yml、release.yml、pr-checks.yml 都调用它。
# 说明见 scenarios/release.md。复制到 .forgejo/release.sh，并 chmod +x。
#
# 本地也能跑（要装 git-cliff，在仓库根目录运行）：
#   .forgejo/release.sh changes v1.3.0     预览 v1.3.0 的 Changes
#   .forgejo/release.sh check v1.3.0       检查 CHANGELOG.md 里 v1.3.0 的章节
#
# 一个仓库里有多条发布线（各自打 builder/v1.2.0、image/v2.0.0 这样的 tag）时加一个 .forgejo/release-lines，
# 下面的 VERSION 就写完整的 tag（builder/v1.3.0）。没有这个文件就只有一条线：tag vX.Y.Z、CHANGELOG.md、所有提交。
# 格式见 use_line。
#
# 子命令：
#   validate VERSION              版本号格式对、tag 不存在、大于现有所有版本 tag（含 rc）。要 dpkg（CI 镜像里有）
#   changes VERSION [REF]         打印 Changes（git-cliff）。范围 = 上一个版本 tag .. REF（默认 HEAD）
#   upsert  VERSION [REF] [FROM]  在 CHANGELOG.md 里写入 VERSION 的章节：Changes 重新生成；人写部分依次取
#                                 FROM 文件里的同名章节（旧的 release 分支）、现有章节，都没有就放 TODO 占位
#   check   VERSION [REF]         检查章节：Summary、Upgrade Notes 已填写，Changes 和重新生成的一致
#   notes   VERSION               打印章节正文（不含 "## vX.Y.Z" 标题），作为 release 正文
#   changelog VERSION             打印这个版本所在的 CHANGELOG 文件
#   untagged [BEFORE]             打印最上面的版本章节还没有 tag 的版本（没有就不输出）；给了 BEFORE 就只看
#                                 BEFORE..HEAD 改过 CHANGELOG 的线
#   install-cliff                 CI 用：下载 $GIT_CLIFF_VERSION 版 git-cliff，校验 sha512 后安装
#                                 （版本写在 release-prepare.yml 和 pr-checks.yml，两处要一致，Renovate 会一起改）
set -euo pipefail
shopt -s inherit_errexit

CHANGELOG=CHANGELOG.md
LINES_FILE=${LINES_FILE:-.forgejo/release-lines}
PREFIX=           # 当前发布线的 tag 前缀：空，或者 "builder/"
PATHS=()          # 当前发布线传给 git-cliff 的 --include-path / --exclude-path
HEADINGS="Summary / Upgrade Notes 里不要用 '## ' 标题（会被当成下一个版本），用 '####' 或更低级"
export RUST_LOG=${RUST_LOG:-warn}   # git-cliff 默认往 stderr 打 INFO 日志

die() { echo "::error::$*" >&2; exit 1; }
trim() { awk 'NF { for (; n > 0; n--) print ""; f = 1; print; next } f { n++ }'; }   # 去掉首尾空行
no_crlf() { if [ -f "$CHANGELOG" ] && grep -q $'\r' "$CHANGELOG"; then die "$CHANGELOG 是 CRLF 换行，先转成 LF"; fi; }

# lines：.forgejo/release-lines 去掉注释和空行；没有这个文件就是一条没有前缀的线。
lines() { if [ -f "$LINES_FILE" ]; then sed 's/#.*//' "$LINES_FILE" | awk 'NF'; else echo '- CHANGELOG.md'; fi; }

# use_line TAG：按 tag 前缀选发布线，设置 PREFIX、CHANGELOG、PATHS。.forgejo/release-lines 一行一条线：
#   线名  CHANGELOG 文件  [路径…]
#   线名：tag 前缀，builder → builder/vX.Y.Z；- 表示没有前缀的 vX.Y.Z。只用小写字母、数字、下划线
#         （模板用"tag 里有 -"判断预发布）
#   路径：Changes 只列改到这些路径的提交（git-cliff 的 glob，例如 images/builder/**）；! 开头是排除；不写就是所有提交
use_line() {
  local name=- n f p rest
  [[ $1 != */* ]] || name=${1%/*}
  while read -r n f rest; do
    [ "$n" = "$name" ] || continue
    [[ $n == - || $n =~ ^[a-z0-9_]+$ ]] || die "$LINES_FILE：线名只用小写字母、数字、下划线：'$n'"
    [ -n "$f" ] || die "$LINES_FILE：'$n' 没写 CHANGELOG 文件"
    CHANGELOG=$f; PREFIX=; PATHS=()
    [ "$n" = - ] || PREFIX=$n/
    set -f   # 路径里的 * 是给 git-cliff 的，不要在这里展开
    for p in $rest; do
      case $p in '!'*) PATHS+=(--exclude-path "${p#!}") ;; *) PATHS+=(--include-path "$p") ;; esac
    done
    set +f
    return
  done < <(lines)
  die "没有这条发布线：'$1'（$LINES_FILE 里有：$(lines | awk '{ printf "%s ", $1 }')，- 表示没有前缀）"
}

# section FILE VERSION：从 "## VERSION" 到下一个 "## " 之前（含标题行）。没有就输出空。
section() { [ -f "$1" ] || return 0; awk -v v="$2" '/^## / { if (f) exit; f = ($2 == v) } f' "$1"; }
# 人写部分（到 "### Changes" 为止）和生成部分（之后）。读完整个输入，不提前退出：管道上游写大章节时不会 SIGPIPE。
human() { awk '!f { print } /^### Changes[[:space:]]*$/ { f = 1 }'; }
generated() { awk 'f { print } /^### Changes[[:space:]]*$/ { f = 1 }'; }
subsection() { awk -v h="### $1" '/^### / { l = $0; sub(/[[:space:]]+$/, "", l); if (f) exit; f = (l == h); next } f' | trim; }

deb() { local x=${1#v}; echo "${x//-/\~}"; }   # 比较用：dpkg 规则里 ~ 排在最前，1.3.0~rc.1 < 1.3.0

# 下面这些函数的 VERSION 都不带前缀（v1.3.0），完整的 tag 是 $PREFIX$v。
validate() {
  local v=$1 t max=
  [[ $v =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.]+)?$ ]] ||
    die "版本号写成 ${PREFIX}vX.Y.Z 或 ${PREFIX}vX.Y.Z-rc.N：'$PREFIX$v'"
  if git rev-parse -q --verify "refs/tags/$PREFIX$v" >/dev/null; then die "tag $PREFIX$v 已经存在"; fi
  for t in $(git tag -l "${PREFIX}v[0-9]*"); do
    t=${t#"$PREFIX"}
    [[ $t =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || continue
    if [ -z "$max" ] || dpkg --compare-versions "$(deb "$t")" gt "$(deb "$max")"; then max=$t; fi
  done
  if [ -n "$max" ] && ! dpkg --compare-versions "$(deb "$v")" gt "$(deb "$max")"; then
    die "$PREFIX$v 要大于现有最大的版本 $PREFIX$max"
  fi
}

# prev_tag VERSION REF：沿提交历史往回最近的版本 tag。不按时间挑：维护分支、重跑旧版本都不会拿错。
# 正式版跳过预发布：v1.2.0 从 v1.1.0 算起，包含 rc 里已经出现过的提交。
prev_tag() {
  local ex=(--exclude "$PREFIX$1")
  [[ $1 == *-* ]] || ex+=(--exclude "${PREFIX}v*-*")
  # 只认本线的 vX.Y.Z[-...]：其他 tag（v1、别的线的 image/v1.0.0）不算版本边界。
  git describe --tags --abbrev=0 --match "${PREFIX}v[0-9]*.[0-9]*.[0-9]*" "${ex[@]}" "$2" 2>/dev/null || true
}

changes() {
  local v=$1 ref prev
  ref=$(git rev-parse --verify "${2:-HEAD}^{commit}")
  prev=$(prev_tag "$v" "$ref")
  # --tag-pattern 不匹配任何 tag：范围里的提交（包括已经发过的 rc）都算这一个版本，不按 tag 拆开。
  git cliff --tag-pattern '^$' --strip all "${PATHS[@]}" -- "${prev:+$prev..}$ref" | trim
}

upsert() {
  local v=$1 ref=${2:-HEAD} from=${3:-} chg head="" tmp
  no_crlf
  chg=$(changes "$v" "$ref")
  [ -n "$chg" ] || die "$PREFIX$v：上一个版本之后没有可以列出的提交"
  [ -z "$from" ] || head=$(section "$from" "$v" | human)
  [ -n "$head" ] || head=$(section "$CHANGELOG" "$v" | human)
  if [ -z "$head" ]; then
    head=$(printf '%s\n' "## $v" '' '### Summary' '' \
      'TODO: what this release does and why, written for users.' '' \
      '### Upgrade Notes' '' \
      'TODO: what users must do when upgrading (config, migrations, compatibility). Write "None." if nothing.' '' \
      '### Changes')
  fi
  [[ $(tail -n 1 <<<"$head") =~ ^'### Changes'[[:space:]]*$ ]] || die "$v 的章节里找不到 '### Changes'。$HEADINGS"
  tmp=$(mktemp -d)
  printf '%s\n\n%s\n' "$head" "$chg" > "$tmp/section"
  if [ -n "$(section "$CHANGELOG" "$v")" ]; then       # 已有章节：原地替换
    awk -v v="$v" -v s="$tmp/section" '
      /^## / { skip = 0; if ($2 == v) { while ((getline l < s) > 0) print l; print ""; skip = 1; next } }
      !skip' "$CHANGELOG"
  elif [ -s "$CHANGELOG" ]; then                       # 新章节：插在第一个版本章节前面（[Unreleased] 之类留在上面）
    awk -v s="$tmp/section" '
      function put() { if (!blank) print ""; while ((getline l < s) > 0) print l; print ""; done = 1 }
      BEGIN { blank = 1 }
      !done && /^## \[?v?[0-9]/ { put() }
      { print; blank = (NF == 0) }
      END { if (!done) put() }' "$CHANGELOG"
  else
    printf '# Changelog\n\n'; cat "$tmp/section"
  fi | trim > "$tmp/out"
  mkdir -p "$(dirname "$CHANGELOG")"
  mv "$tmp/out" "$CHANGELOG"; rm -rf "$tmp"
}

check() {
  local v=$1 ref=${2:-HEAD} sec h want got rc=0 s
  no_crlf
  sec=$(section "$CHANGELOG" "$v")
  [ -n "$sec" ] || die "$CHANGELOG 里没有 '## $v' 章节"
  h=$(human <<<"$sec")
  grep -Eq '^### Changes[[:space:]]*$' <<<"$h" || die "$v 的章节里找不到 '### Changes'。$HEADINGS"
  for s in Summary 'Upgrade Notes'; do
    [ -n "$(subsection "$s" <<<"$h")" ] || { echo "::error::$v 的 '### $s' 缺少或为空"; rc=1; }
  done
  if grep -n '^TODO:' <<<"$h"; then echo "::error::$v 的 Summary / Upgrade Notes 还有 TODO 没填"; rc=1; fi
  want=$(changes "$v" "$ref")
  got=$(generated <<<"$sec" | trim)
  if [ "$want" != "$got" ]; then
    echo "::error::$v 的 Changes 和重新生成的不一致（- 是文件里的，+ 是应该有的）。常见原因：Release PR 开出来之后" \
      "main 又合进了提交，或者手改了 Changes：重新运行 release-prepare（同一个版本号）刷新，人写的部分会保留。" \
      "多出一条 Release PR 自己的提交：PR 里改了 CHANGELOG.md 以外的文件，这些改动要走单独的 PR。"
    diff -u --label CHANGELOG.md --label regenerated <(echo "$got") <(echo "$want") || true
    rc=1
  fi
  return $rc
}

notes() {
  local sec
  no_crlf
  sec=$(section "$CHANGELOG" "$1")
  [ -n "$sec" ] || die "$CHANGELOG 里没有 '## $1' 章节：发版要走 release-prepare（scenarios/release.md）"
  tail -n +2 <<<"$sec" | trim
}

untagged() {
  local before=${1:-} n f rest v found=()
  while read -r n f rest; do
    [ -f "$f" ] || continue
    if [ -n "$before" ] && git cat-file -e "$before^{commit}" 2>/dev/null && git diff --quiet "$before" HEAD -- "$f"; then continue; fi
    v=$(awk '!v && /^## v[0-9]/ { v = $2 } END { print v }' "$f")
    [ -n "$v" ] || continue
    [ "$n" = - ] || v=$n/$v
    git rev-parse -q --verify "refs/tags/$v" >/dev/null || found+=("$v")
  done < <(lines)
  [ ${#found[@]} -le 1 ] || die "一次推送里有多条线的新版本：${found[*]}。一个 Release PR 只发一条线"
  echo "${found[@]}"
}

install_cliff() {
  : "${GIT_CLIFF_VERSION:?GIT_CLIFF_VERSION 没设}"
  local f=git-cliff-$GIT_CLIFF_VERSION-x86_64-unknown-linux-musl.tar.gz d
  local u=https://github.com/orhun/git-cliff/releases/download/v$GIT_CLIFF_VERSION/$f
  d=$(mktemp -d)
  (cd "$d" && curl -fsSLO "$u" && curl -fsSL "$u.sha512" | sha512sum -c - >/dev/null && tar -xzf "$f" --strip-components=1)
  install "$d/git-cliff" /usr/local/bin/ && rm -rf "$d"
}

cmd=${1:-}; shift || true
case $cmd in
  validate|changes|upsert|check|notes|changelog)
    [ -n "${1:-}" ] || die "$cmd 要写版本号"
    use_line "$1"; v=${1##*/}; shift
    if [ "$cmd" = changelog ]; then echo "$CHANGELOG"; else "$cmd" "$v" "$@"; fi ;;
  untagged) untagged "$@" ;;
  install-cliff) install_cliff ;;
  *) sed -n '2,/^set -euo/p' "$0" | sed '$d'; exit 2 ;;
esac
