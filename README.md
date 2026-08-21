# skills

Claude Code の **個人用グローバル環境** を一元管理し、macOS と Windows/WSL の両方へ配るリポジトリ。

このリポジトリは 1 つの marketplace（`nakai-skills`）に **2 つの plugin** を載せている。

| plugin | 中身 | 使う面 |
|---|---|---|
| `nakai-skills` | 移植可能な Agent Skills（`skills/`） | Claude Code / Claude アプリ / Cursor / Codex |
| `nakai-devkit` | 開発環境（agent / command / delegation policy） | Claude Code のみ |

各スキルは `skills/<name>/SKILL.md` を唯一の正として管理する。編集は常に **スキル単位の
追加・全体更新** のみ行う（個別ファイルの差分配布はしない）。

## ディレクトリ構成

```
.
├── .claude-plugin/    marketplace / plugin 定義
├── skills/            スキル本体（plugin "nakai-skills"）
├── plugins/devkit/    開発環境（plugin "nakai-devkit"）
├── templates/         新規スキルの雛形
├── scripts/           作成・検証・配布スクリプト（*.sh が canonical）
├── docs/              ドキュメント
└── dist/              生成物（gitignore）
```

## セットアップ（新しいマシン）

```bash
claude plugin marketplace add NakaiKt/skills
claude plugin install nakai-skills@nakai-skills
claude plugin install nakai-devkit@nakai-skills
```

独立レビュー用に Codex も入れる（任意だが推奨）:

```bash
npm install -g @openai/codex && codex login
claude plugin marketplace add openai/codex-plugin-cc
claude plugin install codex@openai-codex
```

確認は Claude Code のセッション内で `/nakai-devkit:doctor`。
まとめてやるなら clone して `./scripts/setup.sh`（idempotent、既存設定を壊さない）。

詳細・更新手順・トラブルシュートは [docs/install.md](docs/install.md)。

## nakai-devkit で何ができるか

Opus（オーケストレーター）/ Sonnet（調査・レビュー）/ Codex（実装・独立レビュー）を
役割分担させ、**設計とコードを Claude 単独で自己レビューして終わらせない**ための仕組み。

| | |
|---|---|
| `/nakai-devkit:design-review` | 設計を Claude と Codex に**独立して**レビューさせ、証拠で突き合わせる |
| `/nakai-devkit:code-review` | 実装を同じやり方でレビューする（`--final` で最終レビュー） |
| `/nakai-devkit:doctor` | このマシンのセットアップ状態を検査する |
| `nakai-devkit:analyst` (Sonnet) | リポジトリ調査。固定フォーマットの圧縮レポートだけを返す |
| `nakai-devkit:design-reviewer` (Opus) | 設計レビュー |
| `nakai-devkit:code-reviewer` (Sonnet) | コードレビュー |
| `agent-orchestration` skill | タスクレベル・各フロー・実装契約・裁定手順（必要時のみロード） |

セッション開始時に 20 行弱のの delegation policy が注入される。止めたいときは
`touch ~/.claude/nakai-devkit-off`。

- [docs/architecture.md](docs/architecture.md) — 全体設計と各フロー
- [docs/model-policy.md](docs/model-policy.md) — 論理ロールとモデルの対応、pin、更新方針
- [docs/feasibility.md](docs/feasibility.md) — 何が仕様上できて何ができないか
- [docs/design-review.md](docs/design-review.md) — 実装前レビューの指摘と裁定の記録

## 新しいスキルを追加する

1. `./scripts/new-skill.sh my-skill` で雛形を作成
2. `SKILL.md` を編集
3. `./scripts/validate.sh` で検証
4. push → 各マシンで `claude plugin marketplace update nakai-skills`

詳細は [docs/adding-skills.md](docs/adding-skills.md)、分類の正典は
[docs/skill-map.md](docs/skill-map.md)。

## スキルの入れ方（使う面ごとに選ぶ）

同じスキルでも、使う面によって入れ方が変わる。**面を1つ選び、その手順だけ行う**。

### ターミナルの Claude Code

次の A・B の**どちらか一方**でよい。

**A. plugin として入れる**（呼び出し名は `/nakai-skills:<skill>`）

上の「セットアップ」の通り。追加・更新は push してから
`claude plugin marketplace update nakai-skills`。

**B. 個人スキルとして入れる**（呼び出し名は `/<skill>`）

```bash
./scripts/install-local.sh              # 全スキルを ~/.claude/skills へ
./scripts/install-local.sh my-skill     # 個別
./scripts/install-local.sh --project    # このリポジトリの .claude/skills へ
```

コピーではなくリポジトリ本体を指す symlink を張るので、以後 `SKILL.md` を編集すれば
**再実行なしで反映される**。行き先に実ディレクトリがあると上書きせずスキップする
（`--force` で明示的に置き換え）。

### アプリ / デスクトップ版の Claude Code

`/plugin` コマンドは使えない。プロンプト欄の **＋ボタン → Plugins** から marketplace 経由で
入れる。上の B もローカルセッションで使える。

### Claude チャット（claude.ai のチャット）

zip を作ってアップロードする。Claude Code とはスキルが同期しない別の面。

```bash
./scripts/build-zips.sh                 # dist/*.zip を生成（全スキル）
./scripts/build-zips.sh my-skill        # 個別
```

生成した `dist/<name>.zip` を **Settings → Capabilities → Skills → Upload skill** から入れる。
更新時は古いスキルを削除してから同名で再アップロードする。

### Cursor / Codex

```bash
./scripts/build-cursor.sh               # → dist/cursor/.cursor/rules/*.mdc
./scripts/build-codex.sh                # → dist/codex/AGENTS.md (+ .codex/skills/)
```

`--project` を付けるとカレントのリポジトリ直下に直接生成する。手順と注意点は
[docs/porting-cursor-codex.md](docs/porting-cursor-codex.md)。

## スクリプトについて

`scripts/*.sh` が canonical（macOS / Linux / WSL）。同名の `*.ps1` は後方互換のために
残してあるが **凍結**しており、今後の変更は `.sh` 側にのみ入れる。Windows では WSL 上で
使う前提。

既に挙動が違う点（`.sh` の方が安全側）:

| | `.ps1`（凍結） | `.sh`（canonical） |
|---|---|---|
| `install-local` の行き先に実ディレクトリがある | 無条件に削除して置き換える | スキップして警告。`--force` で明示的に置き換え |
| `build-codex` / `build-cursor` が既存の `AGENTS.md` / `.mdc` を見つけた | 上書きする | 自分が生成したものでなければ拒否。`--force` で上書き |
| `validate` の対象 | `skills/` のみ | `skills/` + `plugins/*/skills/` + agent / command / shell 構文 / JSON |

WSL 上で PowerShell を使う予定が無くなったら `.ps1` は削除してよい。
