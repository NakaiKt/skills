# Architecture — 個人用 Global Claude Code 環境

## 目的

GitHub 上の `NakaiKt/skills` を唯一の Source of Truth として、macOS と Windows/WSL の
Claude Code に同じ環境を配る。

```
                    GitHub: NakaiKt/skills
                    (marketplace: nakai-skills)
                              |
              +---------------+---------------+
              |                               |
            macOS                        Windows / WSL
        ~/.claude/plugins              ~/.claude/plugins
              |                               |
          Claude Code                    Claude Code
```

新しいマシンでやることは 3 つだけ。

```
1. Claude Code を入れる
2. claude plugin marketplace add NakaiKt/skills
3. claude plugin install nakai-skills@nakai-skills
   claude plugin install nakai-devkit@nakai-skills
```

Codex を使うなら 4 つ目（`codex` CLI + `codex login` + codex plugin）。詳細は
[install.md](install.md)。

## リポジトリの責務

```
NakaiKt/skills
├── .claude-plugin/
│   ├── marketplace.json      1 marketplace / 2 plugin を宣言
│   └── plugin.json           plugin "nakai-skills"（source: "./"）
│
├── skills/                   plugin "nakai-skills" の中身。移植可能なドメインスキル
│                             （Claude Code / Claude アプリ / Cursor / Codex で使える）
│
├── plugins/devkit/           plugin "nakai-devkit"。Claude Code 専用の開発環境
│   ├── .claude-plugin/plugin.json
│   ├── agents/               analyst / design-reviewer / code-reviewer
│   ├── commands/             design-review / code-review / doctor
│   ├── skills/               agent-orchestration（詳細ルールの置き場、遅延ロード）
│   ├── policy/               global-policy.md（セッション開始時に注入する最小の方針）
│   ├── hooks/hooks.json      SessionStart → policy.sh
│   └── scripts/              policy.sh / doctor.sh
│
├── scripts/                  *.sh が canonical（macOS + Linux/WSL）。*.ps1 は後方互換で凍結
├── templates/                新規スキルの雛形
└── docs/                     このディレクトリ
```

### なぜ plugin を 2 つに分けたか

`skills/` は Claude Code 以外（Claude アプリの zip、Cursor rules、Codex の AGENTS.md）へも
配る「移植可能なスキル」。一方 devkit の agent / command / hook は Claude Code 固有で、
他の面では意味を持たない。リポジトリ直下に `agents/` を置くと既存 plugin `nakai-skills` がそれを取り込んでしまう
（ビルドスクリプトは `skills/` しか読まないのでそちらには混ざらない）。分ければこれが起きない。

代償は「install コマンドが 1 つ増える」だけ。既存の `nakai-skills` plugin は **一切変更して
いない**ので、今使っているスキルはそのまま動く。

正確に言うと、`nakai-skills` の `source` はリポジトリ全体（`"./"`）なので、その plugin cache
には `plugins/devkit/` も含めた全ファイルが物理的にコピーされる。分離が効いているのは
**ロード**（Claude Code が component を探すのは plugin ルート直下の `agents/` などだけなので、
入れ子の `plugins/devkit/agents/` は読まれない。`claude plugin details nakai-skills` が
Agents 0 / Hooks 0 と出ることで確認済み）と、**ビルド**（`build-*.sh` は `skills/*/SKILL.md`
しか読まない）のレイヤー。ディスク上の重複は残るが実害は容量だけで、plugin の `source` から
サブディレクトリを除外する仕組みは Claude Code に無い。

## Agent architecture

```
                        あなた
                          |
                          v
                 ┌──────────────────┐
                 │  Opus (main)     │  要求理解 / 分解 / architecture decision
                 │  Orchestrator    │  trade-off / disagreement 裁定 / 最終判断
                 └──────────────────┘
                     |          |
        ┌────────────┘          └──────────────┐
        v                                       v
┌───────────────────┐                  ┌──────────────────────┐
│ Claude subagents  │                  │ Codex (別 provider)  │
│                   │                  │                      │
│ analyst    Sonnet │  調査・影響分析   │ /codex:rescue        │ 実装
│ code-rev.  Sonnet │  コードレビュー   │ codex:codex-rescue   │ 独立レビュー
│ design-rev.Opus   │  設計レビュー     │ /codex:review  (人)  │ schema 付きレビュー
└───────────────────┘                  └──────────────────────┘
        |                                       |
        └────────────┬──────────────────────────┘
                     v
                Reconciliation（証拠で比較。多数決も上下関係も使わない）
```

Codex を置く理由は「コードを書かせる」ためだけではない。**Claude と別の model family で
あること自体**が価値で、同じ family のレビュー 2 本は同じ間違い方をしやすい。

## Task routing

| Level | 例 | フロー |
|---|---|---|
| **L1 trivial** | typo / lint / 1 行修正 / 小さいテスト | Opus か Codex が直接やる。レビュー工程なし |
| **L2 normal** | 通常 feature / component 追加 / API 変更 / 通常 refactor | analyst → 設計 → `design-review` → Codex 実装 → `code-review` → 統合 |
| **L3 complex** | architecture / 認証認可 / スキーマ / セキュリティ / データ整合性 / 複数ドメイン / breaking change | analyst 並列 → Opus が設計 → `design-review` → reconcile → Codex 実装 → `code-review` → 修正 → `code-review --final` → Opus 最終判断 |

L1 に工程をかけないことが最重要。過剰プロセスはこの仕組みで一番金を捨てる経路。

## Design review flow

```
                 設計をファイルに固定する
                          |
             +------------+------------+
             |                         |
   nakai-devkit:design-reviewer   codex:codex-rescue
        (Opus, read-only)          (read-only レビュー依頼)
             |                         |
             +------------+------------+
                          |
                     Reconcile
              Issue / Claude / Codex / Evidence /
              Trade-offs / Risk / Decision
                          |
                     Approve or not
```

一方の結果をもう一方に見せない。両方そろうまでどちらも要約しない。

**限界を正直に**: 2 つの結果は最終的に同じ orchestrator の文脈に入るので、消せるのは
「レビュアー間の anchoring」であって「orchestrator 内の anchoring」ではない。だから表を
埋めてから意見を作る。

**機構上の制約**: `/codex:review` と `/codex:adversarial-review` は `disable-model-invocation:
true` なので **Claude からは起動できず、人間が打つ必要がある**。Claude が自律的に取れる
Codex 経路は `/codex:rescue` と `codex:codex-rescue` subagent。コマンドはこの経路を使い、
schema 付きレビューが欲しい場合はユーザーに `/codex:review` を促す。

## Code review / Final review flow

Design review と同じ形。違いは入力が diff であることと、`--final` で design-reviewer も
最終状態に対して走らせること。最終統合判断は Opus が行うが、**Codex の独立レビューを
経てから**行う。

## Global policy

`SessionStart` hook が 20 行弱のの方針を毎セッションの文脈に入れる。plugin に同梱されるので、
セットアップ作業ゼロで全マシン・全リポジトリに同じ方針が効き、plugin 更新と同時に更新される。

- 注入されるのは「既定の振る舞いを変える最小限」だけ（L1 はそのままやれ / 雑用を Opus に
  やらせるな / 非自明な変更は独立レビュー / 実装は契約付きで Codex へ）。
- 詳細（レベル定義・フロー・契約テンプレート・裁定手順）は `agent-orchestration` skill に
  置き、**必要になったときだけ**ロードされる。
- hook は `timeout: 5`、fail-open（何かあれば何も出さずに終わる）。matcher は
  `startup|clear|compact`。
- 止め方: `touch ~/.claude/nakai-devkit-off`（env var と違い GUI 起動でも効く）。

**なぜ `~/.claude/CLAUDE.md` ではないか**: そちらは (a) リポジトリを各マシンに clone して
`@import` するセットアップ作業が要り、(b) plugin のバージョンと policy がずれうる。目標は
「plugin を入れるだけ」なので hook を選んだ。

**なぜ skill だけにしないか**: skill 本文は「Claude が関連すると判断したとき」に読まれる。
この方針の目的は *Claude が気づく前に既定を変えること* なので、skill だけでは自己矛盾する。

## Token optimization

```
Repository（大量の context）
      |
      v
 analyst (Sonnet)      ← ここでトークンを使う
      |
   固定見出しの圧縮レポート（120 行上限、ファイル本文の貼り付け禁止）
      |
      v
   Opus（少ないトークンで判断）
```

- subagent は独立した context window を持ち、途中のツール出力は親のトークンを消費しない。
  親に返るのは最終レポートだけ。
- analyst には質問を 1 つだけ渡す。2 つあるなら analyst を 2 つ並列に走らせる方が、
  それぞれの context が小さくなる。
- 常時コストの実測（`claude plugin details`）:

  | 何 | 常時コスト |
  |---|---|
  | `nakai-devkit`（agent 3 + command 3 + skill 1 の description） | 約 **584 tok** |
  | `nakai-skills`（既存スキル 9 個の description） | 約 **2,421 tok** |
  | policy 注入（`startup` / `clear` / `compact` ごと） | 約 **250 tok** |

  devkit の詳細ルールは skill 本文に逃がしてあるので、使わないセッションでは払わない。
  常時コストの大半は実は既存スキル側なので、削るならまずそちらを見る。
- **最大のコスト要因は devkit の常時コストではなく Opus レビューの実行**。
  `design-reviewer` は `model: opus` + `effort: high` + `maxTurns: 40` で、Level 3 のフローでは
  design-review / code-review --final で最大 3 回走る。これは品質のために意図してそう
  しているが、Level 1・2 に持ち込まないこと。
- 単純な「どこにあるか」は組み込みの `Explore` agent を使う（自前 agent を通さない）。

## Cost control

- **Opus を使う場所を 2 つに限定**: メインセッションと design-reviewer だけ。
- 意図しない高価モデルへの移行を防ぐ仕組みは [model-policy.md](model-policy.md)。
  要点は「リポジトリには family alias しか書かない／pin するならマシンローカルの 1 箇所で」。
- `availableModels` / `enforceAvailableModels` は managed settings 向けなので使わない。
- 上位モデルへ自動で上がる fallback 経路は作らない。

## Update

```
git push
   |
   v
各マシンで  claude plugin marketplace update nakai-skills
   |
   v
反映（plugin.json に version を書いていないので commit SHA がバージョン。push = 更新）
```

`/plugin` で marketplace ごとの自動更新を有効にすれば手動コマンドも不要になる（サード
パーティ marketplace は既定で自動更新オフ）。

**Development vs Stable**:

| | 使うもの |
|---|---|
| 普段使い | install 済み plugin |
| devkit をいじる | `claude --plugin-dir ./plugins/devkit`（そのセッションだけローカル版） |
| skill をいじる | `scripts/install-local.sh`（`~/.claude/skills/` へ symlink。編集が即反映） |

## Multi-device

OS 固有の絶対パスはどこにも書かない。使うのは `$HOME` と `${CLAUDE_PLUGIN_ROOT}` だけ。
スクリプトは `#!/usr/bin/env bash` で、macOS の bash 3.2 と Linux/WSL の両方で動く範囲に
留めている（連想配列・`mapfile`・GNU 専用オプションを使わない）。

マシンが増えても手順は同じ。マシン固有の設定（`~/.claude/settings.json` の pin、
`~/.codex/config.toml`）は **意図的にリポジトリへ入れていない**。
