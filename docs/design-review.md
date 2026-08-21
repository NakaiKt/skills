# Design Review 記録（実装前）

このリポジトリの初回アーキテクチャ構築は Level 3 相当として扱い、実装前に **独立した 2 つの
レビュー** を行った。両者には互いの結果を見せていない。

- **Review A（Claude / アーキテクト観点、Opus）** — 要求整合・責務境界・保守性・過剰設計の検出
- **Review B（実装可能性観点、Sonnet）** — 「本当に動くか」。Claude Code CLI 実体と
  `openai/codex-plugin-cc` のソースを読ませた

> **注記（重要）**: 本来ここは Codex による独立レビューを置く設計だが、この作業を実行した
> 環境には Codex CLI も OpenAI 認証も無く、`developers.openai.com` への egress も塞がれて
> いたため **Codex を実行できなかった**。Review B はその代替であり、provider が異なる
> second opinion ではない。実機では `/nakai-devkit:design-review` から Codex レビューを
> 取得できる。→ 「未検証事項」を参照。

---

## 指摘と裁定

| # | 指摘 | 出所 | 裁定 | 対応 |
|---|---|---|---|---|
| 1 | `SessionStart` の **plain stdout は文脈に注入される**。自前の JSON 組み立ては不要 | A | **採用**（公式ドキュメントで再確認） | hook は `policy.sh` が markdown をそのまま stdout に出すだけ。JSON エスケープ処理を全廃 |
| 2 | awk による JSON エスケープは awk 方言 (BSD/gawk/mawk) と CRLF・制御文字で壊れうる | B | **採用**（#1 により消滅） | JSON を作らないので問題自体が消えた |
| 3 | `enforceAvailableModels` は **managed settings 専用**。個人環境では効かない | A | **採用**（公式ドキュメントで再確認） | cost guardrail から削除 |
| 4 | 「alias 固定」と「allowlist で高価な新モデルを防ぐ」は両立しない。alias は allowlist が許す範囲の**最新**に解決される | A | **採用** | guardrail を `ANTHROPIC_DEFAULT_OPUS_MODEL` / `ANTHROPIC_DEFAULT_SONNET_MODEL` に置き換え。これは alias の解決先そのものを machine-local に pin できる（公式ドキュメントで確認） |
| 5 | **`/codex:review` と `/codex:adversarial-review` は `disable-model-invocation: true`**。モデルからは起動できず、人間が打つしかない。`codex:codex-rescue` も review 系の呼び出しを明示的に拒否している | B | **採用**（`codex-plugin-cc` の frontmatter を実際に確認） | 設計を作り直した。Codex 独立レビューは `codex:codex-rescue` に **read-only のレビュー依頼** として委譲する（`rescue.md` には当該フラグが無い＝モデルから起動可能）。schema 付きの `/codex:review` は **human gate** として案内する |
| 6 | SessionStart hook は同期実行で、`timeout` 未指定時の既定が **600000ms**。全リポジトリの起動を止めうる | B | **採用** | `hooks.json` に `timeout: 5` を明示。スクリプトは fail-open |
| 7 | hook の blast radius（全リポジトリ・compact ごとに再課金）が大きい | A + B | **一部採用** | 注入テキストを 38 行 → 20 行弱に圧縮。matcher を `startup\|clear\|compact` に限定（`resume`/`fork` は既に文脈を持つ）。`~/.claude/nakai-devkit-off` を置くだけで停止（env var と違い GUI 起動でも効く） |
| 8 | policy は hook ではなく router skill にすべき。skill の description は常時文脈にあり本文は遅延ロードされる | A | **不採用（理由を記録）** | skill 本文は「Claude が関連すると判断したとき」に読まれる。ところが本 policy の目的は *既定の振る舞いを変えること*（「まず自分で全部読むな」）であり、Claude がそれを必要だと気づく前に効いていなければ意味がない。無条件に必要な最小限（20 行弱）だけ hook で入れ、詳細は skill に置く二段構えとする |
| 9 | `~/.claude/CLAUDE.md` の `@import` 却下理由が不正確（clone は既に必要） | A | **一部採用** | 目標フローは「plugin を入れるだけ、clone 不要」。clone を前提にすると新規マシンのセットアップ手順が 1 つ増え、plugin バージョンと policy がずれうる。この理由に書き換えた |
| 10 | skill 4 個は常時 description が文脈に載る税金。`model-policy` は docs 行き、他 2 つはコマンドの一節 | A + B | **採用** | skill を **1 個**（`agent-orchestration`）に統合。model policy は `docs/model-policy.md` へ |
| 11 | `analyst` は組み込み **Explore** agent と重複。まず Explore を使え | A | **一部不採用** | Explore は model を指定できず出力契約も持たない。「Sonnet に出力契約を持たせて Opus のトークンを削る」は明示要件なので `analyst` は残す。ただし単純な探索は Explore を使うよう policy に明記した |
| 12 | `doctor` の実装が 3 箇所に分かれる | A | **採用** | 実装は `plugins/devkit/scripts/doctor.sh` 1 本。command と `setup.sh` はそれを呼ぶだけ |
| 13 | `/devkit:handoff` は既存 `code-handoff` skill と名前が紛らわしい | A | **採用** | コマンドを廃止。implementation contract は `agent-orchestration` skill に統合 |
| 14 | `fallbackModel` は cost lever ではない | A | **採用** | cost guardrail の節から削除。可用性の話として別記 |
| 15 | `.ps1` と `.sh` の二重管理は必ず腐る。半端に混ぜるな | A + B | **一部採用** | `.sh` を 7 本そろえて **canonical** にし、`.ps1` は後方互換のため凍結（削除はしない＝既存機能を壊さない）。README に明記 |
| 16 | L1/L2/L3 の自己分類は当てにならない | A | **採用** | レビューコマンドは level / scope を引数で受ける |
| 17 | Codex は plugin だけでなく `codex` CLI と `codex login` も要る。auth 状態も見るべき | B | **採用** | `doctor.sh` が CLI・auth・plugin・model pin を個別に判定 |
| 18 | `dependencies` / `allowCrossMarketplaceDependenciesOn` / `enforceAvailableModels` は公式ドキュメントにはあるが、同梱 CLI バイナリ内には見つからなかった | B | **記録のみ** | いずれも採用しない機能なので設計に影響なし。`docs/feasibility.md` の記述を「Documented, 実バイナリ未確認」に格下げ |
| 19 | README / `docs/adding-skills.md` が「1 repo = 1 plugin」と書いてあり、split で即座に嘘になる | A | **採用** | 両方更新 |
| 20 | `validate` が root `skills/` しか見ておらず devkit の skill が検証されない | A | **採用** | `validate.sh` を devkit にも通した |
| 21 | 両 plugin が同じ commit SHA をバージョンとして共有するため、片方だけの変更でも両方が更新扱いになる | A | **記録のみ** | 実害は cache 更新と `/reload-plugins` 案内のみ。`version` を付けると push＝配信 が壊れるので付けない |

## 意見が割れた点

| Issue | Review A の立場 | Review B の立場 | 証拠 | 裁定 |
|---|---|---|---|---|
| 常時注入 policy の是非 | router skill にせよ（常時コストゼロ） | 標準機構が多すぎる。全セッションへの課金が重い | skill 本文は「関連しそうなとき」にしかロードされない（公式ドキュメント） | **最小 hook + 詳細 skill の二段構え**。既定を変える部分だけ無条件、残りは遅延 |
| `analyst` agent | Explore で代替できるので削れ | 言及なし | Explore は model 指定・出力契約を持たない。要件は「Sonnet に output contract を持たせる」 | **残す**。単純探索は Explore を使うと policy に明記 |

---

# Final Review 記録（実装後）

実装完了後、再び **独立した 2 つのレビュー** を回した（互いの結果は見せていない）。

- **Review C（アーキテクト観点、Opus）** — architecture / correctness / maintainability /
  portability / token efficiency / cost / model lifecycle / security / 後方互換 / docs
- **Review D（実装可能性観点、Sonnet）** — 実際にスクリプトを走らせて壊れるかを探す

> Review B と同じ理由で、**Codex による独立 final review は実行できていない**。

## 結果

Review D: **blocking なし**。Review C: **blocking 4件**。すべて対応済み。

| # | 指摘 | 出所 | 対応 |
|---|---|---|---|
| B1 | `setup.sh` の `cmd \| sed \|\| warn` は `sed` の終了コードを見るため **エラー処理が死んでいた**。何も入らなくても "Done." と出る | C | 出力を変数に取ってから判定する形へ書き換え。`failed` フラグを導入し、問題があれば exit 1 |
| B2 | `build-codex.sh --project` が既存の `AGENTS.md` を無警告で上書きする。`build-cursor.sh` の `rm -rf` もライブの `.cursor/rules/` を消す | C | 自分が生成したファイルかを先頭行で判定し、違えば拒否。`--force` で明示上書き。`rm -rf` に `${var:?}` ガード |
| B3 | 常時注入 policy が「実装は Codex へ」と**無条件に**書いていた。Codex は optional なので、無い環境では存在しないコマンドへ誘導していた | C | policy に「Codex が無ければここでやり、その旨を一度言う。Codex を待って止まるな」を追加 |
| B4 | `docs/install.md` のトラブルシュート用コマンドが `~/.claude/plugins/**/...` で、bash は globstar 無効時に `**` を展開しないため**動かない** | C | `find` で探す形に修正し、実行して確認 |
| N1 | `doctor` の `grep -q "nakai-skills"` が `nakai-devkit@nakai-skills` にもマッチし **false PASS** | C | `[> ]$p@` でアンカー |
| N2 | devkit から `docs/model-policy.md` を参照していたが、devkit plugin はそのファイルを同梱しない | C | GitHub の URL に変更 |
| N3 | agent が "Read-only" を名乗るが強制していない | C | `disallowedTools: Write, Edit, NotebookEdit` を追加（plugin agent でも使える） |
| N4 | `hooks.json` が CLI のある環境では **一度も検証されていなかった**（`claude plugin validate` は manifest しか見ない） | C | `validate.sh` で JSON パースを無条件実行。壊した状態で FAIL することを確認 |
| N5 | `for dir in $(...)` がリポジトリパスの空白で壊れる | C | `while IFS= read -r` へ。空白を含むパスで実行確認 |
| N6 | `build-cursor` の `s\|references/\|...\|g` が**本文の散文まで書き換えていた**（`.ps1` から継承したバグ） | C | `](references/` に限定 |
| N7 | `.gitignore` が `--project` 出力（`.claude/skills/` の絶対パス symlink・`AGENTS.md`・`.cursor/`）を無視していない | C | 追加。`git check-ignore` で確認 |
| N8 | `skill_body` が CR を落とさず、CRLF の SKILL.md で `^M` が生成物に漏れる | D | CR 除去＋先頭空行トリムを追加。CRLF fixture で確認 |
| N9 | `build-cursor.sh` の出力が `.ps1` より空行 1 つ多い | D | 同上の先頭空行トリムで解消 |
| N10 | `-h` の出力に `set -eu` が混ざる（sed の行範囲が固定オフセット） | C + D | `sed -n '2,/^set -eu$/p'` で導出する `usage()` に統一。`new-skill.sh` にも `-h` を追加 |
| N11 | `WSL1` の `uname -r` は `-Microsoft`（大文字）で検出漏れ | C | 小文字化して比較 |
| N12 | `lib.sh` のヘッダが "POSIX-shell" と書いてあるが `BASH_SOURCE` を使っていて bash 専用 | C | ヘッダを実態に合わせて修正 |
| N13 | 引用符の除去が片側だけの `"` も剥がしてしまう（`hello "world"` → `hello "world`） | 自己発見 | 両端が一致するときだけ剥がす形に修正 |
| N14 | トークン計上が devkit(584) だけで、既存 `nakai-skills`(2,421) と policy 注入分、および **Opus レビュー実行が最大のコスト**であることが書かれていない | C | `architecture.md` に実測表と注記を追加 |
| N15 | `.ps1` と `.sh` の挙動差が既に存在するのに脚注扱い | C | README に差分表を明記 |
| D1 | `nakai-skills` は `source: "./"` なのでリポジトリ全体（`plugins/devkit/` 含む）が plugin cache に複製される。`architecture.md` の「分離できている」は**ロードとビルドのレイヤーの話**で、パッケージのレイヤーでは成立しない | C + D | `architecture.md` の記述を正確なものに書き換え（Claude Code に `source` からサブディレクトリを除く仕組みは無い） |
| D2 | `availableModels` を「managed 専用」と書いたが、正確には user scope でも連結される。単体では Default を縛れないだけ | C | `feasibility.md` を正確な記述へ |
| D3 | 「subagent の model が使えないと親モデルにフォールバックするので気づかず Opus で回る」は **family alias には当てはまらない**（alias はその family の最新に解決される） | C | `model-policy.md` と `install.md` を修正 |
| D4 | `timeout` の既定を「600000ms」と書いたが、単位は**秒**で既定 600 | C | 修正 |
| D5 | 「`build-*.sh` が PowerShell 版と同等の出力を出すことを確認した」は、`pwsh` が無い環境なので**検証できていない** | C | `feasibility.md` の Verified から降格 |
| D6 | plugin split の理由に挙げた「ビルドにも混ざる」は誤り（ビルドは `skills/` しか読まない） | C | 理由から削除。plugin に取り込まれる方は事実なのでそちらを残す |
| — | `hooks.json` の command hook で `args`（exec form）が使えるかについて 2 人の見解が割れた（C: ドキュメント上有効 / D: ある bundle の schema には無い） | C vs D | 争点を消す方を採用。公式 `codex-plugin-cc` と同じ **string form**（`bash "${CLAUDE_PLUGIN_ROOT}/scripts/policy.sh"`）に統一した。どちらの解釈でも動く |
| — | `doctor` の policy チェックが静的で、hook が壊れていても PASS を出す | D | `policy.sh` を実際に実行して出力バイト数を見る形に変更 |

## 対応しなかったもの

| 指摘 | 理由 |
|---|---|
| `validate.ps1` が `plugins/*/skills/` を見ない | `.ps1` は凍結方針。README の差分表に記載した |
| reconciliation 表などが skill と 2 つの command に重複している | command は単体で完結して読めることを優先。重複は 3 箇所・各 8 行程度で、参照に置き換えると command 実行時に skill のロードが必須になる |
| `feasibility.md` が CLI 2.1.238 時点のスナップショットで陳腐化する | 意図通り。冒頭に調査日と CLI バージョンを明記してある |
