-- tries plugin/init.lua without wezterm. run with: lua5.4 tests/wezterm.lua
-- with a file it prints the list for that text instead, and with - it adds notes to lines like wat does
local shown, selection, screen, mouse, copied = {}, '', '', nil, nil

local wezterm = {
  action = setmetatable({}, {
    __index = function(_, name)
      return function(args)
        return { name = name, args = args }
      end
    end,
  }),
  action_callback = function(run)
    return run
  end,
  column_width = function(text)
    return utf8.len(text) or #text
  end,
  format = function(items)
    local out = {}
    for _, item in ipairs(items) do
      out[#out + 1] = item.Text
    end
    return table.concat(out)
  end,
}
function wezterm.pad_right(text, width)
  return text .. (' '):rep(width - wezterm.column_width(text))
end
function wezterm.truncate_right(text, width)
  return wezterm.column_width(text) <= width and text or text:sub(1, utf8.offset(text, width + 1) - 1)
end
wezterm.action.ClearSelection = { name = 'ClearSelection' }
package.loaded.wezterm = wezterm

local pane = {
  get_dimensions = function()
    return { cols = 100 }
  end,
  get_logical_lines_as_text = function()
    return screen
  end,
}
local window = {
  get_selection_text_for_pane = function()
    return selection
  end,
  copy_to_clipboard = function(_, text)
    copied = text
  end,
}
function window.perform_action(_, action)
  if action.name == 'InputSelector' then
    shown = action.args
  elseif action.name == 'SelectTextAtMouseCursor' then
    selection = mouse[action.args]
  elseif action.name == 'ClearSelection' then
    selection = ''
  end
end

local function lines()
  local out = { shown.description }
  for _, choice in ipairs(shown.choices or {}) do
    out[#out + 1] = choice.label
  end
  return table.concat(out, '\n')
end

local plugin = assert(loadfile('plugin/init.lua'))('whatis', package.config:sub(1, 1) == '\\' and '.\\plugin\\init.lua' or './plugin/init.lua')
local config = {}
plugin.apply_to_config(config)
local look, click = config.keys[1].action, config.mouse_bindings[1].action

if arg and arg[1] == '-' then
  for line in io.lines() do
    local note = plugin.engine().notes(line)
    print(line .. (note and '  ' .. note or ''))
  end
  return
elseif arg and arg[1] then
  screen = assert(io.open(arg[1])):read('a')
  local before = os.clock()
  look(window, pane)
  print(lines())
  return print(('%.0f ms'):format((os.clock() - before) * 1000))
end

local passed, failed = 0, 0
local function check(name, got, want)
  if got == want then
    passed = passed + 1
  else
    failed = failed + 1
    print(('FAIL %s\n  got  %s\n  want %s'):format(name, got, want))
  end
end

check('the key', config.keys[1].mods .. ' ' .. config.keys[1].key, 'CTRL|SHIFT E')
local other = { keys = { 'mine' } }
plugin.apply_to_config(other, { key = 'F1', mods = 'NONE', click = false })
check('another key', other.keys[1] .. ', ' .. other.keys[2].key .. ', ' .. tostring(other.mouse_bindings), 'mine, F1, nil')

screen = [[
$ docker ps -a | tail -1; ls -la
9a7d1c2b3e4f   myapp/api:1.4.2   Exited (137) 2 minutes ago
$ docker logs 9a7d1c2b3e4f
{"level":"error","sqlstate":"40P01","mem_limit":536870912}
{"level":"error","sqlstate":"40P01","mem_limit":536870912}
2026-12-25 04:30:00 nothing to see here, 3 of 4 done]]
look(window, pane)
check('the screen', lines(), [[
enter says more, / searches, esc closes
536870912  512 MiB
40P01      two transactions waited for each other, so one got canceled. run it again
137        stopped by signal 9: sigkill, often because memory ran out
ls -la     lists files]])

shown.action(window, pane, '3')
check('more about one of them', lines(), [[
137, exit code.  enter copies a line, esc closes
means  stopped by signal 9: sigkill, often because memory ran out]])
shown.action(window, pane, shown.choices[1].id)
check('enter copies', copied, 'stopped by signal 9: sigkill, often because memory ran out')
shown.action(window, pane) -- esc
check('and esc does not', copied, 'stopped by signal 9: sigkill, often because memory ran out')

screen = 'nothing in here'
look(window, pane)
check('an empty screen', lines(), 'esc closes\nnothing i know')

selection = '  0x5f3759df\n'
look(window, pane)
check('what is selected', shown.choices[1].label, 'means    the fast inverse square root from quake iii')
check('only once', selection, '')

local function click_on(line, word)
  shown, mouse = {}, { Line = line, Word = word }
  click(window, pane)
  check('nothing stays selected', selection, '')
  return lines()
end
check('a click', click_on('ts=1767225600, code=3', 'ts=1767225600,'):match('^[^\n]*'), '1767225600, unix time in seconds.  enter copies a line, esc closes')
check('a click on a flag', click_on('$ tar -xzf a.tgz', '-xzf'):match('\n(.*)'), '-x        takes the files out\n-z        packed with gzip (.tar.gz, .tgz)\n-f a.tgz  which archive. - is what comes in or goes out')
check('a click on a plain number', click_on('4711 rows', '4711'):match('\nhex +([^\n]*)'), '0x1267')
check('a click on several values', click_on('from 1767225600/1767312000', '1767225600/1767312000'):gsub('  .*', ''), 'enter copies a line, esc closes\n1767225600, unix time in seconds\nutc')
check('a click on a word', click_on('hello world', 'hello'), '')
check('a click on nothing', click_on('hello  ', '  '), '')
check('a long text', #click_on('git commit --amend --no-edit', '--amend') < 2000, true)

print(('%d passed, %d failed'):format(passed, failed))
os.exit(failed == 0)
