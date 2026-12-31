-- ~/.wezterm.lua — macOS / Windows 共通の WezTerm 設定
--
-- 対になるシェル側の実装は ~/.config/shell/ssh-window.sh（chezmoi ソースは
-- dot_config/shell/ssh-window.sh）。対話ログイン目的の ssh を、この設定が用意した
-- mux へ `wezterm cli spawn --new-window` で飛ばし、「1 OS ウィンドウ = 1 リモート
-- ホスト」を維持して nested tmux を避ける。
--
-- chezmoi は 1 ソース → 1 宛先なので、OS 分岐はこのファイルの中で
-- wezterm.target_triple を見て行う。

local wezterm = require 'wezterm'
local act = wezterm.action
local config = wezterm.config_builder()

local is_windows = wezterm.target_triple:find 'windows' ~= nil
local is_macos = wezterm.target_triple:find 'darwin' ~= nil

-- ---------------------------------------------------------------------------
-- 見た目 / 操作感（Alacritty の設定からの移植）
-- ---------------------------------------------------------------------------
-- font_with_fallback にしておくと、UDEV Gothic NF が入っていない端末でも
-- 起動時に落ちずに既定フォントへ落ちる。
config.font = wezterm.font_with_fallback { 'UDEV Gothic NF', 'Menlo', 'Consolas' }
-- WezTerm の既定は 12.0（IncreaseFontSize は 1 回 10% 拡大なので 3 回で ≒ 16.0）。
-- そこから手元で調整した値。
config.font_size = 17.5
-- タブが 1 枚のときはタブバーを隠す。ssh ウィンドウはタブ 1 枚なので
-- ssh-window.sh が付けた "ssh: <host>" がタブバーからは見えなくなるが、
-- 下の format-window-title で OS ウィンドウのタイトルにも同じ文字列を出して
-- いるため、タイトルバー / タスクバー / Alt+Tab では引き続き判別できる。
config.hide_tab_bar_if_only_one_tab = true

-- 右クリックでペースト（Ctrl+Shift+C / Ctrl+Shift+V は WezTerm の既定なので不要）
config.mouse_bindings = {
  {
    event = { Down = { streak = 1, button = 'Right' } },
    mods = 'NONE',
    action = act.PasteFrom 'Clipboard',
  },
}

-- ウィンドウを前面に出すためのクリックは、フォーカスを移すだけにしてペインへ渡さない。
-- 既定は macOS だけ true で、Windows / Linux は false（クリックがそのままペインへ届く）。
-- false のままだと、別のアプリでコピーしてからこのウィンドウをクリックした瞬間に
-- tmux（mouse on）がそれを受け取り、マウスがわずかに動いていればドラッグ = コピーとして
-- 手元のクリップボードを上書きする。行の境目をまたぐと 1 行ぶん丸ごと入るので、
-- tmux.conf 側の「1 セル以内は捨てる」だけでは防ぎきれない。貼りたかった中身が消えて
-- 「Ctrl+Shift+V で貼れない」に見える（Windows で実際に発生）。全 OS で true に揃える。
config.swallow_mouse_click_on_window_focus = true

-- ---------------------------------------------------------------------------
-- タブ / OS ウィンドウのタイトル
-- ---------------------------------------------------------------------------
-- ssh-window.sh は spawn したタブに `wezterm cli set-tab-title` で
-- "ssh: <host>" を付ける。それをそのまま OS ウィンドウのタイトルにも出すことで、
-- Windows のタスクバーや Alt+Tab、macOS の Mission Control でどのウィンドウが
-- どのホストなのかが分かるようにする。
local function title_for(tab)
  local title = tab.tab_title
  if title ~= nil and title ~= '' then
    return title   -- set-tab-title で明示されたもの（= "ssh: <host>"）が最優先
  end

  local p = tab.active_pane
  if p == nil then return 'WezTerm' end

  -- Windows 側からは WSL の中で動いているプロセスが見えず、ペインのタイトルが
  -- wslhost.exe（interop のホストプロセス名）になってしまう。素の状態では
  -- どのウィンドウも wslhost.exe と表示されて役に立たないので、ドメイン名で
  -- 判定して WSL と出す。
  if p.domain_name ~= nil and p.domain_name:match '^WSL:' then
    return 'WSL'
  end

  return p.title or 'WezTerm'
end

wezterm.on('format-window-title', function(tab, pane, tabs, panes, config)
  return title_for(tab)
end)

-- タブバー側も揃える。片方だけ wslhost.exe のままだとちぐはぐになる。
wezterm.on('format-tab-title', function(tab, tabs, panes, config, hover, max_width)
  local width = max_width - 2
  if width < 1 then width = 1 end
  return ' ' .. wezterm.truncate_right(title_for(tab), width) .. ' '
end)

-- ---------------------------------------------------------------------------
-- ペインを閉じる条件
-- ---------------------------------------------------------------------------
-- 'CloseOnCleanExit' にすれば ssh 失敗時にウィンドウが残ってエラーを読めるが、
-- 通常のシェルペインまで巻き添えになる。zsh の `exit` は直前のコマンドの終了
-- ステータスをそのまま返すため、「失敗したコマンドの直後に exit」でペインが
-- 残ってしまう（実測で確認済み）。日常の邪魔になるのでここは既定の 'Close'。
--
-- ssh ウィンドウを失敗時だけ残す仕事は ~/.config/shell/ssh-window.sh 側が持つ。
-- spawn するコマンドを `sh -c 'ssh "$@"; 失敗ならキー待ち'` の形にしてあるので、
-- グローバル設定を触らずに「エラーが読める」を実現できる。
config.exit_behavior = 'Close'

if is_windows then
  -- -------------------------------------------------------------------------
  -- Windows: 既定を WSL に倒しつつ、PowerShell / cmd もすぐ出せるようにする
  -- -------------------------------------------------------------------------
  -- `wsl -l -v` の各 distro が "WSL:<distro>" という名前の domain として登録される。
  -- ssh-window.sh 側もこの命名（WSL:$WSL_DISTRO_NAME）を前提にしている。
  local wsl_domains = wezterm.default_wsl_domains()
  config.wsl_domains = wsl_domains

  -- 普段は WSL に住んでいるので既定を WSL 側にする。distro 名が違う端末でも
  -- 壊れないよう、Ubuntu が無ければ先頭の WSL domain にフォールバックする。
  local preferred = nil
  for _, d in ipairs(wsl_domains) do
    if d.name == 'WSL:Ubuntu' then preferred = d.name end
  end
  if not preferred and wsl_domains[1] then preferred = wsl_domains[1].name end
  if preferred then config.default_domain = preferred end

  -- ランチャ (Ctrl+Shift+D) から選べる起動先。CLI からは
  --   wezterm start                                  → 既定 (WSL)
  --   wezterm start --domain local -- powershell.exe → PowerShell
  -- でも切り替えられる。
  config.launch_menu = {
    { label = 'PowerShell', domain = { DomainName = 'local' }, args = { 'powershell.exe', '-NoLogo' } },
    { label = 'Command Prompt', domain = { DomainName = 'local' }, args = { 'cmd.exe' } },
  }
  if preferred then
    table.insert(config.launch_menu, 1, { label = preferred, domain = { DomainName = preferred } })
  end
elseif not is_macos then
  -- -------------------------------------------------------------------------
  -- Linux (ネイティブ): mux を unix domain に固定する
  -- -------------------------------------------------------------------------
  -- GUI が自前で作る gui-sock-<pid> は WezTerm を再起動するたびにパスが変わる。
  -- 先に起動していた tmux サーバは古い WEZTERM_UNIX_SOCKET を握ったままなので、
  -- そのままだと再起動後に tmux ペインから `wezterm cli` が刺さらない。
  -- 名前付き unix domain はパスが固定なのでこの問題が起きない。
  config.unix_domains = {
    { name = 'unix' },
  }
  -- GUI を引数なしで起動したとき `wezterm connect unix` として振る舞わせ、
  -- すべてのペインを同じ mux に乗せる。
  config.default_gui_startup_args = { 'connect', 'unix' }
end

-- ---------------------------------------------------------------------------
-- macOS で unix domain を使わない理由（消さないこと）
-- ---------------------------------------------------------------------------
-- 以前は macOS でも上と同じ unix domain + `connect unix` を設定していたが、
-- 実測で次の 4 つが起きたのでやめた。GUI はローカル端末として素直に動かす。
--
--  1. ✗ でウィンドウを 1 枚閉じると、その mux の**全ウィンドウ**が消える。
--     WezTerm はクライアント domain のウィンドウを閉じるとき、リモートの
--     セッションを殺さないよう「domain ごと detach」する。GUI ログに
--     `detaching domain` → `domain detached panes: [18 個…]` が残る。
--     この detach だけを止める設定は無い。
--  2. `wezterm cli spawn --domain-name unix` を mux 自身に投げると自己接続になり、
--     spawn 1 回で pane id が 2 → 7 まで飛ぶ（ssh-window.sh 側の注記も参照）。
--  3. `cli list` に実体のないゴーストが残る。`kill-pane` しても "no such pane"
--     で消せず、GUI を繋ぐたびにウィンドウとして一斉に開く。
--  4. GUI を閉じても mux が生き残るため、上記のゴミが日をまたいで蓄積する。
--
-- unix domain を入れた元々の狙いは「tmux ペインから `wezterm cli` を刺す」こと
-- だが、macOS では tmux を使っていない（自動起動は Linux/WSL のみ。CLAUDE.md
-- 参照）ので、そもそも当てはまらない。Linux ネイティブでは tmux を使うため
-- 上の分岐に残してある。

-- ---------------------------------------------------------------------------
-- キーバインド
-- ---------------------------------------------------------------------------
-- 新規タブ/ウィンドウの既定 (Ctrl+Shift+T / Ctrl+Shift+N) は CurrentPaneDomain
-- なのでそのまま使う。ここで DomainName を固定したバインドを足すと、そのタブだけ
-- 別の mux にぶら下がって `wezterm cli` の対象がずれるので注意。
config.keys = {
  -- 起動先ランチャ: WSL / PowerShell / cmd と、登録済み domain を横断で選ぶ
  {
    key = 'd',
    mods = 'CTRL|SHIFT',
    action = act.ShowLauncherArgs { flags = 'FUZZY|LAUNCH_MENU_ITEMS|DOMAINS' },
  },
  -- Shift+Enter で「ESC + CR」（= Alt+Enter と同じ列）を送る。Claude Code の入力欄は
  -- これを改行として受ける。WezTerm 単体なら Shift+Enter をそのまま判別できるが、
  -- tmux を挟むと修飾が落ちてただの Enter になるので、tmux を素通りする列に直す。
  { key = 'Enter', mods = 'SHIFT', action = act.SendString '\x1b\r' },
}

-- ---------------------------------------------------------------------------
-- タブ操作のキーを、tmux の中では tmux のウィンドウ操作にする
-- ---------------------------------------------------------------------------
-- tmux は接続先（WSL / リモート / aimini）にあり、ウィンドウ管理はそちらが持つ。
-- 一方 Cmd+T などは WezTerm のタブを作るので、tmux の中で押すと「tmux の外に
-- もう 1 枚」が出来てしまう。そこで、ペインが tmux の中にいるときだけ同じキーを
-- tmux の操作（prefix + キー）として送り、どこにいても同じ指の動きにする。
--
-- 「tmux の中か」は zshrc の wezterm-report-tmux がプロンプトのたびに user var
-- IN_TMUX（1 / 0）で知らせてくる（tmux の中からは allow-passthrough を通る）。
-- フォアグラウンドのプロセス名では判定できない: WSL は wslhost.exe、ssh 先は
-- ssh-reconnect にしか見えない。知らせが来ていないペイン（PowerShell、zshrc を
-- 配っていないホスト）は IN_TMUX が nil なので、WezTerm 既定の動作のままになる。
--
-- TMUX_PREFIX は tmux.conf の prefix（C-j = LF）と揃えること。
local TMUX_PREFIX = '\x0a'

local function tmux_or(tmux_key, fallback)
  return wezterm.action_callback(function(window, pane)
    local ok, vars = pcall(function() return pane:get_user_vars() end)
    if ok and vars and vars.IN_TMUX == '1' then
      window:perform_action(act.SendString(TMUX_PREFIX .. tmux_key), pane)
    else
      window:perform_action(fallback, pane)
    end
  end)
end

-- 上書きする (key, mods) は WezTerm の既定（`wezterm show-keys`）と同じ組にする。
-- 既定は同じ操作を大文字 / 記号の別表記でも登録しているので、片方だけ上書きすると
-- キーボード配列によって効いたり効かなかったりする。
local function bind_all(pairs_, action)
  for _, km in ipairs(pairs_) do
    table.insert(config.keys, { key = km[1], mods = km[2], action = action })
  end
end

-- 新規: Cmd+T / Ctrl+Shift+T → prefix c
bind_all(
  { { 't', 'SUPER' }, { 't', 'CTRL|SHIFT' }, { 'T', 'CTRL' }, { 'T', 'CTRL|SHIFT' } },
  tmux_or('c', act.SpawnTab 'CurrentPaneDomain'))
-- 閉じる: Cmd+W / Ctrl+Shift+W → prefix &（tmux 側が y/n を尋ねる）
bind_all(
  { { 'w', 'SUPER' }, { 'w', 'CTRL|SHIFT' }, { 'W', 'CTRL' }, { 'W', 'CTRL|SHIFT' } },
  tmux_or('&', act.CloseCurrentTab { confirm = true }))
-- 前へ / 次へ: Cmd+Shift+[ ]、Ctrl+(Shift+)Tab、Ctrl+PageUp/PageDown → prefix p / n
bind_all(
  { { '[', 'SUPER|SHIFT' }, { '{', 'SUPER' }, { '{', 'SUPER|SHIFT' },
    { 'Tab', 'CTRL|SHIFT' }, { 'PageUp', 'CTRL' } },
  tmux_or('p', act.ActivateTabRelative(-1)))
bind_all(
  { { ']', 'SUPER|SHIFT' }, { '}', 'SUPER' }, { '}', 'SUPER|SHIFT' },
    { 'Tab', 'CTRL' }, { 'PageDown', 'CTRL' } },
  tmux_or('n', act.ActivateTabRelative(1)))
-- 番号で選ぶ: Cmd+1〜9 / Ctrl+Shift+1〜9 → prefix 1〜9（tmux.conf は base-index 1）。
-- tmux の外では既定どおり 9 が「最後のタブ」。記号は US 配列で Shift+数字が出す文字。
local shifted = { '!', '@', '#', '$', '%', '^', '&', '*', '(' }
for i = 1, 9 do
  local n = tostring(i)
  bind_all(
    { { n, 'SUPER' }, { n, 'CTRL|SHIFT' }, { shifted[i], 'CTRL' }, { shifted[i], 'CTRL|SHIFT' } },
    tmux_or(n, act.ActivateTab(i == 9 and -1 or i - 1)))
end

return config
