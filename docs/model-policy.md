# Model Policy

このリポジトリは **特定時点のモデル名に依存しない**。論理ロールと実モデルを分離し、
実モデルの決定はマシンローカルの 1 箇所に置く。

```
Agent / Command
      |
      v
Logical role          ORCHESTRATOR / ANALYST / DESIGN_REVIEWER /
      |               CODE_REVIEWER / IMPLEMENTER / INDEPENDENT_REVIEWER
      v
Selector              リポジトリに書くのは family alias だけ（opus / sonnet / …）
      |
      v
Machine-local pin     ~/.claude/settings.json の env / ~/.codex/config.toml
      |
      v
Actual model
```

## Current mapping

このリポジトリ内で **バージョン付きモデル ID を書いてよいのはここだけ**（現状は 0 個）。
Agent の frontmatter・skill・command・script には family alias しか現れない。

| Logical role | Provider | Selector | どこで指定 | 理由 |
|---|---|---|---|---|
| `ORCHESTRATOR` | Anthropic | `opus` | メインセッション（`/model opus`） | 要求理解・分解・trade-off 判断・最終統合。ここだけは高い方を使う |
| `ANALYST` | Anthropic | `sonnet` | `plugins/devkit/agents/analyst.md` | 調査は量が出る。安いモデルで回し、圧縮した報告だけを Opus に返す |
| `DESIGN_REVIEWER` | Anthropic | `opus` | `plugins/devkit/agents/design-reviewer.md` | 設計レビューは品質への影響が最大。ここでケチらない |
| `CODE_REVIEWER` | Anthropic | `sonnet` | `plugins/devkit/agents/code-reviewer.md` | 通常のコードレビューは Sonnet で足りる。重大変更では design-reviewer も併走させる |
| `IMPLEMENTER` | OpenAI | `~/.codex/config.toml` の `model` | マシンローカル | 実装担当。リポジトリには書かない（後述） |
| `INDEPENDENT_REVIEWER` | OpenAI | 同上 | マシンローカル | Claude とは別 family であること自体が価値 |

`FAST_WORKER`（`haiku`）は現状どの agent にも割り当てていない。必要になってから足す。

## なぜ alias なのか / alias の限界

`opus` `sonnet` `haiku` `fable` は Claude Code の公式 alias で、その family の**推奨バージョン**に
解決される。日付入り ID をリポジトリに撒かないので、モデル世代交代でリポジトリを書き換える
必要がない。

限界も正確に把握しておく:

- alias は family 内で **自動的に新しい方へ移る**。新世代 Opus が出れば `opus` はそれになる。
  family をまたぐ移行（Sonnet → Opus）は起きない。
- したがって「新モデルが出ただけでは採用しない」を alias だけでは実現できない。**明示的に
  pin する必要がある**（次節）。
- `availableModels` / `enforceAvailableModels` は **managed / policy settings 向けの機能**で、
  個人環境の `~/.claude/settings.json` に書いても意図通りには効かない。cost guardrail として
  当てにしないこと。

## Pinning（cost guardrail）

alias の解決先そのものをマシンローカルで固定できる。これが個人環境で使える唯一の確実な
guardrail。

`~/.claude/settings.json`:

```json
{
  "env": {
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "<pin したい opus のモデル ID>",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "<pin したい sonnet のモデル ID>"
  }
}
```

`~/.codex/config.toml`:

```toml
model = "<pin したい codex モデル>"
model_reasoning_effort = "medium"
```

pin する / しないは trade-off なので、既定では **どちらも設定しない**（＝ alias 追従）。
`scripts/setup.sh --guardrails` と `/nakai-devkit:doctor` は現在の状態を報告するだけで、
勝手に書き換えない。

| | pin しない（alias 追従） | pin する |
|---|---|---|
| 新モデル | 自動で使える | 明示更新するまで使わない |
| コスト | family 内の価格改定に追従してしまう | 意図しない上振れが起きない |
| 廃止 | Claude Code が retirement 警告を出し、alias は生きているモデルに解決される | pin 先が廃止されると壊れる。警告を見たら更新が必要 |
| 手間 | ゼロ | 定期的な見直しが要る |

**推奨**: Claude 側は pin しない（family 内の変化は許容する）。Codex 側は pin する
（既定モデルがサーバ側カタログで決まり、`is_default` / `upgrade` / `retirement_at` が
向こう都合で変わるため）。

## Codex の既定モデルを信用しない理由

Codex のモデル一覧は **サーバから配られる preset カタログ**で、各 preset が
`is_default`・`upgrade`（推奨移行先）・`retirement_at`（廃止日時）を持つ。つまり何も
指定しなければ、実装を任せているモデルが黙って変わりうる。`/nakai-devkit:doctor` は
`~/.codex/config.toml` に `model` と `model_reasoning_effort` が書かれているかを検査し、
書かれていなければ WARN を出す。

`model_reasoning_effort` の値: `none` / `minimal` / `low` / `medium` / `high` / `xhigh`
（Codex 本体はさらに上位の値も持つ）。単発で上げたいときだけ `--effort` を使い、既定を
上げっぱなしにしない。

## モデルを選ぶときの観点

「最新」「最強」だけで選ばない。次を並べて比較する。

Capability / Coding suitability / Review suitability / Cost / Latency / Stability / Availability

レビュー用途と実装用途で最適が違うことがある。違うなら分けてよい（Codex は単発
`--model` で切り替えられる）。

## Upgrade strategy

```
新モデルが出た
   |
   v
評価する（capability / coding / review / cost / latency / compatibility）
   |
   v
このファイルの Current mapping を明示的に更新する
   |
   v
片方のマシンで先に使う → 問題なければもう片方へ
```

**新モデルが出ただけでは採用しない。** 採用は常に、このファイルを編集するという明示的な
行為として行う。

## Fallback

- Claude: subagent の `model` が使えない場合の挙動は値の種類で違う。**family alias**
  （このリポジトリが使うのはこれだけ）は *その family で許可されている最新* に解決され、
  親のモデルには落ちない。family alias 以外の値だけが親のモデルへフォールバックする
  （いずれもリクエストは失敗させない）。retirement 予定のモデルや自動
  remap は起動時に警告が出る。可用性のためにさらに指定したければ `fallbackModel` 設定 /
  `--fallback-model` があるが、これは可用性の仕組みであってコスト管理ではない。
  フォールバック先は必ず **同等以下** のコストのものにする。
- Codex: `~/.codex/config.toml` の pin が無効になった場合はサーバ既定へ落ちる。`doctor`
  が pin の有無を見ているので、壊れたことに気づける。
- どちらの場合も、**上位（高価）モデルへ自動的に上がる経路は作らない。**

## 変更したときにやること

1. このファイルの Current mapping を更新する。
2. `scripts/validate.sh` を通す（agent frontmatter に family alias 以外が入っていないか検査する）。
3. push → 各マシンで `claude plugin marketplace update nakai-skills`。
4. `/nakai-devkit:doctor` で pin の状態を確認する。
