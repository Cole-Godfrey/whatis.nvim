-- for wezterm. neovim loads this too, so all of it has to be fine for its lua, but the part for neovim is whatis.lua
if vim then
  return
end

local wezterm = require('wezterm')
local act = wezterm.action

-- lua says which file this is
local root = select(2, ...):gsub('[/\\]plugin[/\\]init%.lua$', '')

-- the rest gets loaded once it's needed. it wants a global `vim`, but only for itself, because plugins that are
-- also for neovim look for that
local whatis
local function engine()
  if whatis then
    return whatis
  end
  local env, loaded = { unpack = table.unpack }, {}
  setmetatable(env, { __index = _G })
  function env.require(name)
    if not loaded[name] then
      local path = assert(package.searchpath(name, root .. '/lua/?.lua;' .. root .. '/lua/?/init.lua'))
      loaded[name] = assert(loadfile(path, 't', env))(name)
    end
    return loaded[name]
  end
  assert(loadfile(root .. '/cli/vim.lua', 't', env))()
  whatis = env.require('whatis')
  return whatis
end

-- every value in a line, or only the ones between two columns, with the text it's about
local function values(line, from, to)
  local found = {}
  for _, value in ipairs(engine().values(line)) do
    local s, e = math.max(value.from, from or 1), math.min(value.to, to or #line)
    if s <= e then
      found[#found + 1] = {
        text = line:sub(value.from, value.to), rest = line:sub(value.to + 1), rank = value.rank, answers = engine().explain(line, s - 1),
      }
    end
  end
  return found
end

local function styled(...)
  local items = {}
  for _, part in ipairs({ ... }) do
    items[#items + 1] = part[2] and { Foreground = part[2]:find('^#') and { Color = part[2] } or { AnsiColor = part[2] } } or 'ResetAttributes'
    items[#items + 1] = { Text = part[1] }
  end
  return wezterm.format(items)
end

local function one_line(text)
  return (text:gsub('%s+', ' '))
end

local function cut(text, width)
  return wezterm.column_width(text) > width and wezterm.truncate_right(text, width - 1) .. '…' or text
end

-- splits a text into lines that fit, between words if it can
local function wrap(text, width)
  local lines = {}
  for part in (text .. '\n'):gmatch('([^\n]*)\n') do
    local line = ''
    for space, word in part:gmatch('(%s*)(%S+)') do
      if line ~= '' and wezterm.column_width(line .. space .. word) > width then
        lines[#lines + 1], line = line, word
      else
        line = line .. space .. word
      end
    end
    lines[#lines + 1] = line
  end
  return lines
end

local function select_from(window, pane, description, choices, action)
  window:perform_action(act.InputSelector({
    title = 'whatis',
    description = description,
    choices = choices,
    action = wezterm.action_callback(function(w, p, id)
      if id then
        action(w, p, id)
      end
    end),
  }), pane)
end

-- everything about one or more values. enter copies the line it's on
local function show(window, pane, found)
  local count, labels = 0, 0
  for _, value in ipairs(found) do
    for _, answer in ipairs(value.answers) do
      count = count + 1
      for _, row in ipairs(answer.rows) do
        labels = math.max(labels, wezterm.column_width(row[1]))
      end
    end
  end
  local width = pane:get_dimensions().cols - labels - 12
  local choices, title = {}, ''
  for _, value in ipairs(found) do
    for _, answer in ipairs(value.answers) do
      title = cut(one_line(value.text), 40) .. ', ' .. answer.title
      if count > 1 then
        choices[#choices + 1] = { id = value.text, label = styled({ title, 'Green' }) }
      end
      for _, row in ipairs(answer.rows) do
        for i, line in ipairs(wrap(row[2], width)) do
          local label = wezterm.pad_right(i == 1 and row[1] or '', labels)
          choices[#choices + 1] = { id = row[2], label = styled({ label .. '  ', 'Yellow' }, { line, row[3] and row[3].fg }) }
        end
      end
    end
  end
  local about = count > 1 and '' or title .. '.  '
  select_from(window, pane, about .. 'enter copies a line, esc closes', choices, function(w, _, id)
    w:copy_to_clipboard(id)
  end)
end

local function nothing(window, pane)
  select_from(window, pane, 'esc closes', { { label = 'nothing i know' } }, function() end)
end

-- what the list says about a value, or nil if it would only make the list longer
local function worth_it(value, before)
  local answer = value.answers[1]
  if answer and answer.title == 'command' then
    local name, about = answer.rows[1][1], answer.rows[1][2]
    if #answer.rows > 2 and not (before and before.name == name) then -- has some flags, and isn't the log of git log
      value.name = name
      value.text = value.text .. value.rest:match('^[^|;&]*'):gsub('%s+$', '')
      return about
    end
  elseif answer and answer.short and value.rank < 2 and not (answer.title:find('^date') or answer.title == 'hash') then
    return one_line(answer.short)
  end
end

local M = { engine = engine }

-- lists what the values on the screen mean, the newest first. or explains what's selected
M.look = wezterm.action_callback(function(window, pane)
  local selected = window:get_selection_text_for_pane(pane)
  if selected:find('%S') then
    window:perform_action(act.ClearSelection, pane)
    local answers = engine().explain(selected)
    return (answers[1] and show or nothing)(window, pane, { { text = selected, answers = answers } })
  end
  local list, known, longest, longest_short = {}, {}, 0, 0
  for line in (pane:get_logical_lines_as_text() .. '\n'):gmatch('([^\n]*)\n') do
    local before
    for _, value in ipairs(values(line)) do
      local short = worth_it(value, before)
      before = value
      if short and not known[value.text .. '\n' .. short] then
        known[value.text .. '\n' .. short] = true
        value.short = short
        table.insert(list, 1, value)
        longest = math.max(longest, wezterm.column_width(value.text))
        longest_short = math.max(longest_short, wezterm.column_width(short))
      end
    end
  end
  if #list == 0 then
    return nothing(window, pane)
  end
  local cols = pane:get_dimensions().cols - 8 -- wezterm writes a number in front, and there's a gap in the middle
  local width = math.min(longest, math.max(20, math.min(cols - longest_short, math.floor(cols / 3))))
  local choices = {}
  for i, value in ipairs(list) do
    local text = wezterm.pad_right(cut(value.text, width), width)
    choices[i] = { id = tostring(i), label = styled({ text .. '  ', 'Green' }, { cut(value.short, cols - width) }) }
  end
  select_from(window, pane, 'enter says more, / searches, esc closes', choices, function(w, p, id)
    show(w, p, { list[tonumber(id)] })
  end)
end)

-- explains what's under the mouse
M.click = wezterm.action_callback(function(window, pane)
  if #window:get_selection_text_for_pane(pane) > 1 then -- the mouse was dragged, which selects a block
    return window:perform_action(act.CompleteSelection('ClipboardAndPrimarySelection'), pane)
  end
  local function under_mouse(what)
    window:perform_action(act.SelectTextAtMouseCursor(what), pane)
    return window:get_selection_text_for_pane(pane)
  end
  local word, line = under_mouse('Word'), under_mouse('Line')
  window:perform_action(act.ClearSelection, pane)
  local from, to = line:find(word, 1, true)
  if not from or not word:find('%S') then
    return
  end
  local found = values(line, from, to)
  while #found == 0 and from <= to do -- a flag or a plain number
    local answers = engine().explain(line, from - 1)
    found[1] = answers[1] and { text = word, answers = answers }
    from = from + 1
  end
  if #found > 0 then
    show(window, pane, found)
  end
end)

---@param config table
---@param options? { key?: string|false, mods?: string, click?: string|false } click has the keys to hold while you click
function M.apply_to_config(config, options)
  options = options or {}
  if options.key ~= false then
    local keys = config.keys or {}
    keys[#keys + 1] = { key = options.key or 'E', mods = options.mods or 'CTRL|SHIFT', action = M.look }
    config.keys = keys
  end
  if options.click ~= false then
    local bindings = config.mouse_bindings or {}
    bindings[#bindings + 1] = { event = { Up = { streak = 1, button = 'Left' } }, mods = options.click or 'ALT', action = M.click }
    config.mouse_bindings = bindings
  end
end

return M
