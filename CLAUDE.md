# CLAUDE.md

このリポジトリは [Kohei-Wada/houritsu](https://github.com/Kohei-Wada/houritsu)（e-Gov 法令検索の全法令を、
改正法令の施行1件 = 1コミットの git 履歴にしたもの。データは CC BY 4.0）のフォークである。
持ち主が法令の内容を確認するために使う。データの構成と git での調べ方の基本は `AGENTS.md`
（元リポジトリが生成するファイル）を読むこと。

## 使い始めに必ずやること：月に1回の更新確認

このリポジトリで法令を調べる前に、まず次を実行する。

```sh
bash tools/check-updates.sh
```

- 今月すでに確認済みなら「確認済み」と出て終わる。そのまま調べ物に進む。
- 今月初めてなら、元リポジトリの最新版と比べて変わった法令を `update-reports/YYYY-MM.md` に書き出し、
  `.update-check` を今月に更新してコミットする。続けて `git push origin main` で GitHub に反映する
  （反映しないと、次の会話でもう一度確認が走る。push できない環境なら、そのことを伝えて先に進む）。
- 結果は持ち主に3〜5行で伝える：変わった法令の件数、このフォークと最新版それぞれの反映日、
  陸運・道路・都市計画・地方自治・地方財政・観光の分類で変わった主な法令、今回調べる法令が含まれるかどうか。
- 最新化するかどうかは持ち主に選択式で聞く（質問ツールがあれば使い、「最新化する」をおすすめにする）。
  最新化を選んだら `bash tools/update-snapshot.sh --push` を実行する。選ばなければフォーク時点のデータのまま使う。

## 法令の探し方

- 題名で探す：`git grep -l '^title: .*地域公共交通' -- laws`（略称は `'^abbrev: .*…'`）
- 分類ごとの一覧：`index/<分類>.md`（例：`index/陸運.md`）
- 条文を読む：見出しは `### 第○条（…）` の形。`grep -n` で条の位置を探し、必要な範囲だけ読む。
  1MB を超える法令（租税特別措置法など）もあるので、ファイル全体を読み込まない。
- 改正の履歴：`git log --follow -p -- <ファイル>`。浅いクローンなら先に `git fetch --unshallow origin`。
- 公布済みで未施行の改正：このフォークには `upcoming` ブランチがないので、元リポジトリから取る。

  ```sh
  git fetch https://github.com/Kohei-Wada/houritsu.git +upcoming:refs/houritsu/upstream-upcoming
  git diff HEAD refs/houritsu/upstream-upcoming -- <ファイル>
  ```

## 調べた法令が「変わった法令」に入っていたとき

このフォークの条文は古い。`refs/houritsu/upstream-main`（`check-updates.sh` が取得済み。なければ
`git fetch https://github.com/Kohei-Wada/houritsu.git +main:refs/houritsu/upstream-main`）にある最新の条文も読み、
回答では「フォーク時点の条文」と「最新の条文」の違いを示す。

## 回答するときの注意

- 根拠は、法令名・条項番号・ファイルパス・施行日（と改正法令）で示す。コミットの SHA は毎日変わるので使わない。
- このデータは e-Gov 法令検索の複製で、正式な条文は官報が優先する。判例・通達・ガイドライン・条例は含まない。
- ある行為が違法かどうかの最終判断はしない。条文に照らした整理、確認すべき点、相談先（弁護士、所管の行政機関など）を示す。

## このフォーク独自のファイルとコミット

コミットメッセージが `[fork]` で始まるコミットだけが、このフォーク独自の変更である。
`tools/update-snapshot.sh` はこの前提で、元リポジトリの最新版の上にそれらを付け直す。
独自の変更をコミットするときは、必ずメッセージを `[fork]` で始める。`laws/` と元リポジトリのファイル
（`README*.md`、`AGENTS.md`、`LICENSE` など）は変更しない。

- `CLAUDE.md`、`FORK_GUIDE.ja.md`：説明
- `tools/check-updates.sh`：月1回の更新確認（`--force` で今月分を確認し直す）
- `tools/update-snapshot.sh`：元リポジトリの最新版にそろえる（`--push` で GitHub にも反映）
- `tools/build-index.sh`：`index/` を作り直す
- `index/`：法令名の索引（GitHub はフォークをコード検索の対象にしないため）
- `update-reports/`、`.update-check`：更新確認の結果と、最後に確認した月
