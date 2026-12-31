# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## リポジトリの目的

[chezmoi](https://www.chezmoi.io/) で管理する個人用 dotfiles。対象は WSL2 (Ubuntu) / Ubuntu / macOS。Windows は [setup.ps1](setup.ps1) で別扱い。以前の homeshick + fish 構成をリニューアルした経緯があり、現構成は zsh + zinit + starship + atuin。

## ブランチ運用

メインブランチは `master`（GitHub: `uskanda/dotfiles`）。**`master` に GitHub のブランチ保護はかかっておらず、直接コミット・直接 push してよい**。個人用 dotfiles なので、通常の変更は feature ブランチや PR を経由せず `master` に直接積む。

`/push` スキルは `gh` が未認証の端末では protected 判定を**ブランチ名のヒューリスティックにフォールバック**するため、このリポジトリの `master` を protected と誤判定して新規ブランチ作成を提案してくる。実際は unprotected なので、そのまま `master` にコミットして push すればよい。

`legacy-2015` / `legacy-2025` は旧構成のアーカイブで、触らない。`claude/*` は Claude Code が作った作業ブランチ。

## Chezmoi の命名規則（重要）

Chezmoi はファイル名のプレフィックスで配置先や挙動を決めるため、命名を崩すと黙って別の場所に展開される。

- `dot_foo` → `~/.foo`（例: [dot_Brewfile](dot_Brewfile) → `~/.Brewfile`、[dot_config/](dot_config/) → `~/.config/`）
- `symlink_dot_foo.tmpl` → テンプレートをレンダリングした先へ `~/.foo` からシンボリックリンクを張る。[symlink_dot_zshrc.tmpl](symlink_dot_zshrc.tmpl) により `~/.zshrc` は `~/.config/zshrc` へのシンボリックリンクになっており、`chezmoi apply` を再実行しなくても zsh 設定を直接編集できる。
- `private_foo` → パーミッションを厳しく（0600 相当）。[dot_config/atuin/private_config.toml](dot_config/atuin/private_config.toml) で使用。
- `*.tmpl` → Go テンプレートとしてレンダリング（`{{ .chezmoi.homeDir }}` 等の chezmoi 変数が使える）。
- [.chezmoiignore](.chezmoiignore) に列挙されたファイル（`setup`、`setup.ps1`、`win_main_apps.json`、`README.md`）は `$HOME` に展開されず、ソースディレクトリにのみ存在する。このファイル自身も **Go テンプレートとして評価される**ので、`{{ if ne .chezmoi.os "darwin" }}` で OS ごとに除外対象を変えられる。
- 先頭にドットが付かないディレクトリ（[Library/](Library/)、[AppData/](AppData/)）はそのまま `~/Library/`、`~/AppData/` になる。macOS/Windows 固有の置き場所はこれで表現している。
- [.chezmoitemplates/](.chezmoitemplates/) は共有テンプレート置き場。`{{ template "名前" . }}` で他のテンプレートから呼ぶ。**同じ内容を OS ごとに違う場所へ配りたいとき**に使う（chezmoi は 1 ソース → 複数宛先ができないため、実体をここに置き、宛先ごとの薄いラッパから呼んで、現在の OS 以外を `.chezmoiignore` で落とす）。[VSCode の settings.json](.chezmoitemplates/vscode-settings.json) がこの形。

> ⚠️ `chezmoi add --autotemplate` は使わないこと。値の一致だけを見て機械的に置換するため、XML の `/` を全部 `{{ .chezmoi.pathSeparator }}` にしたり、`StartInterval` の `20` を `{{ .chezmoi.gid }}`（gid=20 と偶然一致）に化けさせたりする。テンプレート化は手書きで、必要な箇所だけ行う。

Chezmoi の設定 ([dot_config/chezmoi/chezmoi.toml.tmpl](dot_config/chezmoi/chezmoi.toml.tmpl)) で `sourceDir = ~/dotfiles` としているため、デフォルトの `~/.local/share/chezmoi` ではなくこのリポジトリ自体がソースになっている。

[README.md](README.md) にある重要な注意: **chezmoi はシンボリックリンクではなくコピー**。`$HOME` 側で編集したものは `chezmoi add <path>` で本リポジトリへ反映し直す必要がある。例外は `~/.zshrc` のみ（`symlink_dot_zshrc.tmpl` により実シンボリックリンクになっているので `dot_config/zshrc` を直接編集可能）。

## よく使うコマンド

```bash
# 初回セットアップ (Ubuntu/WSL/macOS) — chezmoi / zsh / zinit / starship / atuin を入れて apply まで行う
./setup

# このリポジトリの内容を $HOME に反映
chezmoi apply

# apply で何が起きるかプレビュー
chezmoi diff

# $HOME 側で編集した内容をリポジトリに取り込む
chezmoi add ~/.some-file

# chezmoi 管理下でファイルを編集（ソース側を開く）
chezmoi edit ~/.some-file
```

[setup](setup) は冪等: 各ステップで `command -v` による存在チェックを行い、既にあればスキップする。再実行して問題ない。

## zshrc の AGENT_MODE

[dot_config/zshrc](dot_config/zshrc) の冒頭近くに `AGENT_MODE=1` のときだけ走る短絡処理があり、`PS1='$ '` を設定し `unalias -a` した上で、zinit / starship / atuin / カスタム `cd` / `accept-line-or-ls` バインドの読み込み前に `return` する。これは意図的な設計で、AI エージェントのシェルにはプラグインなし・プロンプト解析で事故らない・ビルトインを上書きしない素の環境を渡したいため。zshrc に新しい対話機能を足すときは必ず `AGENT_MODE` ガードの**下**に置き、エージェントセッションに漏れないようにすること。

境界の引き方は「PATH を通すだけのものは上、対話の挙動を変えるものは下」。pyenv / nvm / pnpm / antigravity / windsurf はガードより**上**にあり、エージェント用シェルからも `node` や `python` が見える。逆に ssh ラッパー・alias・zle バインドはガードより下に置く。

> ⚠️ nvm や pnpm のインストーラは各端末の zshrc へ直接追記してくる。放置すると端末ごとに乖離し、`chezmoi apply` で消える事故になる（実際に WSL 端末で発生）。見つけたら存在チェック付き・`$HOME` 化してリポジトリ側へ取り込むこと。

## tmux の自動起動

[dot_config/zshrc](dot_config/zshrc) の `AGENT_MODE` ガード直下に、**Linux の対話シェルで tmux へ入る**ブロックがある。SSH 経由に限らず WSL ローカルでも起動する（セッションの永続化とウィンドウ管理が目的で、これはローカルでも欲しいため）。macOS は原則対象外 — WezTerm 自身の mux とタブで完結しており、`ssh-window.sh` の「1 OS ウィンドウ = 1 リモートホスト」の手前で tmux を挟むとリモート側と nested になる。例外は zshrc の `ZSH_TMUX_DARWIN_HOSTS` に列挙した Mac（ssh で入られる側。現在は `aimini`（= `aimac`、同じ Mac mini）で、`${HOST%%.*}` で照合して Linux と同じ処理に入る。

判定を触るときの注意:

- **WezTerm には tmux は無い。** WezTerm が持つのは自前の mux（タブ/ペイン/ウィンドウ）で、tmux とは別実装。`tmux -CC` 連携は使っていない。つまり tmux は接続先（WSL / リモート）に 1 つあるだけで、「WezTerm 側の tmux」は存在しない。ウィンドウを閉じるときの確認ダイアログは tmux ではなく WezTerm の `window_close_confirmation`（未設定なので既定の `AlwaysPrompt`）。
- **除外経路を削らないこと。** `CLAUDECODE` / `TERM_PROGRAM=vscode` / `TERM=dumb` はいずれも、tmux を挟むと壊れる経路。`SSH_CONNECTION` 条件を外して適用範囲が全対話シェルに広がったぶん、これらのガードが実質的な安全弁になっている。
- **`exit` を無条件に書かないこと。** tmux の起動に失敗したときは素のシェルへ落とす必要がある（`if tmux ...; then exit; fi` の形）。無条件 `exit` だと tmux が動かない環境でログインできなくなる。
- **入るセッションはセッション名で決め打ちしない。** かつては `tmux new-session -A -s main` だったが、これは `main` という名前のセッションしか見ないため、素の `tmux` で作られた `0` のようなセッションが残っている端末では別途 `main` が作られてしまう（実際に発生）。現在は `tmux list-sessions` の一覧から「未 attach 優先 → 最終利用が新しい順」で 1 つ選んで attach し、1 つも無いときだけ `new-session -A -s main` に落ちる。`-A -s main` のフォールバックは、attach 対象が直前に消えたときの取りこぼし防止も兼ねている。
- 設定ファイルは [dot_config/tmux/tmux.conf](dot_config/tmux/tmux.conf) → `~/.config/tmux/tmux.conf`。この置き場所を読むのは **tmux 3.1 以降**。それより古い tmux のホストでは読まれず既定設定になるので、prefix が `C-b` のままなら真っ先にバージョンを疑う（`tmux -V`）。
- **ペインの環境変数は生成時点で凍る。** `ssh -X` で入り直しても、開きっぱなしのペインの `DISPLAY` は古い値のまま（tmux サーバを `-X` なしの `ssh` で立てていれば空）で、X アプリが `cannot open display` になる。`update-environment` が更新するのは attach 時の**セッション環境**だけで、既に走っているペインのシェルには届かない。[dot_config/zshrc](dot_config/zshrc) の `tmux-refresh-env`（`preexec` フック）が `DISPLAY` / `XAUTHORITY` / `SSH_AUTH_SOCK` / `SSH_CONNECTION` をコマンドの実行直前に引き直してこれを吸収している。**`precmd` に移さないこと** — precmd はコマンドが終わってから走るので attach 直後の 1 発目が古い環境のままになる（空 Enter は `accept-line-or-ls` が `zle reset-prompt` を呼ぶだけなので precmd も走らない）。**引き直す変数を増やすときは `WEZTERM_*` を入れないこと** — [ssh-window.sh](dot_config/shell/ssh-window.sh) が `wezterm cli` を叩く直前に自前で引き直しており、WSL 経路では Windows 側の値が来るので二重管理が噛み合わなくなる。詳細と実測値は [README.md](README.md) の「ペインの環境変数を attach ごとに引き直す」。

- **WezTerm のタブ操作キーは、tmux の中では tmux のウィンドウ操作に化ける**（Cmd+T / Cmd+W / Cmd+数字 / Cmd+Shift+[ ] と Ctrl+Shift 系）。3 ファイルが組になっている: [dot_config/zshrc](dot_config/zshrc) の `wezterm-report-tmux`（precmd で user var `IN_TMUX` を送る）、[dot_config/tmux/tmux.conf](dot_config/tmux/tmux.conf) の `allow-passthrough on`（tmux 3.3 以降）、[dot_wezterm.lua](dot_wezterm.lua) の `tmux_or`。**prefix を変えたら `TMUX_PREFIX` も変えること。** 上書きする (key, mods) の組は `wezterm show-keys` の既定と揃えてあり、減らすと配列によって既定のタブ操作が顔を出す。**判定をプロセス名に変えないこと** — WSL は `wslhost.exe`、ssh 先は `ssh-reconnect` にしか見えない。
- **マウスのドラッグ終了（`MouseDragEnd1Pane`）を `copy-selection*` / `copy-pipe*` に戻さないこと。** これらは中身を見ずにクリップボード（OSC52）へ送るので、ウィンドウをクリックで前面に出すときの 1 セルのドラッグが、別のアプリでコピーした中身を 1〜2 文字や改行で上書きする（Windows で「Ctrl+Shift+V で貼れない」として実際に発生、2026-12-29）。現在は「同じ行で 1 セル以内」と「空白だけ」の選択を捨て、それ以外だけ `pipe-no-clear` → `tmux load-buffer -w` で送る。捨てたときは、遡っていなければコピーモードも抜ける（残ると次の貼り付けを tmux が黙って捨てる）。 tmux 側のこの判定は、行の境目をまたぐ微小ドラッグ（1 行ぶん丸ごと入る）やダブルクリックは防げない。フォーカスを移すクリックそのものは [dot_wezterm.lua](dot_wezterm.lua) の `swallow_mouse_click_on_window_focus = true` でペインへ渡さないようにしてある（既定は macOS だけ true）。**これを外さないこと。** Windows の `.wezterm.lua` は WSL ではなく Windows 側の `chezmoi apply` で配られる点に注意。

## 独自コマンドと PATH（`~/.local/bin`）

自作コマンドの置き場は [dot_local/bin/](dot_local/bin/) 一箇所で、`chezmoi apply` により
`~/.local/bin`（Windows は `%USERPROFILE%\.local\bin`）へ展開される。**ここに置けば全 OS で
名前だけで呼べる**のが設計意図なので、コマンドを増やすときに PATH をいじる必要はない。

PATH を通しているのは 2 箇所だけ:

- **WSL / Linux / macOS** — [dot_config/zshrc](dot_config/zshrc) 1 行目の
  `export PATH="$HOME/.local/bin:$PATH"`。`AGENT_MODE` ガードより上（PATH を通すだけなので）。
- **Windows** — [dot_config/powershell/profile.ps1](dot_config/powershell/profile.ps1)。
  PowerShell が実際に読む `$PROFILE.CurrentUserAllHosts` は Documents 配下で、
  ローカライズ＋ OneDrive 移設を受けるパス。chezmoi は 1 ソース → 1 固定宛先なので
  apply 時にこれを解決できない。そこで実体を `~/.config/powershell/profile.ps1` に置き、
  [setup.ps1](setup.ps1) の `Install-PowerShellProfile` が実プロファイルへ dot-source の
  1 行を**追記**する（symlink ではないので開発者モード不要・OneDrive 同期と無干渉、
  かつ端末固有の行を消さない）。

触るときの注意:

- **Windows 版は `.ps1` 拡張子を落とせない**（shebang が無く、コマンド解決が拡張子ベース）。
  ただし PowerShell は PATH 上の `.ps1` を拡張子なしで解決するため、`chezmoi-merge` と
  打てば動く（`.PS1` は `PATHEXT` に無いが PowerShell 独自に見に行く。cmd.exe は不可）。
  命名は既存に合わせ、bash 版は `executable_` 付き・PowerShell 版は付けない
  （`.ps1` に実行ビットは不要なため。`claude-notify.ps1` 等と同じ）。
- **`.ps1` は `.chezmoiignore` の windows ガードに入れる。** 他 OS に配っても無害だが、
  既存の `claude-notify.ps1` / `install-voicevox-engine.ps1` と方針を揃える。
- Windows 用ラッパから **WSL のコマンドへフォールバックしない。** WSL 側の chezmoi は
  `/home/<user>` を管理するので、Windows のプロファイルではなく WSL の dotfiles を
  操作してしまう。見つからなければ 127 で止めて導入方法を出す。

この基盤の利用例は `chezmoi-merge` と、LM Studio → Ollama → opencode を繋ぐ 3 本
（`lmstudio-to-ollama` / `ollama-to-opencode` / `lmstudio-to-opencode`）。いずれも
bash 版 + PowerShell 版の対で、判定ロジックを揃えて差分を最小にしてある。詳細は
[README.md](README.md) の「独自コマンド（`~/.local/bin`）」節。

ローカル LLM 系を触るときの注意（実測で踏んだもの）:

- **`.ps1` でネイティブコマンドの stderr をリダイレクトしないこと**（`2>$null` 等）。
  Windows PowerShell 5.1 はリダイレクトされた stderr 行を `NativeCommandError` に包むため、
  `$ErrorActionPreference = 'Stop'` だと終了ステータス 0 でも例外になる。
  `ollama stop`（未ロード時）で実際に落ちた。読み捨てたいときは事前に状態を見て呼ばない。
- **PowerShell の配列スプラッティングは位置引数になる。** `@($x, '-Switch')` を
  `& script @args` に渡すと `-Switch` が 2 つ目の位置引数として渡り、束縛に失敗する。
  名前付きで渡すならハッシュテーブルスプラッティングを使う。
- **`$args` は CmdletBinding 付きスクリプトでは予約名**なので変数として使わない。
- **bash で `[ cond ] && cmd` を文として書かない。** 条件が偽だと戻り値 1 が文の値になり
  `set -e` で落ちる。`if ... fi` にする。
- **opencode の設定はコンテキスト長を「モデル名のタグ」に焼き込む方式**にしてある。
  OpenAI 互換エンドポイントに `num_ctx` を渡す口が無いため。`OLLAMA_CONTEXT_LENGTH` を
  全体に設定する案は、VRAM に収まらないモデルを CPU へ追い出すので採らない。

## WezTerm と ssh ラッパー

ターミナルエミュレータは WezTerm。設定は [dot_wezterm.lua](dot_wezterm.lua) 1 本で、`wezterm.target_triple` を見て macOS / Windows を分岐する（chezmoi は 1 ソース → 1 宛先なので、`.chezmoitemplates` ではなくファイル内分岐で解決している）。

> ⚠️ **macOS では `unix_domains` / `default_gui_startup_args = {'connect','unix'}` を復活させないこと。** GUI が mux のクライアントになると、✗ でウィンドウを 1 枚閉じたときに WezTerm が「リモートセッションを殺さないための domain 全体の detach」を行い、**その mux の全ウィンドウが消える**（GUI ログの `detaching domain` → `domain detached panes: [18 個…]` が証拠。detach だけを止める設定は無い）。加えて自己接続によるペイン増殖・`kill-pane` で消せないゴースト・GUI より長生きする mux へのゴミ蓄積が起きる。unix domain の元々の狙いは tmux ペインから `wezterm cli` を刺すことだが、macOS では tmux を使っていないので当てはまらない。tmux を使う Linux ネイティブ用の分岐だけ残してある。Windows では `default_domain` を WSL domain に向けてあり、PowerShell は `Ctrl+Shift+D` のランチャか `wezterm start --domain local -- powershell.exe` で出す。

[dot_config/shell/ssh-window.sh](dot_config/shell/ssh-window.sh) は、対話ログイン目的の `ssh` を `wezterm cli spawn --new-window` で別ウィンドウへ飛ばす zsh 関数。[dot_config/zshrc](dot_config/zshrc) の末尾から source している。**判定ロジックは OS 共通で、差分は spawn コマンドの組み立てだけに閉じ込める**方針。触るときの注意:

- **`wezterm cli` を叩く前に `builtin cd` でランタイムディレクトリへ移ること。** WezTerm 20240203 の Windows 版は gui ソケットを相対パスで開くため、cwd がそこでないと接続できない。そして [dot_config/zshrc](dot_config/zshrc) の独自 `cd` は移動後に `ls` を出力するので、コマンド置換の中で素の `cd` を呼ぶと出力が値に混入して壊れる。`builtin` を外さないこと。
- ラッパーは「壊れても ssh が使えなくならない」ことが最優先。判定に迷う場合・spawn に失敗した場合は必ず `command ssh "$@"` にフォールバックする。
- **macOS / Linux では `wezterm cli spawn` に `--domain-name` を渡さないこと。** `unix` domain のペインでは `WEZTERM_UNIX_SOCKET` が mux サーバ自身を指すため、`--domain-name unix` を渡すと mux が自分自身へ接続しにいき、ウィンドウが増殖する（実測: spawn 1 回で pane id が 2 → 7 まで飛び、`cli list` に `kill-pane` でも消せないゴーストが残り、GUI 接続時に一斉に開く。GUI 不在の mux に対しては spawn が返ってこない）。domain を省けば「今いるサーバの既定 domain」に 1 枚だけ開く。**WSL だけは逆**で、`--domain-name WSL:<distro>` を外すと Windows の `ssh.exe` が起動するため指定が必須。`__ssh_window_domain` は WSL のときだけ非空にしてある。溜まったゴーストは mux を落とすまで消えない（`pkill -f wezterm-mux-server`、SIGTERM で落ちる。GUI も道連れ）。
- **ウィンドウが増える経路には歯止めを残すこと。** 疎通できないホストへの ssh は、ssh 自身がタイムアウトまで黙って粘る一方でラッパーは即座にプロンプトへ戻るため、連打や再試行ループのぶんだけウィンドウが積み上がる。しかも mux（`unix` domain / WSL domain）は GUI を閉じても生き残るので、溜まったウィンドウは次に GUI が繋いだ瞬間に一斉に開き直す（実測: 失敗した ssh ウィンドウが 8 枚 mux に residual していた）。現在は ① 同じ宛先のウィンドウが生きている間は開き直さず既存を前面に出す（`SSH_WINDOW_DUP=1` で明示的に 2 枚目を開ける。`[ssh-window:failed]` マーカーが出ているキー待ちウィンドウは閉じてから開き直す＝失敗を繰り返しても宛先あたり 1 枚）② 生存ウィンドウが `SSH_WINDOW_MAX`（既定 8）に達したらその場実行に落とす ③ 失敗時のキー待ちを 5 分で打ち切る、の 3 段で止めている。**「n 秒以内の再実行だけ抑止する」形にしないこと** — 人間の叩き直しは数秒〜十数秒間隔なので短いクールダウンは素通りし、7 秒間隔の 3 連打で 3 枚開くのを実測した。台帳は `$XDG_RUNTIME_DIR`（無ければ `$TMPDIR`）の `ssh-window-<uid>.panes`。`wezterm cli list` が引けないときは「開いてよい」側に倒す（ガードのせいで ssh が開けなくなる方が困るため）。
- **キー待ちのタイムアウトに `/bin/sh` を使わないこと。** Ubuntu の `/bin/sh` は dash で `read -t` が無く、macOS の `/bin/sh` は bash 3.2 で `read -t` のタイムアウト時の戻り値が 1（bash 4 以降の `>128` ではない）。戻り値では「非対応」と「時間切れ」を区別できないので、spawn するシェルを `/bin/bash` に選んで分岐そのものを消してある。
- **`exit_behavior` はグローバル設定なので触らない。** `'CloseOnCleanExit'` にすると ssh の失敗は読めるようになるが、zsh の `exit` は直前のコマンドの終了ステータスを返すため、通常のシェルペインまで残るようになる（実測済み）。失敗した ssh ウィンドウを残す仕事は、spawn するコマンドを `sh -c` で包んで終了コード 255（= ssh 自身のエラー）のときだけキー待ちすることで実現している。
- spawn に渡す `sh -c` のスクリプト文字列に**シングルクォートを含めないこと**。zsh → `wezterm.exe`(Windows) → `wsl.exe` → `sh` と 2 回境界を越える。空白・二重引用符・日本語が保たれることは検証済み。
- **WSL では `--domain-name` を外して spawn しないこと。** domain を外すと Windows 側の `ssh.exe` が起動し、WSL の `~/.ssh/config` も鍵も参照されない。domain 指定で失敗したときに domain 無しで開き直すフォールバックは macOS / Linux 経路にのみ入れてある（そちらは既定 domain もローカルなので安全）。
- WSL では WezTerm の環境変数（`WEZTERM_UNIX_SOCKET` / `WEZTERM_PANE`）が Windows 側から渡ってこない（検証済み）。tmux の環境変数を引き直す処理は macOS 経路でのみ意味を持つ。
- **ウィンドウの中身は [ssh-reconnect](dot_local/bin/executable_ssh-reconnect)。** 繋がった後に 255 で終わったら（スリープ復帰の Broken pipe 等）張り直し、リモートの tmux へ自動 attach で戻る。触るときの注意:
  - **スリープ跨ぎの切断を sshd / ssh_config の設定で直そうとしないこと。** 切っているのはサーバ側カーネルの再送打ち切り（`tcp_retries2` ≒ 15 分。寝ている間もリモート tmux の時計が書き込むため）で、sshd ではない（NAS の sshd は既定値のまま）。sshd に `ClientAliveInterval` を入れると寝ている相手を能動的に切るので悪化する。`ServerAliveInterval` もスリープ中はクライアントごと止まるので効かない。
  - **「繋がった後か」は `-o LocalCommand` で作る印のファイルで判定する。経過時間で推測しないこと** — 到達できないホストへの接続は SYN の再送で 2 分以上粘る。印をファイルにしているのは ssh が起動直後に fd 3 以降を閉じる（closefrom）ため。
  - **張り直しにも打ち切りを残すこと**（`SSH_RECONNECT_GIVEUP`、既定 600 秒）。数えるのは待った秒数でスリープ中は減らない。無制限にすると撤去したホストの窓が mux に永久に残る。
  - 諦めたときの `[ssh-window:failed]` マーカーは `__ssh_window_failed` が読むので、[ssh-window.sh](dot_config/shell/ssh-window.sh) のフォールバック（`ssh-reconnect` が無いときの inline hold）と文言を揃えること。
  - **spawn 先は呼び出し元シェルの環境を引き継がない。** `SSH_RECONNECT*` のような調整用の変数は `env` で明示的に渡している。増やすならそこにも足す。
  - macOS では WezTerm を Dock から起動すると spawn 先の bash が `/bin/bash` 3.2 になるので、3.2 で動く書き方を保つこと（`read -t` の時間切れは 3.2 だと 1、4 以降だと >128。「0 = キー入力 / それ以外 = 時間切れ」で見る）。
- **`~/.ssh/config` は丸ごと管理しない。** [private_dot_ssh/modify_private_config](private_dot_ssh/modify_private_config)（modify テンプレート）が既存の中身を残したまま、末尾に `Match all` + `Include ~/.ssh/config.d/dotfiles.conf` のブロックを置く（apply のたびに末尾へ移す）。**Include を先頭に移さないこと** — ssh_config は先勝ちなので、先頭の `Host *` が後ろのホスト個別設定を全部潰す。裏返しとして、端末の `~/.ssh/config` 本体に `Host *` の `ServerAliveInterval` が残っているとそちらが勝つ（効いている値は `ssh -G <host>`）。
- 詳細と無効化方法（`SSH_NO_NEW_WINDOW=1`）は [README.md](README.md) の「WezTerm」節。

## Claude Code と AI 関連の設定は uskn-harness が配る

Linux / macOS / WSL の `~/.claude`（settings.json、スキル、ユーザー層の CLAUDE.md）は [uskn-harness](https://github.com/uskanda/uskn-harness) が置く。dotfiles は [run_after_uskn-harness.sh.tmpl](run_after_uskn-harness.sh.tmpl) でハーネスを導入するだけ。

- Claude Code の設定・スキルの変更は、ハーネスへの PR で行う。
- **v1 の `uskn-harness sync` を呼ばないこと。** 2026-12-12 の作り直し（v2）で消えたコマンドで、新規 clone の端末では apply が失敗し、旧 checkout では `~/.claude/skills/uskn-notify` を置いて読み上げ hook を二重登録させていた。v2 は `uskn-harness install`（差分を示して `[y/N]` を尋ねる）で、**`--yes` を付けて自動で書かせないこと**（ハーネスの ADR-0005「人が実行したときだけ書く」）。run_after は clone を最新の `main` へ detach で進め（追跡ファイルの編集は `--force` で捨てる）、ハーネスのコミットが変わったときだけ端末で install を尋ねる。
- **ハーネスは `stable` ではなく `main` を追う**（2026-12-20 マスター決定）。ハーネスは更新が頻繁で、`stable` 追従だと clone・marketplace・install の参照が食い違って衝突していた。marketplace も `#main` で登録し、`#stable` で登録済みの端末は run_after が登録し直す（marketplace を remove するとプラグインも外れるので、直後の install で入れ直している）。
- [.chezmoiignore](.chezmoiignore) は Windows 以外で `.claude/` を除外し、読み上げ通知の 2 つ（`skills/claude-notify`、`skills/notify-kana`）だけを通している。除外を外すと、chezmoi がハーネスの置いた settings.json やスキルを上書きする。
- ハーネスへ移したものの旧コピーは [run_onchange_before_remove-migrated-claude-skills.sh.tmpl](run_onchange_before_remove-migrated-claude-skills.sh.tmpl) が消した（実ファイルだけ、symlink は残す）。中の通知コマンドの行は、ハーネス時代の名残。before スクリプトなので、再実行されても同じ apply の中で chezmoi が通知コマンドを置き直す。**このファイルを編集するとスキル名の一覧に当たる実ディレクトリが再び消えるので、触るなら影響を確かめること。**
- Windows ネイティブはハーネスの対象外。`dot_claude/settings.json.tmpl`（通知の hook 入り）と `dot_claude/skills/set-workspace-theme/` は Windows だけに配る**凍結した写し**。
- dotfiles でしか使わないスキル（chezmoi-merge、sync-claude-settings）と PowerShell の許可は、リポジトリ直下の [.claude/](.claude/)（プロジェクト層）に置く。chezmoi はソースの `.` で始まる名前を配らないので `$HOME` には出ない。
- ローカル LLM（lmstudio / ollama / opencode）と Fusion MCP は、端末の構成として dotfiles に残す。

## 読み上げ通知（claude-notify）は dotfiles が持つ

Claude Code の確認待ちと turn の終わりを読み上げる一式は、**dotfiles が責務を持つ**（2026-12 にハーネスの新版から外れたため、ハーネスのプラグイン uskn-notify から取り戻した）。全 OS で `chezmoi apply` だけで揃う。

- コマンドは [dot_local/bin/](dot_local/bin/) の `claude-notify*`、`claude-notify.ps1`、`install-voicevox-engine`、`install-kanalizer`。`claude-notify.ps1` は WSL にも配る（WSL の `claude-notify` が interop で隣の `.ps1` を起動する）。
- **hook は settings.json に書かない。** [dot_claude/skills/claude-notify/](dot_claude/skills/claude-notify/) は skills-dir プラグイン（`.claude-plugin/plugin.json` + `hooks/hooks.json`）で、Claude Code が `claude-notify@skills-dir` として読み込む。settings.json はハーネスが置くファイルなので、そこへ書き足すとハーネスの更新と衝突する。hook のコマンドは `~/.local/bin/claude-notify-hook` を絶対パスで呼ぶ（devcontainer が Mac の `~/.claude` と `~/.local/bin` を同じ絶対パスで bind-mount するため）。
- **Windows にはプラグインを配らない。** Windows は凍結した settings.json.tmpl が同じ hook を持っているので、配ると二重に鳴る。
- **重なった通知は捨てる（待たない）。** 目的は端末へ注意を向けることなので、ほかの通知の再生中と、鳴り終えてから `CLAUDE_NOTIFY_QUIET_SEC`（既定 10 秒）の間に来た通知は鳴らさない（2026-12-13 マスター決定。以前は順番待ちで全部鳴らしていた）。触るときの注意:
  - macOS は `/tmp/claude-notify-<uid>.lock`（mkdir のロック。中に保持者の PID と開始時刻）と `.last`（直前の終了時刻）。**`flock` に置き換えないこと**（macOS に無い）。**置き場を `$TMPDIR` にしないこと**（LaunchAgent の受信デーモンとターミナルで `$TMPDIR` が違い、別々のロックになる）。
  - 保持者が死んでいるか、`CLAUDE_NOTIFY_LOCK_STALE`（既定 120 秒）より長く握っているロックは奪う。固まった afplay 1 つで以後の通知が全部黙るのを防ぐため。
  - **Windows（Git Bash / WSL / 受信デーモン）の判定は `claude-notify.ps1` 側**（名前付き mutex `Local\claude-notify-play` と `%TEMP%\claude-notify.last`）。bash 側でやらないのは、Git Bash と WSL で `/tmp` が別の場所になり、受信デーモンは bash を通らないため。bash は `-QuietSec` を明示的に渡す（WSL の環境変数は `WSLENV` なしでは Windows へ渡らない）。
  - 黙らせたときも終了ステータスは 0。非 0 にすると呼び出し側がベルへフォールバックして結局鳴る。
  - 中継（SSH / devcontainer → デーモン、ntfy）は判定の外。鳴らす側の `claude-notify` / `.ps1` が判定する。
- **プロジェクトのスレッドのセッションは読み上げない**（2026-12-20）。`claude-notify-hook` の冒頭で `CLAUDE_CODE_CHILD_SESSION=1` / `CLAUDE_CODE_PROJECTS_SESSION` を見て黙って抜ける。**`CLAUDE_CODE_ENTRYPOINT` で判定しないこと** — スレッドが Mac 上で動くセッションも `claude-desktop` で、普段のデスクトップセッションと区別できない（実測）。リポジトリ名は worktree なら本体の名前（`--git-common-dir` の親）にする。デスクトップの worktree はディレクトリ名がランダム（`jovial-hawking-7cf2ac` 等）で、そのまま読むと何の作業か分からない。
- **確認待ちの催促（`claude-notify-nag`）は最初の 1 回を含めて `CLAUDE_NAG_MAX` 回（既定 3）で止める**（2026-12-14 マスター決定）。サーバ用の Mac は長く放置されるので、無制限に 10 分おきに鳴らし続けない。再開時は Claude Code の画面で気づける。0 で無制限。
- **一時 WAV の `mktemp` は X を末尾に置くこと。** BSD mktemp（macOS）は `.wav` のような接尾辞が続くと X を置き換えず、毎回同じ名前になって 2 件目が `say` に落ちる。afplay は RIFF ヘッダで形式を読むので拡張子は要らない。
- 読み上げの辞書 [dot_config/claude-notify/kana-dict.tsv](dot_config/claude-notify/kana-dict.tsv) は、`claude-notify-kana` が発話の前に英単語をこの読みへ置き換えるのに使う。スキル `notify-kana` がこのソースに行を書き足す。
- `~/.config/claude-notify/config.env`（中継の設定と token）は Windows 以外では chezmoi が描画しない。端末ごとに手で書く。

## プラットフォーム別の構成

- [setup](setup) (bash) — Ubuntu/WSL/macOS 用。`$OSTYPE` で分岐して `brew` と `apt` を使い分ける。macOS では最後に [dot_Brewfile](dot_Brewfile) を `brew bundle` で流し、`dockutil` で不要な標準アプリを Dock から外し（対象は `dock_remove` 配列）、入っているアプリを Dock の末尾に足す（対象は `dock_add` 配列。既に Dock にあるかは `dockutil --list` のファイル URL で判定する）。Dock の対象は**ラベルではなく bundle ID で書くこと**。ラベルは日本語化されていて（`マップ` 等）言語設定で変わる。`dockutil --remove` は対象が Dock に無いと終了コード 1 を返すので、再実行時の 1 は失敗扱いしない。
- [setup.ps1](setup.ps1) — Windows 専用。`Install-Terminal` で WezTerm と Alacritty を winget から入れる（未導入なら install、導入済みなら upgrade。対象ターミナルが起動中は MSI がそれを閉じてしまうためスキップ）。Alacritty だけは設定を `%APPDATA%\alacritty` にシンボリックリンクする必要がある。WezTerm は `%USERPROFILE%\.wezterm.lua` を直接読むので chezmoi が置いたままでよく、存在チェックのみ。管理者 Powershell 必須。重い処理は Unix 版 `setup` の `INSTALL_*` と同じく opt-in（`-Winget` / `-Fusion` / `-Voicevox`、または `INSTALL_WINGET=1` 等）。
  > ⚠️ **実行ポリシーは `Set-UserExecutionPolicy` が `CurrentUser` = `RemoteSigned` を入れる**（`Install-PowerShellProfile` の直前）。クライアント版 Windows の既定は `Restricted` で `.ps1` が一切走らず、プロファイルのシムが正しく追記されていても毎回「スクリプトの実行が無効」で落ちる（＝ `~/.local/bin` が PATH に入らない）。README の `-Scope Process` の Bypass は `setup.ps1` 自身のためだけの一時設定なので、これを外すと恒久対応が消える。`MachinePolicy` / `UserPolicy` が `Undefined` 以外なら GPO 管理下なので警告してスキップする（黙って成功に見せない）。
  > ⚠️ **`.ps1` に日本語コメントを書かないこと**（`setup.ps1` に限らず、このリポジトリが配る `.ps1` すべて）。Windows PowerShell 5.1 は BOM なし `.ps1` を ANSI（日本語環境では CP932）として読むため、UTF-8 の日本語がバイト単位で誤解釈され、CP932 の 2 バイト対が行末のバッククォート等を飲み込んでパースエラーになる。コメントは英語（ASCII）で書く。文字列内の `—` は後続がスペースなら実害がないので既存箇所はそのまま。
- [dot_Brewfile](dot_Brewfile) — macOS 用パッケージ一覧（wezterm / karabiner-elements などの GUI cask も含む）。
- [win_main_apps.json](win_main_apps.json) — Windows アプリ一覧（`winget export` の書式だが**中身は手入れ済みの抜粋**）。`setup.ps1 -Winget` が `winget import` で流し込む Brewfile 相当。`--no-upgrade --ignore-unavailable` 付きなので再実行は冪等（未導入のものだけ入る）。
  > ⚠️ **`winget export -o .\win_main_apps.json` で上書きしないこと。** 生の export は 22 件 → 83 件に膨れ、VCRedist / WindowsAppRuntime / .NET ランタイム / VCLibs など依存で入ったものを大量に含む（実測）。それを `import` すると新品の PC に不要なランタイムを撒く。増減は `PackageIdentifier` を手で足し引きする。参照したいときだけ `winget export -o $env:TEMP\winget-now.json` と別ファイルへ吐く。
- VSCode の `settings.json` は 3 OS 分のラッパ + 共有テンプレート構成。端末ごとに有無が変わる値（docker / im-select / 社用証明書）は `lookPath` と `stat` で存在確認してから出力し、無ければキーごと省略する。詳細は [README.md](README.md) の「VSCode ユーザー設定」。
  > ⚠️ **「全ウィンドウが黄色いタイトルバーになった」は VSCode のバグではない。** `window.title` / `workbench.colorTheme` / `workbench.colorCustomizations` は window スコープなので、workspace 設定に置いた値はそのウィンドウにしか効かない。全ウィンドウに出ているなら **user settings に混入している**。**user へ書き込んでいた真犯人は VSCodeVim の `vim.statusBarColorControl`**: モードが変わるたびに `workbench.colorCustomizations` の有効値（user + workspace の合成）を user スコープへ丸ごと書き戻すので、どこか 1 つの workspace の色が全ウィンドウへ昇格する。テンプレートで `false` にしてあるので **true に戻さないこと**（3 度目は、金色を消すコミットを pull していなかった WSL の作業ツリーから持ち込まれた）。混入元だった金色 `#C79400` の `titleBar.*` / `activityBar.*` は 2 度再発したので [.vscode/settings.json](.vscode/settings.json) から**削除済み**（識別は `workbench.colorTheme` の Kimbie Dark と `window.title` の ⚙️ だけで付ける）。**ここに `workbench.colorCustomizations` を復活させないこと。** chezmoi が配る `workbench.colorCustomizations` は `statusBar.*`（`#005f5f`）の 5 キーだけなので、`chezmoi diff <settings.json のパス>` で混入は一目で分かる。復旧は混入した端末すべてで `chezmoi apply --force`。`settingsSync.ignoredSettings` に `workbench.colorCustomizations` / `window.title` を入れて Sync 経由の伝播は止めてあるが（再発時の sync スナップショットに金色は 1 件も無く、混入はその端末での直接書き込みだった）、**既に各端末に残った値は消えない**。手順は [README.md](README.md) の「全ウィンドウが同じ色／同じタイトルになったとき」。
- Colima 関連（`dot_colima/`、`Library/LaunchAgents/com.user.colima-*`、`executable_dot_wakeup`）は macOS 専用。colima 本体の自動起動は [dot_Brewfile](dot_Brewfile) の `start_service: true` が担い、生成される `homebrew.mxcl.colima.plist` は chezmoi では追跡しない。
