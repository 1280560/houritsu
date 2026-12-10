#!/usr/bin/env bash
# このフォークの法令データを、元リポジトリ（Kohei-Wada/houritsu）の最新版にそろえる。
#
#   bash tools/update-snapshot.sh         手元の main を最新化する（GitHub にはまだ反映しない）
#   bash tools/update-snapshot.sh --push  最新化して GitHub のフォークにも反映する
#
# 元リポジトリは毎日、履歴全体を作り直して force-push している。そのため、元の最新版の上に
# このフォーク独自のコミット（メッセージが「[fork]」で始まるもの）を付け直し（rebase）、
# 法令名索引を作り直す。改正ごとの履歴（git log）は元リポジトリと同じ形で残る。
set -euo pipefail

UPSTREAM_URL="${HOURITSU_UPSTREAM_URL:-https://github.com/Kohei-Wada/houritsu.git}"
UPSTREAM_REF="refs/houritsu/upstream-main"

push=0
for arg in "$@"; do
  case "$arg" in
    --push) push=1 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "不明なオプションです: $arg" >&2; exit 2 ;;
  esac
done

cd "$(git rev-parse --show-toplevel)"

# 法令データに含まれる最新の施行日（履歴の深さに左右されないよう、データ自体から求める）
latest_enforced() {
  git grep -h -E '^  enforced: "?[0-9]{4}-[0-9]{2}-[0-9]{2}' "$1" -- laws \
    | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | LC_ALL=C sort | tail -n 1 || true
}

if [ "$(git symbolic-ref --short HEAD 2>/dev/null || true)" != "main" ]; then
  echo "main ブランチで実行してください。" >&2
  exit 1
fi
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "コミットしていない変更があります。先にコミットするか元に戻してください。" >&2
  exit 1
fi

# 浅いクローン（--depth）だと、元リポジトリ由来のコミットとフォーク独自のコミットの境目が分からない
if [ "$(git rev-parse --is-shallow-repository)" = "true" ]; then
  echo "履歴をすべて取得しています..."
  git fetch --quiet --unshallow origin
fi

# フォーク独自でない最新のコミット = 前回そろえた時点の元リポジトリの先頭
base="$(git log -1 --format=%H --invert-grep --grep='^\[fork\]' HEAD)"
if [ -z "$base" ]; then
  echo "元リポジトリ由来のコミットが見つかりません。" >&2
  exit 1
fi

echo "元リポジトリの最新版を取得しています..."
git fetch --quiet --no-tags "$UPSTREAM_URL" "+main:$UPSTREAM_REF"

if [ "$(git rev-parse "$base^{tree}")" = "$(git rev-parse "$UPSTREAM_REF^{tree}")" ]; then
  echo "すでに最新です（$(latest_enforced "$UPSTREAM_REF") 施行の改正まで反映）。"
  exit 0
fi

before="$(latest_enforced "$base")"
after="$(latest_enforced "$UPSTREAM_REF")"
changed="$(git diff --name-only --no-renames "$base" "$UPSTREAM_REF" -- laws | wc -l | tr -d ' ')"

echo "フォーク独自のコミットを最新版の上に付け直しています..."
git rebase --quiet --onto "$UPSTREAM_REF" "$base" main

bash tools/build-index.sh
git add index
if ! git diff --cached --quiet; then
  git commit --quiet -m "[fork] 法令名索引を更新（${after} 施行分まで）"
fi

echo "最新化しました: ${before} → ${after} 施行分まで（変わった法令 ${changed} 件）"

if [ "$push" -eq 1 ]; then
  git push --quiet --force-with-lease origin main
  echo "GitHub のフォークに反映しました。"
else
  echo "GitHub に反映するには: git push --force-with-lease origin main"
fi
