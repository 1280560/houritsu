#!/usr/bin/env bash
# 元リポジトリ（Kohei-Wada/houritsu）の最新版と、このフォークの法令データを比べる。
# その月に初めて実行したときだけ確認し、変わった法令の一覧を update-reports/YYYY-MM.md に書き出す。
#
#   bash tools/check-updates.sh              今月まだ確認していなければ確認してコミットする
#   bash tools/check-updates.sh --force      今月確認済みでも確認し直す
#   bash tools/check-updates.sh --no-commit  ファイルは書くがコミットしない
#
# このフォークの法令データは書き換えない（最新化は tools/update-snapshot.sh）。
set -euo pipefail

UPSTREAM_URL="${HOURITSU_UPSTREAM_URL:-https://github.com/Kohei-Wada/houritsu.git}"
UPSTREAM_REF="refs/houritsu/upstream-main"
STAMP_FILE=".update-check"
REPORT_DIR="update-reports"

force=0
commit=1
for arg in "$@"; do
  case "$arg" in
    --force) force=1 ;;
    --no-commit) commit=0 ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "不明なオプションです: $arg" >&2; exit 2 ;;
  esac
done

cd "$(git rev-parse --show-toplevel)"

month="$(TZ=Asia/Tokyo date +%Y-%m)"
today="$(TZ=Asia/Tokyo date +%Y-%m-%d)"
report="$REPORT_DIR/$month.md"

last=""
if [ -f "$STAMP_FILE" ]; then
  last="$(head -n 1 "$STAMP_FILE" | tr -d '[:space:]')"
fi
if [ "$force" -eq 0 ] && [ "$last" = "$month" ]; then
  echo "今月（$month）は確認済みです。結果: $report"
  exit 0
fi

echo "元リポジトリの最新版を取得しています..."
git fetch --quiet --no-tags "$UPSTREAM_URL" "+main:$UPSTREAM_REF"

# 法令データに含まれる最新の施行日（履歴の深さに左右されないよう、データ自体から求める）
latest_enforced() {
  git grep -h -E '^  enforced: "?[0-9]{4}-[0-9]{2}-[0-9]{2}' "$1" -- laws \
    | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | LC_ALL=C sort | tail -n 1 || true
}

fork_date="$(latest_enforced HEAD)"
upstream_date="$(latest_enforced "$UPSTREAM_REF")"

# 法令ファイルのフロントマターから「題名・分類・改正法令名・施行日・法令番号」を取り出す
# （空の項目がずれないよう、区切りはタブではなく \037 を使う）
meta() {
  git show "$1:$2" 2>/dev/null | awk '
    function val(s) { sub(/^ *[a-z_]+: */, "", s); if (s ~ /^".*"$/) s = substr(s, 2, length(s) - 2); return s }
    NR == 1 && $0 != "---" { exit }
    NR > 1 && $0 == "---" { exit }
    /^[a-z_]+:/ { inam = 0 }
    /^title: / { t = val($0) }
    /^law_num: / { n = val($0) }
    /^category: / { c = val($0) }
    /^amendment:/ { inam = 1; next }
    inam && /^  title: / { at = val($0) }
    inam && /^  enforced: / { en = val($0) }
    END { printf "%s\037%s\037%s\037%s\037%s\n", t, c, at, en, n }'
}

tmp="$(mktemp)"
trap 'rm -f "$tmp" "$tmp.sorted"' EXIT

git diff --name-status --no-renames HEAD "$UPSTREAM_REF" -- laws | while IFS=$'\t' read -r status path; do
  case "$status" in
    A) kind="新規"; rev="$UPSTREAM_REF" ;;
    M) kind="改正"; rev="$UPSTREAM_REF" ;;
    D) kind="廃止"; rev="HEAD" ;;
    *) kind="$status"; rev="$UPSTREAM_REF" ;;
  esac
  IFS=$'\037' read -r title category amend enforced lawnum < <(meta "$rev" "$path")
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${category:-分類なし}" "$kind" "$title" "$lawnum" "$amend" "$enforced" "$path" >> "$tmp"
done

LC_ALL=C sort -t $'\t' -k1,1 -k2,2 -k3,3 "$tmp" > "$tmp.sorted"

total="$(wc -l < "$tmp.sorted" | tr -d ' ')"
n_mod="$(awk -F'\t' '$2 == "改正"' "$tmp.sorted" | wc -l | tr -d ' ')"
n_add="$(awk -F'\t' '$2 == "新規"' "$tmp.sorted" | wc -l | tr -d ' ')"
n_del="$(awk -F'\t' '$2 == "廃止"' "$tmp.sorted" | wc -l | tr -d ' ')"

mkdir -p "$REPORT_DIR"
{
  echo "# 法令データの更新確認（$month）"
  echo
  echo "- 確認日: $today"
  echo "- このフォークの法令データ: ${fork_date:-不明} 施行の改正まで反映"
  echo "- 元リポジトリの最新版: ${upstream_date:-不明} 施行の改正まで反映"
  echo "- 変わった法令: ${total} 件（改正 ${n_mod} / 新規 ${n_add} / 廃止・削除 ${n_del}）"
  echo
  if [ "$total" -eq 0 ]; then
    echo "このフォークの法令データは、元リポジトリの最新版と同じです。"
  else
    echo "このフォークを最新にするには \`bash tools/update-snapshot.sh --push\` を実行します。"
    echo "一覧の「改正法令」は、その法令を最後に改正した法令です（最新版の時点）。"
    echo
    echo "## 分類別の件数"
    echo
    echo "| 分類 | 件数 |"
    echo "| --- | ---: |"
    cut -f1 "$tmp.sorted" | uniq -c | sort -rn | awk '{ printf "| %s | %d |\n", $2, $1 }'
    echo
    echo "## 一覧（分類順）"
    awk -F'\t' '
      $1 != prev { printf "\n### %s\n\n", $1; prev = $1 }
      {
        line = sprintf("- [%s] %s", $2, $3)
        if ($4 != "") line = line sprintf("（%s）", $4)
        if ($2 != "廃止" && $5 != "") line = line sprintf(" ← %s", $5)
        if ($2 != "廃止" && $6 != "") line = line sprintf("（施行 %s）", $6)
        line = line sprintf(" `%s`", $7)
        print line
      }' "$tmp.sorted"
  fi
} > "$report"

printf '%s\n' "$month" > "$STAMP_FILE"

echo "確認しました: 変わった法令 ${total} 件（改正 ${n_mod} / 新規 ${n_add} / 廃止・削除 ${n_del}）"
echo "このフォーク: ${fork_date:-不明} 施行分まで / 元リポジトリ: ${upstream_date:-不明} 施行分まで"
if [ "$total" -gt 0 ]; then
  echo "分類別（上位）:"
  cut -f1 "$tmp.sorted" | uniq -c | sort -rn | head -n 10 | awk '{ printf "  %s %d件\n", $2, $1 }'
fi
echo "結果: $report"

if [ "$commit" -eq 1 ]; then
  git add "$STAMP_FILE" "$report"
  if ! git diff --cached --quiet; then
    if [ -z "$(git config user.email || true)" ]; then
      git -c user.name="houritsu-fork" -c user.email="houritsu-fork@users.noreply.github.com" \
        commit --quiet -m "[fork] 法令データの更新確認（$month）"
    else
      git commit --quiet -m "[fork] 法令データの更新確認（$month）"
    fi
    echo "コミットしました。GitHub に反映するには: git push origin main"
  fi
fi
