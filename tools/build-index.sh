#!/usr/bin/env bash
# 法令名の索引（index/）を作り直す。分類ごとに1ファイル、法令の種類ごとに五十音順で並べる。
# GitHub はフォークをコード検索の対象にしないため、ブラウザではこの索引から法令を探す。
#
#   bash tools/build-index.sh
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

OUT="index"
# 法令データに含まれる最新の施行日（索引は作業中のファイルから作るので、ファイルから求める）
data_date="$(grep -rhE '^  enforced: "?[0-9]{4}-[0-9]{2}-[0-9]{2}' laws | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | LC_ALL=C sort | tail -n 1 || true)"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# 1行 = 1法令: 分類, 種類の並び順, 種類名, よみ, 題名, 法令番号, 略称, パス, 廃止
find laws -name '*.md' -print0 | LC_ALL=C sort -z | xargs -0 awk '
  function val(s) { sub(/^ *[a-z_]+: */, "", s); if (s ~ /^".*"$/) s = substr(s, 2, length(s) - 2); return s }
  function emit() {
    if (path == "") return
    split(ty, tys, ",")
    t1 = tys[1]
    order = (t1 in ORD) ? ORD[t1] : 9
    label = (t1 in LBL) ? LBL[t1] : t1
    printf "%s\t%d\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", (cat == "" ? "分類なし" : cat), order, label, kana, title, num, ab, path, rep
    path = ""
  }
  BEGIN {
    ORD["Constitution"] = 1; LBL["Constitution"] = "憲法"
    ORD["Act"] = 2; LBL["Act"] = "法律"
    ORD["CabinetOrder"] = 3; LBL["CabinetOrder"] = "政令"
    ORD["ImperialOrder"] = 4; LBL["ImperialOrder"] = "勅令"
    ORD["MinisterialOrdinance"] = 5; LBL["MinisterialOrdinance"] = "府省令"
    ORD["Rule"] = 6; LBL["Rule"] = "規則"
  }
  FNR == 1 { emit(); inf = 0; title = kana = num = ab = ty = cat = rep = ""; path = FILENAME }
  $0 == "---" { inf++; if (inf == 2) nextfile; next }
  inf != 1 { next }
  /^title: / { title = val($0) }
  /^title_kana: / { kana = val($0) }
  /^law_num: / { num = val($0) }
  /^abbrev: / { ab = val($0) }
  /^law_type: / { ty = val($0) }
  /^category: / { cat = val($0) }
  /^repealed:/ { rep = "廃止" }
  END { emit() }
' > "$tmp"

rm -rf "$OUT"
mkdir -p "$OUT"

total="$(wc -l < "$tmp" | tr -d ' ')"

# 分類ごとのファイル
LC_ALL=C sort -t $'\t' -k1,1 -k2,2n -k4,4 "$tmp" | awk -F'\t' -v out="$OUT" -v date="$data_date" '
  function header(c, f) {
    printf "# %s\n\n", c > f
    printf "[索引のトップへ戻る](README.md)\n\n" > f
    printf "法令名で探すときは、ブラウザのページ内検索（Cmd+F / Ctrl+F）を使います。" > f
    printf "データは %s 施行の改正まで反映しています。\n", date > f
  }
  {
    f = out "/" $1 ".md"
    if ($1 != prevc) { if (prevf != "") close(prevf); header($1, f); prevc = $1; prevt = ""; prevf = f }
    if ($3 != prevt) { printf "\n## %s\n\n", $3 > f; prevt = $3 }
    line = sprintf("- [%s](../%s)", $5, $8)
    if ($6 != "") line = line sprintf("（%s）", $6)
    if ($7 != "") { ab = $7; gsub(/,/, "、", ab); line = line sprintf(" 略称: %s", ab) }
    if ($9 != "") line = line sprintf(" ［%s］", $9)
    print line > f
  }'

# トップ（分類の一覧）
{
  echo "# 法令名の索引"
  echo
  echo "e-Gov 法令検索の全法令（${total} 件）を、分類ごとに五十音順で並べた索引です。"
  echo "データは ${data_date} 施行の改正まで反映しています。"
  echo "このファイルは \`tools/build-index.sh\` で作り直します。"
  echo
  echo "| 分類 | 件数 |"
  echo "| --- | ---: |"
  cut -f1 "$tmp" | LC_ALL=C sort | uniq -c | sort -rn | awk '{ printf "| [%s](%s.md) | %d |\n", $2, $2, $1 }'
} > "$OUT/README.md"

echo "索引を作りました: $OUT/（${total} 件、${data_date} 施行分まで）"
