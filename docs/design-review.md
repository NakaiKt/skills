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
| 7 | hook の blast radius（全リポジトリ・compact ごとに再課金）が大きい | A + B | **一部採用** | 注入テキストを 38 行 → 18 行に圧縮。matcher を `startup\|clear\|compact` に限定（`resume`/`fork` は既に文脈を持つ）。`~/.claude/nakai-devkit-off` を置くだけで停止（env var と違い GUI 起動でも効く） |
| 8 | policy は hook ではなく router skill にすべき。skill の description は常時文脈にあり本文は遅延ロードされる | A | **不採用（理由を記録）** | skill 本文は「Claude が関連すると判断したとき」に読まれる。ところが本 policy の目的は *既定の振る舞いを変えること*（「まず自分で全部読むな」）であり、Claude がそれを必要だと気づく前に効いていなければ意味がない。無条件に必要な最小限（18 行）だけ hook で入れ、詳細は skill に置く二段構えとする |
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
