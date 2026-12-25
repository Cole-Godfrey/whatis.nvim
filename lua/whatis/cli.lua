-- what bin/wat does
local whatis = require('whatis')

local version = '0.22.0' -- the same as in cli/Cargo.toml

local terminal = vim.uv.guess_handle(1) == 'tty' or (vim.env.CLICOLOR_FORCE or '0') ~= '0' -- the second is for less -R
local colorful = terminal and (vim.env.NO_COLOR or '') == ''
local codes = { bold = 1, italic = 3, underline = 4, reverse = 7, strikethrough = 9 }

local function paint(text, look)
  local out = {}
  for name, code in pairs(codes) do
    out[#out + 1] = look[name] and code or nil
  end
  for name, code in pairs({ fg = 38, bg = 48 }) do
    local r, g, b = (look[name] or ''):match('^#(%x%x)(%x%x)(%x%x)$')
    if r then
      out[#out + 1] = ('%d;2;%d;%d;%d'):format(code, tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
    end
  end
  return colorful and #out > 0 and ('\27[%sm%s\27[0m'):format(table.concat(out, ';'), text) or text
end

local function dim(text)
  return colorful and '\27[2m' .. text .. '\27[0m' or text
end

local function explained(list)
  local lines, colors = whatis.render(list)
  for i = #colors, 1, -1 do -- from the back, so the columns in front stay right
    local c = colors[i]
    local line = lines[c.row + 1]
    local part = line:sub(c.from + 1, c.to)
    part = c.look and paint(part, c.look) or c.group == 'WhatisTitle' and paint(part, { bold = true }) or dim(part)
    lines[c.row + 1] = line:sub(1, c.from) .. part .. line:sub(c.to + 1)
  end
  return lines
end

---@param file? { path: string, ft: string }
local function explain(text, file)
  local list = whatis.explain(text, nil, file)
  if #list == 0 then
    io.stderr:write('nothing i know: ', text, '\n')
    os.exit(1)
  end
  io.stdout:write(table.concat(explained(list), '\n'), '\n')
end

-- the same for other programs. rows are pairs of a label and a value, and a row without a label goes on with the one before
local function json(text)
  local list = {}
  for i, answer in ipairs(whatis.explain(text)) do
    local rows = {}
    for j, row in ipairs(answer.rows or {}) do
      rows[j] = { row[1], row[2] }
    end
    list[i] = { title = answer.title, text = answer.text, rows = rows[1] and rows or nil }
  end
  io.stdout:write(list[1] and vim.json.encode(list) or '[]', '\n')
  os.exit(list[1] and 0 or 1)
end

local function annotate()
  io.stdout:setvbuf('line')
  for line in io.lines() do
    local text, ending = line:match('^(.-)(\r?)$')
    local notes = whatis.notes((text:gsub('\27%[[%d;:]*m', ' ')))
    if not io.stdout:write(text, notes and dim('  ' .. notes) or '', ending, '\n') then
      return -- nobody reads it anymore, like after head
    end
  end
end

local function tmux(...)
  return vim.system({ 'tmux', ... }, { text = true }):wait().stdout
end

-- which byte of a line is at a column of the screen. some letters are two columns wide
local function byte_at(line, x)
  local byte, cells = 0, 0
  for _, char in ipairs(vim.fn.split(line, '\\zs')) do
    cells = cells + vim.fn.strdisplaywidth(char, cells)
    if cells > x then
      return byte
    end
    byte = byte + #char
  end
end

-- how many lines the status line takes up at the top. popups count from there, and panes don't
local function status_above(position, status)
  return position == 'top' and (tonumber(status) or status == 'on' and 1) or 0
end

-- covers a pane with wat --look. the command for that comes from whatis.tmux
local function look(wat, client, pane, left, top, width, height, position, status, scrolled)
  local from = -(tonumber(scrolled) or 0)
  tmux(
    'display-popup', '-c', client, '-E', '-B', '-s', 'fg=terminal,bg=terminal',
    '-x', left, '-y', tostring(top + height + status_above(position, status)), '-w', width, '-h', height,
    'sh', '-c', 'tmux capture-pane -peJ -t "$1" -S "$2" -E "$3" | "$0" --look', wat, pane, tostring(from), tostring(from + height - 1)
  )
end

-- whatis.tmux puts everything about a click into an option before it runs this
local function popup()
  local client, width, height, position, status, pane, left, top, scrolled, x, y, line =
    tmux('show-option', '-gv', '@whatis-at'):match('^(%S+) (%d+) (%d+) (%S+) (%S+) (%S+) (%d+) (%d+) (%d*) (%d+) (%d+) (.-)\n?$')
  if not client then
    return
  end
  local byte = byte_at(line, tonumber(x))
  -- long values go on in the next row, so this puts the rows of a wrapped line back together
  local n = y - (tonumber(scrolled) or 0)
  local function rows(from, to)
    return (tmux('capture-pane', '-p', '-J', '-t', pane, '-S', tostring(from), '-E', tostring(to)):gsub('\n$', ''))
  end
  local row = rows(n, n)
  if vim.startswith(row, line) then -- or else it has scrolled on since the click
    local before = rows(n - 50, n):match('[^\n]*$')
    line = before .. rows(n, n + 50):match('^[^\n]*'):sub(#row + 1)
    byte = byte_at(row, tonumber(x))
    byte = byte and byte + #before - #row
  end
  local list = byte and whatis.explain(line, byte) or {}
  if #list == 0 then
    tmux('display-message', '-c', client, 'nothing i know there')
    return
  end

  colorful = true
  local lines, widths = explained(list), {}
  for i, l in ipairs(lines) do
    lines[i] = ' ' .. l
    widths[i] = vim.fn.strdisplaywidth((l:gsub('\27%[[%d;]*m', ''))) + 2
  end
  local w, h = math.min(math.max(unpack(widths)), width - 2), 0
  for _, n in ipairs(widths) do
    h = h + math.ceil(n / w) -- long lines wrap
  end
  w, h = w + 2, h + 2 -- the border
  local at = top + y + status_above(position, status)
  local bottom = at + 1 + h <= tonumber(height) and at + 1 + h or math.max(at, h)
  -- hides the cursor, and closes on any key or click
  local show = "stty -echo -icanon; printf '\\033[?25l\\033[?1000h%s' \"$1\"; dd bs=1 count=1 >/dev/null 2>&1"
  tmux(
    'display-popup', '-c', client, '-E', '-x', tostring(left + x), '-y', tostring(bottom), '-w', tostring(w), '-h', tostring(h),
    'sh', '-c', show, 'sh', table.concat(lines, '\n')
  )
end

-- compares the comments in files with the values in front of them, and looks for wrong date formats
local function check(paths)
  local checker = require('whatis.check')
  local right, wrong = checker.files(#paths > 0 and paths or { '.' }, function(path, find)
    local place = ('%s:%d:%d:'):format(path, find.row, find.lie.s)
    io.stdout:write(paint(place, { bold = true }), ' ', checker.message(find.lie), '\n')
  end)
  if not right then
    io.stderr:write('wat: there is no ', wrong, '\n')
    os.exit(2)
  end
  if colorful then
    io.stderr:write(dim(('%d comments, date formats and schedules checked, %d wrong'):format(right + wrong, wrong)), '\n')
  end
  os.exit(wrong > 0 and 1 or 0)
end

-- where neovim looks for its config
local function config_folder()
  if vim.fn.stdpath then
    return vim.fn.stdpath('config')
  end
  local base = vim.env.XDG_CONFIG_HOME or vim.env.LOCALAPPDATA or (vim.env.HOME or '~') .. '/.config'
  return base .. '/' .. (vim.env.NVIM_APPNAME or 'nvim')
end

-- lists the lines of a neovim config that do nothing
local function idle(folder)
  folder = (folder or config_folder()):gsub('([^/\\])[/\\]+$', '%1')
  local config = require('whatis.config')
  local stat = vim.uv.fs_stat(folder)
  if not stat then
    io.stderr:write('wat: there is no ', folder, '\n')
    os.exit(2)
  end
  local files = stat.type == 'directory' and config.files(folder) or { { path = folder, lines = config.lines(folder) or {} } }
  local found, count = config.check(files), 0
  for _, file in ipairs(files) do
    for _, find in ipairs(found[file.path]) do
      count = count + 1
      local place = ('%s:%d:%d:'):format(file.path, find.row, find.s)
      io.stdout:write(paint(place, { bold = true }), ' ', vim.trim(file.lines[find.row]:sub(find.s, find.e)), '  ', dim(find.text), '\n')
    end
  end
  if colorful then
    io.stderr:write(dim(('%d files, %d lines do nothing'):format(#files, count)), '\n')
  end
  os.exit(count > 0 and 1 or 0)
end

-- one line about the exit code of a command, or nothing. whatis.plugin.zsh and whatis.nu show it
local function ended(code, line)
  local n = tonumber(code) or 0
  local words, name = require('whatis.ended').explain(line or '', n)
  if not words and (n > 255 or n < -255) then -- only windows has these
    local answer = whatis.explain('exited with code ' .. code)[1]
    words = answer and answer.title ~= 'number' and answer.short or nil
  end
  if not words then
    os.exit(1)
  end
  io.stdout:write(name and name .. ' ' or '', code, ': ', words, '\n')
end

return function(args, name)
  local plugin = (name or ''):match('^.-(kubectl[^/\\]*)$') or args[1] == '--kubectl' and table.remove(args, 1)
  if plugin and args[1] == '--version' then
    io.stdout:write('kubectl whatis ', version, '\n')
  elseif plugin and plugin:find('^kubectl_complete') then
    os.exit(require('whatis.kubectl').complete(args))
  elseif plugin then
    require('whatis.kubectl').main(args, explain, {
      dim = dim,
      bold = function(text)
        return paint(text, { bold = true })
      end,
      bad = function(text)
        return colorful and '\27[31m' .. text .. '\27[0m' or text
      end,
      terminal = terminal,
    })
  elseif args[1] == '--' then -- wat -- -1640531527
    explain(table.concat(args, ' ', 2))
  elseif args[1] == '--tmux' then
    popup()
  elseif args[1] == '--tmux-look' then
    look(unpack(args, 2))
  elseif args[1] == '--look' then
    colorful = true
    require('whatis.look')(io.read('*a'), args[2], explained)
  elseif args[1] == '--exit' then
    ended(args[2], args[3])
  elseif args[1] == '--json' then
    json(table.concat(args, ' ', args[2] == '--' and 3 or 2))
  elseif args[1] == '--check' then
    check({ unpack(args, 2) })
  elseif args[1] == '--config' then
    idle(args[2])
  elseif args[1] == '--lsp' then
    require('whatis.stdio').run()
  elseif args[1] == '--version' or args[1] == '-V' then
    io.stdout:write('wat ', version, '\n')
  elseif args[1] and not args[1]:find('^%-%-?h') then
    explain(table.concat(args, ' '))
  elseif args[1] or vim.uv.guess_handle(0) == 'tty' then
    io.stdout:write([[
wat 0x5f3759df      explains a value
crontab -l | wat    writes a note after every line that has something to explain
dmesg | wat --look  shows the text and lets you go from value to value
wat --exit 23 'rsync -a a b'
                    says what rsync means with the exit code 23
wat --json 137      explains a value for other programs
wat --check src     finds comments that say something else than the value in front of them,
                    and date formats with a wrong letter, like YYYY-MM-dd in java
wat --config        finds lines in your neovim config that do nothing
wat --lsp           is a language server for editors
wat --kubectl wrong says what's wrong in a kubernetes cluster
]])
  else
    annotate()
  end
end
