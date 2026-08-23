# Feasibility Assessment — personal global Claude Code environment

調査日: 2026-08-21 / 検証環境: Claude Code CLI `2.1.238` (Linux container),
参照: [code.claude.com/docs](https://code.claude.com/docs/en/plugins-reference) 各ページ、
`openai/codex-plugin-cc` `v1.0.6` のソース、`openai/codex` リポジトリのソース。

判定は **Verified**（このリポジトリ/CLI/公式ソースで実際に確認）/ **Documented**（公式ドキュメントに明記。
実行確認はしていない）/ **Assumed**（推測。採用判断の根拠にしない）で区別する。

---

## 1. Claude Code 側

| # | 要求 | 判定 | 根拠 / 制約 |
|---|---|---|---|
| 1 | Global に Skill を利用できるか | **Fully Supported** (Documented) | user scope (`~/.claude/settings.json` の `enabledPlugins`) で入れた plugin の component は全プロジェクトで有効。`~/.claude/skills/` も personal scope として全プロジェクトで読まれる |
| 2 | Plugin から Skill を提供できるか | **Fully Supported** (Verified) | `skills/<name>/SKILL.md`。既にこのリポジトリで稼働中 |
| 3 | Plugin から Subagent を提供できるか | **Fully Supported** (Documented) | plugin root の `agents/*.md`。`plugin-name:agent-name` で名前空間化される。ただし plugin 由来の agent は `hooks` / `mcpServers` / `permissionMode` を frontmatter に書けない |
| 4 | Plugin から Command を提供できるか | **Fully Supported** (Documented) | plugin root の `commands/*.md`。`/plugin-name:command` |
| 5 | Global policy を Plugin から設定できるか | **Supported with Workaround** (**Verified**) | **plugin は `settings.json` に寄与できない**（`agent` / `subagentStatusLine` を除く）。`claudeMd` 設定キーは managed/policy scope 専用。代替として `SessionStart` hook の **plain stdout がそのまま文脈に入る**（JSON を組み立てる必要はない）。実セッションで注入を確認済み |
| 6 | Global `CLAUDE.md` 等が必要か | **不要** | hook で代替できる。`~/.claude/CLAUDE.md` + `@import` も動くが、各マシンに clone を置くセットアップが増え、plugin のバージョンと policy がずれうる |
| 7 | Main Claude から Subagent へ model を指定して委譲できるか | **Fully Supported** (Documented) | 解決順は `CLAUDE_CODE_SUBAGENT_MODEL` env → Agent tool の per-invocation `model` → agent frontmatter の `model` → main の model（既定は `inherit`） |
| 8 | Opus → Sonnet の delegation | **Fully Supported** (Documented) | agent frontmatter に `model: sonnet` と書けばよい。main が Opus でも subagent は Sonnet で走る |
| 9 | Subagent の model 指定方法 | **Fully Supported** (Documented) | エイリアス `opus` / `sonnet` / `haiku` / `fable`、フル ID、`inherit`。CLI `--model` のヘルプでもエイリアスが第一級として案内される（Verified: `claude --help`） |
| 10 | Plugin の Agent を全 project から使えるか | **Fully Supported** (Documented) | user scope install なら全プロジェクト。優先順位は managed > `--agents` > project > user > plugin（同名時は plugin が最下位） |
| 11 | Agent 同士の delegation の制約 | **Partially Supported** (Documented) | ネスト可。既定の深さ上限は main の下 3 層（`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`）、同時実行 20（`CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS`）。上限に達すると Agent tool 自体が subagent から取り上げられる |
| 12 | Context が親へどう戻るか | **Partially Supported** (Documented) | subagent は独立した context window を持ち、**最終レポートのテキストだけ**が親に返る。途中のツール出力は親のトークンを消費しない。逆に会話履歴・auto memory は subagent に渡らない（fork を除く） |
| 13 | Agent output を構造化できるか | **Supported with Workaround** (Documented) | 組み込みの structured output は無い。プロンプトで出力契約（見出し固定）を強制するしかない。※Codex 側の review だけは JSON Schema を持つ（後述） |
| 14 | Hooks 等での routing が必要か | **Not required** | tool 呼び出しを機械的に差し替える hook は無い。routing は「policy を文脈に入れて Claude に守らせる」以上のことはできない。`SessionStart` の `additionalContext` で足りる |

### Claude Code 側の追加確認事項

- **Model alias の意味**: `opus` / `sonnet` は「その family の最新」を指すエイリアス。日付入り ID を書かずに済む一方、family 内で世代が上がると自動で追従する（＝family 内の価格改定には追従してしまう）。family をまたぐ自動移行は起きない。
- **Cost guardrail**: `enforceAvailableModels` は公式ドキュメントに「**in managed settings**」と明記されており、個人の `~/.claude/settings.json` では効かない。`availableModels` 自体は user / project / local の値も連結される（＝個人 scope でも効く）が、それ **単体では Default オプションを縛れず**、縛るには `enforceAvailableModels` が要る。つまり個人環境ではこの 2 つの組み合わせが成立しないので採用しない。個人環境で確実に効くのは `ANTHROPIC_DEFAULT_OPUS_MODEL` / `ANTHROPIC_DEFAULT_SONNET_MODEL`（alias の解決先そのものを pin する）。`fallbackModel` は可用性の仕組みであってコスト管理ではない。
- **alias の追従範囲**: alias は allowlist が許す範囲の *family 内最新* に解決される。したがって allowlist だけでは「新しくて高いモデルへの自動移行」を防げない。防ぐには pin が要る。
- **Plugin update**: `plugin.json` に `version` を **書かない** と解決済み commit SHA がバージョンになり、push するたびに更新扱いになる。`version` を書くと、その文字列を変えるまで更新が届かない。
- **Marketplace**: 1 リポジトリに複数 plugin を置き、`marketplace.json` の `plugins[].source` に相対パス（`"./plugins/xxx"`）を書ける（Verified: `openai/codex-plugin-cc` がこの構成）。
- **Plugin 間依存**: `dependencies` は同一 marketplace 内が既定。別 marketplace を指すには declaring 側 marketplace の `allowCrossMarketplaceDependenciesOn` が必要で、かつ利用者がその marketplace を `add` 済みであることが前提。**未解決の依存は依存元 plugin を無効化する**（`dependency-unsatisfied`）。※これは公式ドキュメント記載（Documented）で、同梱 CLI バイナリ内での確認は取れていない。いずれにせよ本設計では `dependencies` を使わない。

---

## 2. Codex 側

対象: OpenAI 公式 `openai/codex-plugin-cc`（marketplace `openai-codex` / plugin `codex`、v1.0.6 のソースを Verified）。

| # | 要求 | 判定 | 根拠 / 制約 |
|---|---|---|---|
| 1 | Claude Code から Codex を呼べるか | **Fully Supported** (Verified: source) | plugin が `/codex:review` `/codex:adversarial-review` `/codex:rescue` `/codex:transfer` `/codex:status` `/codex:result` `/codex:cancel` `/codex:setup` を提供。実体は `node ${CLAUDE_PLUGIN_ROOT}/scripts/codex-companion.mjs <subcommand>` |
| 2 | 実装を委譲できるか | **Fully Supported** (Verified: source) | `codex-companion.mjs task [--background] [--write] [--resume-last] [--model M] [--effort E] [prompt]`。subagent `codex:codex-rescue` がこれを 1 回だけ叩く薄い forwarder |
| 3 | prompt / implementation contract を渡せるか | **Fully Supported** (Verified: source) | `task` の positional が自由テキスト。構造化した契約文をそのまま渡せる |
| 4 | 結果を Claude へ戻せるか | **Fully Supported** (Verified: source) | foreground なら stdout がそのまま返る。background なら `status` / `result`（`--json` 可）で回収 |
| 5 | reviewer として使えるか | **Supported with Workaround** (Verified: source) | `review` / `adversarial-review` は出力が `schemas/review-output.schema.json` 準拠の構造化 JSON（`verdict` / `summary` / `findings[severity, confidence, file, line_start, line_end, recommendation]` / `next_steps`）で理想的。**ただし両コマンドは frontmatter に `disable-model-invocation: true` を持つため、モデルからは起動できず人間が打つ必要がある**。Claude が自律的に取れる Codex レビュー経路は `/codex:rescue` / `codex:codex-rescue`（`rescue.md` に当該フラグは無い）に **read-only のレビュー依頼** を渡す方法。この場合 schema は付かないので出力契約はプロンプトで課す |
| 6 | model を指定できるか | **Fully Supported** (Verified: source) | 恒久設定は `~/.codex/config.toml` の `model`。単発は `task --model`。`review` / `adversarial-review` も v1.0.6 では `--model` を受け付ける（ただし usage 文には未記載＝準公開扱い） |
| 7 | reasoning level を指定できるか | **Fully Supported** (Verified: source) | 恒久設定は `~/.codex/config.toml` の `model_reasoning_effort`。単発は `task --effort`。plugin が受ける値は `none|minimal|low|medium|high|xhigh`（Codex 本体の enum はさらに `max` / `ultra` を持つ） |
| 8 | Claude Plugin から Codex Plugin を直接利用できるか | **Partially Supported** (Verified: frontmatter) | 使える経路は (a) `codex:codex-rescue` subagent へ Agent tool で委譲する（**これが唯一の自律経路**）、(b) 人間が `/codex:review` 等を打つ、(c) `codex-companion.mjs` を Bash で直接叩く。(c) は非公開 API への依存に加え、`${CLAUDE_PLUGIN_ROOT}` は自 plugin にしか解決しないため兄弟 plugin の install パスを特定する手段が無く、採用しない |
| 9 | Plugin 間 dependency が必要か | **不要、かつ推奨しない** | 上記の通り未解決依存は依存元を丸ごと無効化する。Codex は CLI 本体と認証も要るため、hard dependency にすると「Codex を入れていないマシンで devkit 全体が死ぬ」。**soft coupling（実行時検出＋degrade）を採用** |
| 10 | 利用できない場合の代替 | — | Codex 不在時は Claude 単独レビューに縮退し、「独立した second opinion が取れていない」ことを明示的に警告する |

### Codex 側の追加確認事項

- **default model を信用しない根拠（Verified: `openai/codex` ソース）**: model preset はサーバ提供のカタログで、各 preset が `is_default` / `upgrade`(推奨アップグレード先) / `retirement_at`(廃止日時) を持つ。つまり *何も pin しなければ既定モデルは向こう都合で変わりうる*。
- したがって Codex の model はリポジトリにハードコードせず、**マシンローカルの `~/.codex/config.toml` で明示 pin し、pin されているかを `doctor` が検査する**方式にする。

---

## 3. 要求別サマリ

### Fully Supported（標準機能だけで実現）
- Plugin による Skill / Subagent / Command のグローバル配布 — **実機で確認済み**
- Subagent への model 指定（family alias）と Opus → Sonnet の委譲 — **`modelUsage` で確認済み**
- Subagent の context 分離によるトークン削減
- Codex への実装委譲、Codex の model / reasoning effort 指定
- GitHub push → `/plugin marketplace update` による全マシン同期（version 未指定 → commit SHA。**実機で確認済み**）
- `ANTHROPIC_DEFAULT_*_MODEL` による alias 解決先の pin（cost guardrail）

### Supported with Workaround（追加の仕掛けが要る）
- **Global policy の配布** → plugin の `SessionStart` hook の plain stdout（`settings.json` には寄与できないため）— **実機で確認済み**
- **Codex による独立レビュー** → `/codex:review` は人間専用なので、`codex:codex-rescue` に read-only のレビュー依頼を渡す
- **Agent output の構造化** → プロンプトによる出力契約の強制（Claude 側に structured output は無い）
- **Claude Plugin → Codex Plugin の利用** → slash command / subagent 経由。直接 API は無い
- **macOS / WSL でのスクリプト実行** → 既存 `scripts/*.ps1` は PowerShell 専用。`.sh` を併設する

### Partially Supported
- **Agent 間 delegation** → 可能だが深さ 3・同時 20 の上限あり。深い階層に依存する設計にしない
- **レビューの独立性** → 2 つのレビューを「互いに見せない」ことは実行順序で担保できるが、両方の結果は最終的に同じ orchestrator の文脈に入る。完全な二重盲検にはならない。かつこれは prompt による規律であって強制ではない
- **Claude → Codex レビューの自動化** → schema 付きの `/codex:review` は人間 gate。自律経路は `codex:codex-rescue` 経由の read-only 依頼のみで、出力契約は自前で課す必要がある

### Not Supported
- plugin から `~/.claude/settings.json` を書き換えること（`agent` / `subagentStatusLine` を除く。model 既定値や permission は配れない）
- 個人環境での `availableModels` / `enforceAvailableModels` による強制（managed / policy settings 向け）
- Claude から `/codex:review` / `/codex:adversarial-review` を起動すること（`disable-model-invocation`）
- tool 呼び出しをモデル種別で機械的に振り分ける routing hook
- Claude subagent の JSON Schema による structured output
- 「論理ロール → 実モデル」の対応を **1 ファイルに集約** すること。plugin の agent は frontmatter に `model:` を直書きする以外に手段が無い（最小化はできるが集約はできない）

---

## 4. Risks

| リスク | 影響 | 緩和 |
|---|---|---|
| `codex-companion.mjs` の CLI フラグは公開 API ではない | Codex plugin 更新で壊れる | 直接叩かず `codex:codex-rescue` を使う。`review --model` に依存しない |
| `disable-model-invocation` の付き方が Codex plugin 側で変わりうる | 自律経路が増減する | `doctor` と docs に現状を明記。増えたら使えばよいだけで、減っても `rescue` 経路は残る |
| `SessionStart` hook の `timeout` を省くと既定 600 秒（10 分）で同期実行される | 全リポジトリの起動が最大 10 分止まりうる | `hooks.json` に `timeout: 5`（秒）を明示。スクリプトは fail-open |
| 2 つの plugin が同じ commit SHA をバージョンとして共有する | 片方だけの変更でも両方が更新扱いになる | 実害は cache 更新のみ。`version` を付けると push=配信 が壊れるので付けない |
| Codex plugin / CLI が未導入のマシンがある | 独立レビューが取れない | soft coupling。`doctor` で検出して警告 |
| `SessionStart` hook が全リポジトリで毎回走る | 起動遅延・文脈汚染 | hook は `cat` 相当の bash スクリプト 1 本、`timeout: 5`（秒）、失敗しても fail-open。注入テキストは 20 行弱。`touch ~/.claude/nakai-devkit-off` で無効化（`NAKAI_DEVKIT_POLICY=off` も効くが、GUI 起動では env var が届かないのでファイル方式が正） |
| model alias が family 内で自動追従する | 意図しない価格・特性変化 | `ANTHROPIC_DEFAULT_OPUS_MODEL` / `_SONNET_MODEL` で alias の解決先を pin する（マシンローカル）。変更は明示的な policy 更新として扱う |
| Codex の既定モデルがサーバ側で変わる／廃止される | 実装品質・コストが黙って変わる | `~/.codex/config.toml` で pin し、`doctor` で pin 有無を検査 |
| plugin agent の `model:` を集約できない | モデル方針の変更時に複数ファイルを触る | agent を 3 個に絞り、family alias のみ使う。実 ID は 1 つも書かない |
| 2 つのレビューが同一 orchestrator 文脈に入る | anchoring bias が完全には消えない | 収集完了まで相互参照させない実行順序＋reconciliation 表で position を分離して記録 |


---

## 5. 実機で確認したこと / していないこと

このアセスメントは Linux コンテナ上の Claude Code `2.1.238` で作業した。

**Verified（実際に動かして確認）**

- ローカル marketplace から `nakai-skills` と `nakai-devkit` を user scope で install できた。
- `claude plugin details nakai-devkit` が agent 3・command/skill 4・SessionStart hook 1 を認識。
  常時コスト実測 **約 584 tokens**。
- 既存 `nakai-skills` は skills 9 / agents 0 のまま。**後方互換を確認**。
- 無関係なディレクトリで起動したセッションに **SessionStart hook の policy が注入された**。
- 同セッションから `nakai-devkit:analyst` / `:code-reviewer` / `:design-reviewer` と
  `/nakai-devkit:*` コマンドがすべて見えた（グローバル可用性）。
- `--model opus` のセッションから analyst を呼び、`modelUsage` に `claude-opus-5` と
  `claude-sonnet-5` の両方が出た。**Opus → Sonnet の委譲が実際に効いている**。
- 両 plugin のバージョンが commit SHA（`d994febe8e10`）になった。
- `/codex:review` と `/codex:adversarial-review` の frontmatter に
  `disable-model-invocation: true` があること（`rescue.md` には無いこと）。
- `scripts/*.sh` 全 7 本と devkit の 2 本が bash 構文チェックを通り、実際に実行できること
  （`validate` / `install-local`（空白を含むパスを含む）/ `new-skill` / `build-zips` /
  `build-cursor` / `build-codex` / `doctor` / `policy`）。
  ※ PowerShell 版との出力比較は **していない**（このコンテナに `pwsh` が無い）。移植は
  ソースを読んで意図を突き合わせたもので、`install-local` は意図的に挙動を変えている。

**Unverified（この環境では確認できなかった）**

- **Codex の実行そのもの**。このコンテナに `codex` CLI も OpenAI 認証も無く、
  `developers.openai.com` への egress も塞がれていた。Codex 連携の記述はすべて
  `openai/codex-plugin-cc` v1.0.6 と `openai/codex` のソース読解に基づく。
  `codex:codex-rescue` へ read-only レビューを委譲する経路は **実行確認していない**。
- macOS 実機での動作（このコンテナは Linux）。bash 3.2 / BSD userland 互換になるよう
  書いてはいるが、実行はしていない。
- WSL 実機での動作。
- `/plugin` の自動更新を有効にした場合の挙動。
- `~/.claude/settings.json` に `ANTHROPIC_DEFAULT_*_MODEL` を書いた場合の実効果。
