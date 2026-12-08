local wezterm = require 'wezterm'
local act = wezterm.action

local config = wezterm.config_builder()

-- ============================================================
-- AGENT SSH PROFILE & DASHBOARD PATH (PORTABLE)
-- ============================================================

local MONITOR_DIR = wezterm.home_dir .. '/.config/wezterm-agent-monitor'
local ok_local, local_cfg = pcall(dofile, MONITOR_DIR .. '/local.lua')
if not ok_local or type(local_cfg) ~= 'table' then
  local_cfg = {}
end

local AGENT_SSH_USER = local_cfg.ssh_user or os.getenv('WEZTERM_AGENT_SSH_USER') or 'your-user'
local AGENT_SSH_HOST = local_cfg.ssh_host or os.getenv('WEZTERM_AGENT_SSH_HOST') or 'your-linux-host'
local AGENT_PROFILE_LABEL = local_cfg.ssh_label or ('Agent SSH - Linux (' .. AGENT_SSH_HOST .. ')')
local AGENT_SSH_ARGS = { 'ssh', AGENT_SSH_USER .. '@' .. AGENT_SSH_HOST }

local DASHBOARD_SCRIPT = MONITOR_DIR .. '/dashboard.mjs'
local DASHBOARD_ARGS = { 'node', DASHBOARD_SCRIPT }
local DASHBOARD_STATE_FILE = wezterm.home_dir .. '/.gemini/config/wezterm-agent-dashboard.json'

local agent_tabs = {}
local agent_last_state = {}
local agent_state_since = {}
local last_dashboard_sig = ''

-- ============================================================
-- SHELL
-- ============================================================

config.default_prog = { 'pwsh.exe', '-NoLogo' }

-- ============================================================
-- HARDWARE / PERFORMANCE (Tối ưu nhẹ, mát máy trên Windows)
-- ============================================================

config.front_end = 'WebGpu'
config.webgpu_power_preference = 'LowPower' -- Ép dùng card onboard
config.max_fps = 60
config.animation_fps = 1
config.cursor_blink_rate = 500
config.status_update_interval = 1000

-- ============================================================
-- UI & MINIMALIST FLAT 2D DARK THEME (Teal accent)
-- ============================================================

config.font = wezterm.font_with_fallback {
  'JetBrains Mono',
  'Cascadia Mono',
}
config.font_size = 11.0

config.window_decorations = 'RESIZE'
config.use_fancy_tab_bar = false
config.hide_tab_bar_if_only_one_tab = false
config.tab_max_width = 36

config.scrollback_lines = 20000
config.default_cursor_style = 'BlinkingBar'
config.audible_bell = 'Disabled'
config.adjust_window_size_when_changing_font_size = false

-- Flat 2D dark-mode palette (no backdrop blur / no opacity)
config.colors = {
  foreground = '#e2e8f0',
  background = '#0f1419',
  cursor_bg = '#14b8a6',
  cursor_fg = '#0f1419',
  cursor_border = '#14b8a6',
  selection_fg = '#f8fafc',
  selection_bg = '#0d9488',
  scrollbar_thumb = '#1e293b',
  split = '#1e293b',

  ansi = {
    '#1e293b', -- black
    '#f87171', -- red
    '#34d399', -- green
    '#fbbf24', -- yellow
    '#38bdf8', -- blue
    '#a78bfa', -- magenta
    '#14b8a6', -- cyan (Teal)
    '#cbd5e1', -- white
  },
  brights = {
    '#475569', -- bright black
    '#fca5a5', -- bright red
    '#6ee7b7', -- bright green
    '#fde68a', -- bright yellow
    '#7dd3fc', -- bright blue
    '#c4b5fd', -- bright magenta
    '#2dd4bf', -- bright cyan (Teal)
    '#f8fafc', -- bright white
  },

  tab_bar = {
    background = '#090d11',
    active_tab = {
      bg_color = '#1e293b',
      fg_color = '#14b8a6',
      intensity = 'Bold',
    },
    inactive_tab = {
      bg_color = '#0f1419',
      fg_color = '#94a3b8',
    },
    inactive_tab_hover = {
      bg_color = '#16202a',
      fg_color = '#cbd5e1',
    },
    new_tab = {
      bg_color = '#090d11',
      fg_color = '#64748b',
    },
    new_tab_hover = {
      bg_color = '#16202a',
      fg_color = '#14b8a6',
    },
  },
}

-- ============================================================
-- LAUNCH MENU (Agent Profile)
-- ============================================================

config.launch_menu = {
  {
    label = AGENT_PROFILE_LABEL,
    args = AGENT_SSH_ARGS,
  },
  {
    label = 'Agent Monitor (Dashboard)',
    args = DASHBOARD_ARGS,
  },
  {
    label = 'PowerShell (Local)',
    args = { 'pwsh.exe', '-NoLogo' },
  },
}

-- ============================================================
-- LEADER: CTRL + SHIFT + SPACE
-- ============================================================

config.leader = {
  key = 'Space',
  mods = 'CTRL|SHIFT',
  timeout_milliseconds = 2000,
}

-- ============================================================
-- KEYS
-- ============================================================

config.keys = {
  -- ----------------------------------------------------------
  -- AGENT PROFILE SHORTCUT
  -- ----------------------------------------------------------

  -- Ctrl+Shift+A: Mở nhanh tab Agent SSH tới máy B
  {
    key = 'A',
    mods = 'CTRL|SHIFT',
    action = wezterm.action_callback(function(window, _pane)
      local tab = window:mux_window():spawn_tab {
        args = AGENT_SSH_ARGS,
      }
      if tab then
        agent_tabs[tostring(tab:tab_id())] = true
      end
    end),
  },

  -- Ctrl+Shift+D: Chia 30% bên phải hiển thị Agent Monitor Dashboard
  {
    key = 'D',
    mods = 'CTRL|SHIFT',
    action = act.SplitPane {
      direction = 'Right',
      command = {
        args = DASHBOARD_ARGS,
      },
      size = {
        Percent = 30,
      },
    },
  },

  -- ----------------------------------------------------------
  -- HELP / DISCOVERY
  -- ----------------------------------------------------------

  -- Leader + p = Command Palette
  {
    key = 'p',
    mods = 'LEADER',
    action = act.ActivateCommandPalette,
  },

  -- Leader + q = Quick Select
  {
    key = 'q',
    mods = 'LEADER',
    action = act.QuickSelect,
  },

  -- ----------------------------------------------------------
  -- PANES
  -- ----------------------------------------------------------

  -- right pane
  {
    key = 'v',
    mods = 'LEADER',
    action = act.SplitHorizontal {
      domain = 'CurrentPaneDomain',
    },
  },

  -- bottom pane
  {
    key = 's',
    mods = 'LEADER',
    action = act.SplitVertical {
      domain = 'CurrentPaneDomain',
    },
  },

  {
    key = 'h',
    mods = 'LEADER',
    action = act.ActivatePaneDirection 'Left',
  },

  {
    key = 'j',
    mods = 'LEADER',
    action = act.ActivatePaneDirection 'Down',
  },

  {
    key = 'k',
    mods = 'LEADER',
    action = act.ActivatePaneDirection 'Up',
  },

  {
    key = 'l',
    mods = 'LEADER',
    action = act.ActivatePaneDirection 'Right',
  },

  {
    key = 'z',
    mods = 'LEADER',
    action = act.TogglePaneZoomState,
  },

  {
    key = 'x',
    mods = 'LEADER',
    action = act.CloseCurrentPane {
      confirm = true,
    },
  },

  -- ----------------------------------------------------------
  -- TABS
  -- ----------------------------------------------------------

  {
    key = 't',
    mods = 'LEADER',
    action = act.SpawnTab 'CurrentPaneDomain',
  },

  {
    key = 'n',
    mods = 'LEADER',
    action = act.ActivateTabRelative(1),
  },

  {
    key = 'b',
    mods = 'LEADER',
    action = act.ActivateTabRelative(-1),
  },

  -- ----------------------------------------------------------
  -- CODING TOOLS
  -- ----------------------------------------------------------

  -- Leader + g = Lazygit in new pane
  {
    key = 'g',
    mods = 'LEADER',
    action = act.SplitPane {
      direction = 'Right',
      command = {
        args = { 'lazygit' },
      },
      size = {
        Percent = 50,
      },
    },
  },

  -- Leader + d = Agent Monitor Dashboard trong tab riêng
  {
    key = 'd',
    mods = 'LEADER',
    action = act.SpawnCommandInNewTab {
      args = DASHBOARD_ARGS,
    },
  },

  -- Leader + e = Helix in new pane
  {
    key = 'e',
    mods = 'LEADER',
    action = act.SplitPane {
      direction = 'Right',
      command = {
        args = { 'hx', '.' },
      },
      size = {
        Percent = 50,
      },
    },
  },
}

-- ============================================================
-- AGENT STATUS TRACKING & NOTIFICATIONS (OSC 1337 SetUserVar)
-- ============================================================

local AGY_STATE_FILE = wezterm.home_dir .. '/.gemini/config/wezterm-agy-state.json'
local agy_state_cache = {}

local STATE_PRIORITY = {
  waiting = 4,
  running = 3,
  done = 2,
  idle = 1,
}

local function trim(s)
  if type(s) ~= 'string' then
    return ''
  end
  return (s:gsub('^%s*(.-)%s*$', '%1'))
end

local function normalize_state(raw)
  local s = trim(raw):lower()
  if s == 'running' or s == 'waiting' or s == 'done' or s == 'idle' then
    return s
  end
  return nil
end

local function basename_path(path)
  if type(path) ~= 'string' or path == '' then
    return ''
  end
  return path:gsub('.*[/\\]', '')
end

local function normalize_cwd(raw)
  if raw == nil then
    return ''
  end

  local s = ''
  if type(raw) == 'string' then
    s = raw
  else
    local ok_fp, fp = pcall(function()
      return raw.file_path
    end)
    if ok_fp and type(fp) == 'string' and fp ~= '' then
      s = fp
    else
      s = tostring(raw)
    end
  end

  s = trim(s)
  if s == '' then
    return ''
  end

  s = s:gsub('^file://[^/]*', '')
  s = s:gsub('%%(%x%x)', function(hex)
    return string.char(tonumber(hex, 16))
  end)
  s = s:gsub('\\', '/')
  s = s:gsub('^/([a-zA-Z]:)', '%1')
  s = s:gsub('/+$', '')
  return s:lower()
end

local function is_agy_pane(title, fg_process)
  local t = trim(title):lower()
  local fg = trim(fg_process):lower()
  if fg ~= '' and (fg:match('agy%.exe$') or fg:match('[/\\]agy$') or fg == 'agy') then
    return true
  end
  if t ~= '' and (t == 'agy' or t == 'agy.exe' or t:match('[/\\]agy%.exe$') or t:match('[/\\]agy$')) then
    return true
  end
  return false
end

local function reload_agy_state_file()
  local f = io.open(AGY_STATE_FILE, 'r')
  if not f then
    agy_state_cache = {}
    return
  end

  local content = f:read('*a')
  f:close()

  if not content or trim(content) == '' then
    agy_state_cache = {}
    return
  end

  local ok, parsed = pcall(wezterm.json_parse, content)
  if not ok or type(parsed) ~= 'table' then
    agy_state_cache = {}
    return
  end

  local now = os.time()
  local fresh = {}
  for k, v in pairs(parsed) do
    if type(k) == 'string' and type(v) == 'table' then
      local ts = tonumber(v.updatedAt) or 0
      if ts == 0 or (now - ts) <= 86400 then
        fresh[k:lower()] = v
      end
    end
  end
  agy_state_cache = fresh
end

--- Nhận diện tab được mở qua launch_menu bằng Agent Profile SSH
local function detect_agent_profile_from_mux_tab(mux_tab)
  local tab_key = tostring(mux_tab:tab_id())
  if agent_tabs[tab_key] then
    return true
  end

  local ok_panes, panes = pcall(function()
    return mux_tab:panes()
  end)
  if not ok_panes or not panes then
    return false
  end

  for _, p in ipairs(panes) do
    local ok_info, info = pcall(function()
      return p:get_foreground_process_info()
    end)
    if ok_info and info and info.argv then
      local has_ssh = false
      local has_host = false
      for _, arg in ipairs(info.argv) do
        local lower = tostring(arg):lower()
        if lower == 'ssh' or lower:match('[/\\]ssh%.exe$') or lower:match('[/\\]ssh$') then
          has_ssh = true
        end
        if tostring(arg):find(AGENT_SSH_HOST, 1, true) then
          has_host = true
        end
      end
      if has_ssh and has_host then
        agent_tabs[tab_key] = true
        return true
      end
    end
  end

  return false
end

--- Đánh giá trạng thái tổng hợp của một tab từ các pane bên trong
local function evaluate_tab_agent(tab_id, pane_list, is_mux_panes)
  local is_profile_tab = agent_tabs[tostring(tab_id)] == true
  local has_agent_var = false
  local opted_out = false
  local best_state = nil
  local best_prio = 0
  local best_name = nil
  local best_source = nil
  local fallback_name = nil

  for _, p in ipairs(pane_list) do
    local vars
    if is_mux_panes then
      local ok, res = pcall(function()
        return p:get_user_vars()
      end)
      vars = (ok and res) or {}
    else
      vars = (p and p.user_vars) or {}
    end

    if vars.IS_AGENT == '0' then
      opted_out = true
    else
      local st = normalize_state(vars.AGENT_STATE)
      local pane_name = trim(vars.AGENT_NAME)
      if pane_name ~= '' and not fallback_name then
        fallback_name = pane_name
      end

      if vars.IS_AGENT == '1' or st ~= nil then
        has_agent_var = true
        local pane_source = 'osc'
        if pane_name:match('^pi:') then
          pane_source = 'pi'
        elseif is_profile_tab then
          pane_source = 'ssh'
        end

        local prio = STATE_PRIORITY[st or 'idle'] or 0
        if prio > best_prio then
          best_prio = prio
          best_state = st or 'idle'
          best_source = pane_source
          if pane_name ~= '' then
            best_name = pane_name
          end
        end
      else
        local p_title, p_fg, p_cwd = '', '', nil
        if is_mux_panes then
          local ok_t, t = pcall(function() return p:get_title() end)
          if ok_t then p_title = t or '' end
          local ok_f, fg = pcall(function() return p:get_foreground_process_name() end)
          if ok_f then p_fg = fg or '' end
          local ok_c, c = pcall(function() return p:get_current_working_dir() end)
          if ok_c then p_cwd = c end
        elseif p then
          p_title = p.title or ''
          p_fg = p.foreground_process_name or ''
          p_cwd = p.current_working_dir
        end

        if is_agy_pane(p_title, p_fg) then
          has_agent_var = true
          local norm_cwd = normalize_cwd(p_cwd)
          local entry = norm_cwd ~= '' and agy_state_cache[norm_cwd] or nil
          local agy_st = normalize_state(entry and entry.state) or 'idle'
          local agy_name = trim(entry and entry.name)
          if agy_name == '' and norm_cwd ~= '' then
            agy_name = basename_path(norm_cwd)
          end
          if agy_name ~= '' and not fallback_name then
            fallback_name = agy_name
          end

          local prio = STATE_PRIORITY[agy_st] or 0
          if prio > best_prio then
            best_prio = prio
            best_state = agy_st
            best_source = 'agy'
            if agy_name ~= '' then
              best_name = agy_name
            end
          end
        end
      end
    end
  end

  local is_agent = has_agent_var or (is_profile_tab and not opted_out)
  if not is_agent then
    return {
      is_agent = false,
      state = nil,
      name = nil,
      source = nil,
    }
  end

  return {
    is_agent = true,
    state = best_state or 'idle',
    name = best_name or fallback_name,
    source = best_source or (is_profile_tab and 'ssh' or 'osc'),
  }
end

local function get_mux_tab_display_name(mux_tab, agent_name)
  if agent_name and agent_name ~= '' then
    return agent_name
  end
  local ok_t, tab_title = pcall(function()
    return mux_tab:get_title()
  end)
  if ok_t and trim(tab_title) ~= '' then
    return trim(tab_title)
  end
  local ok_p, pane = pcall(function()
    return mux_tab:active_pane()
  end)
  if ok_p and pane then
    local ok_pt, pane_title = pcall(function()
      return pane:get_title()
    end)
    if ok_pt and trim(pane_title) ~= '' then
      return trim(pane_title)
    end
  end
  return 'Agent'
end

local function track_state_transition(tab_id, state)
  local tab_key = tostring(tab_id)
  if agent_last_state[tab_key] ~= state or not agent_state_since[tab_key] then
    agent_last_state[tab_key] = state
    agent_state_since[tab_key] = os.time()
  end
end

local function write_dashboard_snapshot(fallback_mux_win)
  local ok_all, all_wins = pcall(function()
    return wezterm.mux.all_windows()
  end)
  local windows = (ok_all and all_wins and #all_wins > 0) and all_wins or { fallback_mux_win }

  local collected = {}
  local sig_parts = {}

  for _, mw in ipairs(windows) do
    local win_id = mw:window_id()
    local ok_tabs, tlist = pcall(function()
      return mw:tabs_with_info()
    end)
    if ok_tabs and tlist then
      for _, item in ipairs(tlist) do
        local mux_tab = item.tab
        local tab_id = mux_tab:tab_id()
        local tab_key = tostring(tab_id)
        local tab_num = item.index + 1

        detect_agent_profile_from_mux_tab(mux_tab)
        local ok_panes, panes = pcall(function()
          return mux_tab:panes()
        end)
        local eval = evaluate_tab_agent(tab_id, (ok_panes and panes) or {}, true)

        if eval.is_agent then
          local display_name = get_mux_tab_display_name(mux_tab, eval.name)
          local since = agent_state_since[tab_key] or os.time()
          local entry = {
            window_id = win_id,
            tab_id = tab_id,
            tab_num = tab_num,
            is_active = item.is_active == true,
            state = eval.state,
            name = display_name,
            source = eval.source,
            since = since,
          }
          table.insert(collected, entry)
          table.insert(
            sig_parts,
            string.format(
              '%s:%s:%s:%s:%s:%s:%s:%s',
              tostring(win_id),
              tab_key,
              tostring(tab_num),
              tostring(item.is_active == true),
              tostring(eval.state),
              display_name,
              tostring(eval.source),
              tostring(since)
            )
          )
        end
      end
    end
  end

  local sig = table.concat(sig_parts, ';')
  if sig == last_dashboard_sig then
    return
  end

  local ok_enc, encoded = pcall(wezterm.json_encode, {
    updatedAt = os.time(),
    tabs = collected,
  })
  if not ok_enc or type(encoded) ~= 'string' then
    return
  end

  local f = io.open(DASHBOARD_STATE_FILE, 'w')
  if f then
    f:write(encoded)
    f:close()
    last_dashboard_sig = sig
  end
end

local function refresh_status_and_notifications(window)
  reload_agy_state_file()

  local ok_mux, mux_win = pcall(function()
    return window:mux_window()
  end)
  if not ok_mux or not mux_win then
    return
  end

  local tabs_info = mux_win:tabs_with_info()
  local active_ids = {}
  local run_count = 0
  local done_count = 0
  local wait_tabs = {}
  local total_agent_tabs = 0

  for _, item in ipairs(tabs_info) do
    local mux_tab = item.tab
    local tab_id = mux_tab:tab_id()
    local tab_key = tostring(tab_id)
    local tab_num = item.index + 1
    active_ids[tab_key] = true

    detect_agent_profile_from_mux_tab(mux_tab)

    local ok_panes, panes = pcall(function()
      return mux_tab:panes()
    end)
    local eval = evaluate_tab_agent(tab_id, (ok_panes and panes) or {}, true)

    if eval.is_agent then
      total_agent_tabs = total_agent_tabs + 1
      if eval.state == 'running' then
        run_count = run_count + 1
      elseif eval.state == 'waiting' then
        table.insert(wait_tabs, tostring(tab_num))
      elseif eval.state == 'done' then
        done_count = done_count + 1
      end

      track_state_transition(tab_id, eval.state)
    else
      agent_last_state[tab_key] = nil
      agent_state_since[tab_key] = nil
    end
  end

  -- Dọn dẹp state của các tab đã đóng
  for tid, _ in pairs(agent_tabs) do
    if not active_ids[tid] then
      agent_tabs[tid] = nil
    end
  end
  for tid, _ in pairs(agent_last_state) do
    if not active_ids[tid] then
      agent_last_state[tid] = nil
    end
  end
  for tid, _ in pairs(agent_state_since) do
    if not active_ids[tid] then
      agent_state_since[tid] = nil
    end
  end

  write_dashboard_snapshot(mux_win)

  -- Hiển thị Right Status Bar
  if window:leader_is_active() then
    window:set_right_status(wezterm.format {
      { Background = { Color = '#0f766e' } },
      { Foreground = { Color = '#f0fdfa' } },
      { Attribute = { Intensity = 'Bold' } },
      { Text = ' LEADER ' },
      'ResetAttributes',
      { Background = { Color = '#090d11' } },
      { Foreground = { Color = '#94a3b8' } },
      { Text = ' p:help q:select | v/s:split | hjkl:move | z:zoom | t:tab | d:monitor | e:edit | g:git ' },
    })
    return
  end

  if total_agent_tabs == 0 then
    window:set_right_status(wezterm.format {
      { Background = { Color = '#134e4a' } },
      { Foreground = { Color = '#5eead4' } },
      { Attribute = { Intensity = 'Bold' } },
      { Text = ' AGENTS: 0 ' },
      'ResetAttributes',
      { Background = { Color = '#090d11' } },
      { Foreground = { Color = '#94a3b8' } },
      { Text = ' Ctrl+Shift+D: Monitor | Ctrl+Shift+A: SSH ' },
    })
    return
  end

  local wait_count = #wait_tabs
  local elements = {
    { Background = { Color = '#090d11' } },
    { Foreground = { Color = run_count > 0 and '#14b8a6' or '#64748b' } },
    { Attribute = { Intensity = run_count > 0 and 'Bold' or 'Normal' } },
    { Text = string.format(' RUN: %d ', run_count) },
    { Attribute = { Intensity = 'Normal' } },
    { Foreground = { Color = '#334155' } },
    { Text = '|' },
  }

  if wait_count > 0 then
    local label = wait_count == 1 and 'Tab' or 'Tabs'
    local wait_text = string.format(' WAIT: %d (%s %s) ', wait_count, label, table.concat(wait_tabs, ', '))
    table.insert(elements, { Background = { Color = '#dc2626' } })
    table.insert(elements, { Foreground = { Color = '#ffffff' } })
    table.insert(elements, { Attribute = { Intensity = 'Bold' } })
    table.insert(elements, { Text = wait_text })
    table.insert(elements, 'ResetAttributes')
    table.insert(elements, { Background = { Color = '#090d11' } })
  else
    table.insert(elements, { Foreground = { Color = '#64748b' } })
    table.insert(elements, { Text = ' WAIT: 0 ' })
  end

  table.insert(elements, { Foreground = { Color = '#334155' } })
  table.insert(elements, { Text = '|' })
  table.insert(elements, { Foreground = { Color = done_count > 0 and '#a78bfa' or '#64748b' } })
  table.insert(elements, { Attribute = { Intensity = done_count > 0 and 'Bold' or 'Normal' } })
  table.insert(elements, { Text = string.format(' DONE: %d ', done_count) })

  window:set_right_status(wezterm.format(elements))
end

wezterm.on('update-status', function(window, _pane)
  refresh_status_and_notifications(window)
end)

wezterm.on('user-var-changed', function(window, _pane, name, _value)
  if name == 'AGENT_STATE' or name == 'IS_AGENT' or name == 'AGENT_NAME' then
    refresh_status_and_notifications(window)
  end
end)

-- ============================================================
-- TAB FORMATTING (Tô màu & Prefix tự động cho tab Agent)
-- ============================================================

wezterm.on('format-tab-title', function(tab, _tabs, _panes, _config, hover, max_width)
  -- The event's panes argument belongs to the active tab, not necessarily this tab.
  local pane_list = (tab.panes and #tab.panes > 0) and tab.panes or { tab.active_pane }
  local eval = evaluate_tab_agent(tab.tab_id, pane_list, false)

  local raw_title = ''
  if eval.name and eval.name ~= '' then
    raw_title = eval.name
  elseif tab.tab_title and trim(tab.tab_title) ~= '' then
    raw_title = trim(tab.tab_title)
  elseif tab.active_pane and tab.active_pane.title and trim(tab.active_pane.title) ~= '' then
    raw_title = trim(tab.active_pane.title)
  elseif tab.active_pane and tab.active_pane.foreground_process_name then
    raw_title = basename_path(tab.active_pane.foreground_process_name)
  else
    raw_title = 'shell'
  end

  local index_str = tostring(tab.tab_index + 1)
  local active_marker = tab.is_active and '▸ ' or '  '

  local bg, fg, prefix
  if eval.is_agent then
    if eval.state == 'running' then
      bg = '#0f766e'
      fg = '#f0fdfa'
      prefix = '[▶ RUN] '
    elseif eval.state == 'waiting' then
      bg = '#dc2626'
      fg = '#ffffff'
      prefix = '[! WAIT] '
    elseif eval.state == 'done' then
      bg = '#6d28d9'
      fg = '#f5f3ff'
      prefix = '[✓ DONE] '
    else
      bg = '#1e293b'
      fg = tab.is_active and '#cbd5e1' or '#94a3b8'
      prefix = '[○ IDLE] '
    end
  else
    prefix = ''
    if tab.is_active then
      bg = '#1e293b'
      fg = '#14b8a6'
    elseif hover then
      bg = '#16202a'
      fg = '#e2e8f0'
    else
      bg = '#0f1419'
      fg = '#94a3b8'
    end
  end

  local label = string.format('%s%s:%s%s', active_marker, index_str, prefix, raw_title)
  local available = math.max(8, max_width - 2)
  label = wezterm.truncate_right(label, available)

  return {
    { Background = { Color = bg } },
    { Foreground = { Color = fg } },
    { Attribute = { Intensity = (tab.is_active or (eval.is_agent and eval.state == 'waiting')) and 'Bold' or 'Normal' } },
    { Text = ' ' .. label .. ' ' },
  }
end)

return config
