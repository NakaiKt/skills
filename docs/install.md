# Installation / Update / Troubleshooting

対象は **macOS** と **Linux / WSL**。Windows native（PowerShell / Git Bash）は対象外
（Windows では WSL 上で Claude Code を使う前提）。

## 新しいマシンでのセットアップ

### 1. Claude Code

macOS / Linux / WSL 共通。導入は [公式ドキュメント](https://code.claude.com/docs) に従う。

```bash
claude --version    # 入ったことを確認
```

### 2. このリポジトリを marketplace として登録し、plugin を入れる

```bash
claude plugin marketplace add NakaiKt/skills
claude plugin install nakai-skills@nakai-skills    # 移植可能なドメインスキル
claude plugin install nakai-devkit@nakai-skills    # 開発環境（agent / command / policy）
```

`nakai-devkit` だけ、`nakai-skills` だけ、という入れ方もできる。

> `owner/repo` 形式は既定で SSH clone を試みる。HTTPS にしたいときは
> `CLAUDE_CODE_PLUGIN_PREFER_HTTPS=1` を設定する。

### 3. Codex（任意だが強く推奨）

独立した second opinion を取るために使う。入れないと devkit は Claude 単独レビューに
縮退する（そのことは出力に明示される）。

```bash
npm install -g @openai/codex          # Node.js 18.18 以降が必要
codex login                           # ChatGPT アカウント、または OPENAI_API_KEY
claude plugin marketplace add openai/codex-plugin-cc
claude plugin install codex@openai-codex
```

Codex のモデルは pin しておくことを推奨する（理由は [model-policy.md](model-policy.md)）。

```toml
# ~/.codex/config.toml
model = "<選んだモデル>"
model_reasoning_effort = "medium"
```

### 4. 確認

Claude Code を再起動してから、セッション内で:

```
/nakai-devkit:doctor
```

シェルから直接でもよい:

```bash
git clone https://github.com/NakaiKt/skills.git && cd skills
./scripts/setup.sh            # 1〜3 をまとめて実行し、最後に doctor を走らせる
./scripts/setup.sh --dev      # 加えて skills/ を ~/.claude/skills へ symlink
./scripts/setup.sh --guardrails   # モデル pin のやり方を表示（書き換えはしない）
```

`setup.sh` は idempotent で、既存の設定値を上書きしない。

## 更新

```bash
# 開発マシン側
git push

# 各マシン側（セッション内でも `/plugin marketplace update nakai-skills`）
claude plugin marketplace update nakai-skills
```

`plugin.json` に `version` を書いていないため、解決済みの commit SHA がバージョンになる。
**push すればそれが更新**になる。`/plugin` から marketplace ごとの自動更新を有効にすれば、
このコマンドも不要になる（サードパーティ marketplace は既定で自動更新オフ）。

`hooks/` や `agents/` のような構造変更を反映するには、セッション内で `/reload-plugins` か
Claude Code の再起動が必要なことがある。

## 開発時（このリポジトリ自体をいじるとき）

| やりたいこと | 方法 |
|---|---|
| devkit の agent / command / hook を試す | `claude --plugin-dir ./plugins/devkit`（そのセッションだけローカル版が載る） |
| skill を編集しながら使う | `./scripts/install-local.sh` → `~/.claude/skills/<name>` へ symlink。以後は編集が即反映（再実行不要） |
| このリポジトリ限定で試す | `./scripts/install-local.sh --project` → `./.claude/skills/` |
| 検証 | `./scripts/validate.sh`（skill・agent・command・shell 構文・manifest をまとめて検査） |

`install-local.sh` は、リンクでない実ディレクトリが行き先にあると **上書きせずスキップ**
する（`--force` で明示的に置き換え）。PowerShell 版は無条件に消していたので、そこだけ
挙動が違う。

## スクリプト

`scripts/*.sh` が canonical。macOS と Linux/WSL で動く。

| スクリプト | 用途 |
|---|---|
| `setup.sh` | 新規マシンのセットアップ（idempotent） |
| `validate.sh` | skills / devkit の agent・command / shell 構文 / manifest を検査 |
| `new-skill.sh <name>` | `templates/skill-template` から雛形生成 |
| `install-local.sh` | `~/.claude/skills/` または `./.claude/skills/` へ symlink |
| `build-zips.sh` | Claude アプリ用の `dist/<name>.zip` |
| `build-cursor.sh` | Cursor 用の `.cursor/rules/<name>.mdc` |
| `build-codex.sh` | Codex 用の `AGENTS.md` + `.codex/skills/` |

`scripts/*.ps1` は後方互換のために残してあるが **凍結**。今後の変更は `.sh` 側に入れる。

## Troubleshooting

**plugin が読み込まれない**
```bash
claude plugin list                 # 入っているか、enable されているか
claude plugin details nakai-devkit # 何が読み込まれたか（component inventory）
claude plugin validate .           # manifest が壊れていないか
```
セッション内では `/reload-plugins`、それでも駄目なら Claude Code 再起動。

**skill / agent が見えない**
`claude plugin details <plugin>` の Component inventory に出ているかを見る。出ていて
セッションから見えないなら、同名の agent が上位スコープ（project `.claude/agents/`、
user `~/.claude/agents/`）にある可能性がある。plugin は優先度が最下位。

**delegation policy が入ってこない**
```bash
ls ~/.claude/nakai-devkit-off      # あると無効化される

# 直接叩いて出力を見る（bash の ** は globstar 無効時に展開されないので find で探す）
P=$(find ~/.claude/plugins -path '*nakai-devkit*/scripts/policy.sh' | head -1)
CLAUDE_PLUGIN_ROOT=$(dirname "$(dirname "$P")") bash "$P"
```
セッション内で `/context` を見て、SessionStart hook の出力が入っているか確認する。

**Codex が使えない**
`/nakai-devkit:doctor` が CLI・認証・plugin・model pin を個別に判定する。
`codex login` の状態は `~/.codex/auth.json` か `OPENAI_API_KEY` で判定している。

**Codex のレビューを Claude が起動できない**
仕様。`/codex:review` と `/codex:adversarial-review` は `disable-model-invocation: true` で、
**人間が打つときだけ**動く。Claude が自律的に使えるのは `/codex:rescue` と
`codex:codex-rescue` subagent の方。devkit のコマンドはそちらを使う。

**モデルが想定と違う**
`claude --output-format json -p "..."` の `modelUsage` に、実際に課金されたモデルが出る。
family alias（`sonnet` / `opus`）は「その family の最新」に解決されるので、`model: sonnet`
の agent が黙って Opus になることはない。親のモデルへ落ちるのは family alias 以外を
書いた場合だけ。

**secrets**
`~/.claude/settings.json`、`~/.codex/config.toml`、`~/.codex/auth.json` は
**リポジトリに入れない**。`.gitignore` で `.env` / `*.pem` / `*.key` /
`.claude/settings.local.json` / `.codex/` / `auth.json` を除外してある。
