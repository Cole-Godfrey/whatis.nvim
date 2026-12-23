-- wat --look: shows a screen full of text again, marks the values in it and explains the one you go to
local whatis = require('whatis')

local max, min = math.max, math.min

local function run(command)
  local pipe = assert(io.popen(command))
  local out = pipe:read('*a')
  pipe:close()
  return out
end

-- colors and styles that are on. a new color replaces the one before it
local function change(on, args)
  local codes, i = vim.split(args, ';'), 1
  while i <= #codes do
    local code = codes[i]
    local n = tonumber(code:match('^%d+')) or 0
    if (n == 38 or n == 48 or n == 58) and not code:find(':') then -- 38;5;208 or 38;2;255;135;0
      local last = min(i + (codes[i + 1] == '5' and 2 or 4), #codes)
      code, i = table.concat(codes, ';', i, last), last
    end
    if n == 0 then
      on = {}
    elseif n < 10 then
      on[n] = code
    elseif n == 21 then
      on[4] = code
    elseif n == 22 then
      on[1], on[2] = nil, nil
    elseif n > 22 and n < 30 then
      on[n - 20] = nil
    elseif (n >= 30 and n < 40) or (n >= 90 and n < 98) then
      on[38] = n ~= 39 and code or nil
    elseif (n >= 40 and n < 50) or (n >= 100 and n < 108) then
      on[48] = n ~= 49 and code or nil
    elseif n == 58 or n == 59 then
      on[58] = n == 58 and code or nil
    end
    i = i + 1
  end
  return on
end

---@class whatis.Line
---@field text string without any codes
---@field looks { at: integer, codes: string }[] which colors and styles are on from where, like ;1;31
---@field breaks table<integer, true> where the terminal went on in the next row
---@field row? integer the first one it's in
---@field values? whatis.Value[]

local skipped = { '^\27%[[%d;:<=>?]*[ -/]*[@-~]', '^\27[%]P_^][^\7\27]*[\7\27]\\?', '^\27?.' }

---@return whatis.Line[]
local function parse(text)
  local lines, on = {}, {}
  for raw in (text:gsub('\r?\n$', '') .. '\n'):gmatch('(.-)\r?\n') do
    local out, size, i = {}, 0, 1
    local line = { looks = {}, breaks = {} }
    local function look()
      line.looks[#line.looks + 1] = { at = size + 1, codes = table.concat(vim.tbl_map(function(code)
        return ';' .. code
      end, vim.tbl_values(on))) }
    end
    look()
    while i <= #raw do
      local plain = raw:match('^[^%z\1-\31\127]+', i)
      local args = not plain and raw:match('^\27%[([%d;:]*)m', i)
      if args then
        on = change(on, args)
        look()
        i = i + #args + 3
      elseif plain then
        i = i + #plain
      elseif raw:byte(i) == 9 then
        plain, i = (' '):rep(8 - vim.fn.strdisplaywidth(table.concat(out)) % 8), i + 1
      else
        if raw:byte(i) == 13 then
          line.breaks[size + 1] = true
        end
        for _, pattern in ipairs(skipped) do
          local _, e = raw:find(pattern, i)
          if e then
            i = e + 1
            break
          end
        end
      end
      out[#out + 1] = plain
      size = size + #(plain or '')
    end
    line.text = table.concat(out)
    lines[#lines + 1] = line
  end
  return lines
end

---@class whatis.Row
---@field line whatis.Line
---@field from integer
---@field to integer
---@field indent integer

-- splits a line into the rows it needs
---@param line whatis.Line
---@param rows whatis.Row[] gets the new ones at the end
---@param indent? integer how far the rows after the first one go in
local function wrap(line, width, rows, indent)
  if not indent and next(line.breaks) == nil and not line.text:find('[\128-\255]') then
    for from = 1, max(#line.text, 1), width do
      rows[#rows + 1] = { line = line, from = from, to = min(from + width - 1, #line.text), indent = 0 }
    end
    return
  end
  local row = { line = line, from = 1, to = 0, indent = 0 }
  rows[#rows + 1] = row
  local cells = 0
  for _, char in ipairs(vim.fn.split(line.text, '\\zs')) do
    local size = #char == 1 and 1 or vim.fn.strdisplaywidth(char)
    if row.to >= row.from and (cells + size > width - row.indent or line.breaks[row.to + 1]) then
      row = { line = line, from = row.to + 1, to = row.to, indent = indent or 0 }
      rows[#rows + 1] = row
      cells = 0
    end
    cells = cells + size
    row.to = row.to + #char
  end
end

-- a part of a line in its own colors, with something added to them
---@param line whatis.Line
local function paint(line, from, to, extra)
  local out = {}
  for i, look in ipairs(line.looks) do
    local s = max(look.at, from)
    local e = min(line.looks[i + 1] and line.looks[i + 1].at - 1 or #line.text, to)
    if s <= e then
      out[#out + 1] = ('\27[0%s%sm%s'):format(look.codes, extra, line.text:sub(s, e))
    end
  end
  return table.concat(out) .. '\27[0m'
end

local function cells(line, from, to)
  return vim.fn.strdisplaywidth(line.text:sub(from, to))
end

-- the values of a line. looking for them takes a while, so that only happens once somebody gets there
local function values(line)
  if not line.values then
    line.values = whatis.values(line.text)
  end
  return line.values
end

---@class whatis.Value
---@field from integer
---@field to integer

---@class whatis.View
---@field lines whatis.Line[]
---@field height integer
---@field width integer
---@field top integer which row is the first one on the screen
---@field rows whatis.Row[]
---@field line? integer where the current value is
---@field value? whatis.Value
---@field note? { row: integer, column: integer } where nothing was found
local View = {}
View.__index = View

function View:fit(height, width)
  if height == self.height and width == self.width then
    return
  end
  self.height, self.width, self.rows, self.top = height, width, {}, 1
  for _, line in ipairs(self.lines) do
    line.row = #self.rows + 1
    wrap(line, width, self.rows)
  end
  self:go(self.line, self.value)
end

function View:scroll(top)
  self.top = max(min(top, #self.rows - self.height + 1), 1)
end

---@param value whatis.Value
---@return integer row
---@return integer column
function View:place(n, value)
  local row = self.lines[n].row or 1
  while value.from > self.rows[row].to do
    row = row + 1
  end
  return row, cells(self.lines[n], self.rows[row].from, value.from - 1)
end

---@param n? integer
---@param value? whatis.Value
function View:go(n, value)
  self.line, self.value = n, value
  if n and value then
    self.note = nil
    local row = self:place(n, value)
    if row < self.top or row >= self.top + self.height then
      self:scroll(row - math.floor(self.height / 2))
    end
  end
end

-- the value after another one, or before it with -1. after the last one comes the first one
---@return integer? n
---@return whatis.Value?
function View:after(n, value, step)
  local i
  for at, other in ipairs(value and values(self.lines[n]) or {}) do
    i = other == value and at + step or i
  end
  n = n or (step == 1 and 1 or #self.lines)
  for _ = 0, #self.lines do
    local list = values(self.lines[n])
    local found = list[i or (step == 1 and 1 or #list)]
    if found then
      return n, found
    end
    n, i = (n - 1 + step) % #self.lines + 1, nil
  end
end

-- goes to the closest value in the rows below, or above with -1
function View:move(step)
  if not self.value then
    return self:go(self:after(nil, nil, step))
  end
  local row, column = self:place(self.line, self.value)
  local n, value = self.line, self.value
  local best
  while true do
    n, value = self:after(n, value, step)
    if not value or value == self.value then
      break
    end
    local r, c = self:place(n, value)
    if (r - row) * step < 0 or (best and best.row ~= r) then
      break
    elseif r ~= row and (not best or math.abs(c - column) < best.off) then
      best = { n = n, value = value, row = r, off = math.abs(c - column) }
    end
  end
  if best then
    self:go(best.n, best.value)
  end
end

-- goes to what's at a place on the screen, both starting at 0
---@return boolean found
function View:pick(column, y)
  local row = self.rows[self.top + y]
  self.value, self.note = nil, { row = self.top + y, column = column }
  local byte, at = row and row.from or 1, 0
  while row and byte <= row.to do
    local char = vim.fn.split(row.line.text:sub(byte, byte + 40), '\\zs')[1]
    at = at + vim.fn.strdisplaywidth(char)
    if at > column then
      break
    end
    byte = byte + #char
  end
  if not row or byte > row.to then
    return false
  end
  local list = values(row.line)
  for i, value in ipairs(vim.list_extend(vim.list_extend({}, list), whatis.values(row.line.text, byte - 1))) do
    if value.from <= byte and value.to >= byte then
      if i > #list then -- a plain number, those only get explained after a click
        list[#list + 1] = value
        table.sort(list, function(a, b)
          return a.from < b.from
        end)
      end
      for n, line in ipairs(self.lines) do
        if line == row.line then
          self:go(n, value)
        end
      end
      return true
    end
  end
  return false
end

-- like 3 of 8. only when everything is on the screen, or else it would have to look for all of them
function View:count()
  local index, count = 0, 0
  for n, line in ipairs(#self.rows <= self.height and self.lines or {}) do
    for i, value in ipairs(values(line)) do
      index = n == self.line and value == self.value and count + i or index
    end
    count = count + #values(line)
  end
  return index > 0 and ('%d of %d, '):format(index, count) or '', count
end

-- draws a box with some lines next to a place on the screen
function View:box(content, first, last, column, footer)
  local rows, width = {}, vim.fn.strdisplaywidth(footer) + 2
  for _, line in ipairs(content) do
    width = max(width, cells(line, 1, #line.text))
  end
  width = max(min(width, self.width - 4, 100), 1)
  for _, line in ipairs(content) do
    local label = line.text:match('^  .-%s%s+') or ''
    wrap(line, width, rows, #label < width / 2 and #label or 2)
  end
  local below = self.height - last
  local height = min(#rows, max(below, first - 1, 3) - 2)
  local y = below >= height + 2 and last + 1 or max(first - height - 2, 1)
  local x = max(min(column + 1, self.width - width - 3), 1)
  local out = { ('\27[%d;%dH╭%s╮'):format(y, x, ('─'):rep(width + 2)) }
  for i = 1, height do
    local row = rows[i]
    local line, used = row.line, row.indent + cells(row.line, row.from, row.to)
    out[#out + 1] = ('\27[%d;%dH│ %s%s%s │'):format(
      y + i, x, (' '):rep(row.indent), paint(line, row.from, row.to, ''), (' '):rep(width - used)
    )
  end
  local rest = width + 2 - vim.fn.strdisplaywidth(footer)
  out[#out + 1] = ('\27[%d;%dH╰%s\27[2m%s\27[0m%s╯'):format(y + height + 1, x, ('─'):rep(rest - 1), footer, '─')
  return table.concat(out)
end

---@param explained fun(list: whatis.Answer[]): string[]
function View:draw(explained)
  local out = { '\27[?2026h' }
  local first, last
  for y = 1, self.height do
    local row = self.rows[self.top + y - 1]
    out[#out + 1] = ('\27[%d;1H\27[0m\27[K'):format(y)
    if row then
      out[#out + 1] = paint(row.line, row.from, row.to, ';2')
      for _, value in ipairs(values(row.line)) do
        local from, to = max(value.from, row.from), min(value.to, row.to)
        if from <= to then
          out[#out + 1] = ('\27[%d;%dH'):format(y, cells(row.line, row.from, from - 1) + 1)
          out[#out + 1] = paint(row.line, from, to, value == self.value and ';7' or ';4')
          if value == self.value then
            first, last = first or y, y
          end
        end
      end
    end
  end
  if self.value and first then
    local list = whatis.explain(self.lines[self.line].text, self.value.from - 1)
    local index, count = self:count()
    local _, column = self:place(self.line, self.value)
    local footer = count ~= 1 and ' ' .. index .. 'tab for the next ' or ''
    out[#out + 1] = self:box(parse(table.concat(explained(list), '\n')), first, last, column, footer)
  elseif not self.value then
    local at = self.note or { row = self.top + min(#self.rows, self.height) - 1, column = 0 }
    out[#out + 1] = self:box(parse('nothing i know here'), at.row - self.top + 1, at.row - self.top + 1, at.column, '')
  end
  out[#out + 1] = '\27[?2026l'
  io.stdout:write(table.concat(out))
  io.stdout:flush()
end

local next_keys = { ['\t'] = 1, l = 1, n = 1, C = 1, h = -1, p = -1, N = -1, D = -1, Z = -1 }
local row_keys = { j = 1, B = 1, k = -1, A = -1 }

-- does what the keys and clicks say
---@return boolean? done
function View:press(typed)
  while typed ~= '' do
    local button, column, row, pressed = typed:match('^\27%[<(%d+);(%d+);(%d+)([Mm])')
    local sequence = typed:match('^\27%[[%d;<]*[%a~]') or typed:match('^\27O%a') or typed:sub(1, 1)
    typed = typed:sub(#sequence + 1)
    local key = #sequence > 1 and sequence:match('[56]?.$') or sequence
    if button == '64' or key == '5~' then
      self:scroll(self.top - (button and 3 or self.height - 1))
    elseif button == '65' or key == '6~' or key == ' ' then
      self:scroll(self.top + (button and 3 or self.height - 1))
    elseif button == '0' and pressed == 'M' then
      if not self:pick(column - 1, row - 1) then
        return true
      end
    elseif not button and next_keys[key] then
      self:go(self:after(self.value and self.line, self.value, next_keys[key]))
    elseif not button and row_keys[key] then
      self:move(row_keys[key])
    elseif #sequence == 1 and key:find('[q\27\3\4\r]') then
      return true
    end
  end
end

---@param text string
---@param at? string where someone clicked, like 12,5
---@param explained fun(list: whatis.Answer[]): string[]
return function(text, at, explained)
  local before = run('stty -g </dev/tty 2>/dev/null'):match('%S+')
  if not before then
    io.stderr:write('wat --look needs a terminal\n')
    os.exit(1)
  end
  local view = setmetatable({ lines = parse(text) }, View)
  local function fit(size)
    local height, width = size:match('(%d+) (%d+)\n$')
    view:fit(tonumber(height) or 24, tonumber(width) or 80)
  end
  fit(run('stty size </dev/tty'))
  local column, y = (at or ''):match('^(%d+),(%d+)$')
  if column then
    view:pick(tonumber(column), tonumber(y))
  else -- the newest things on a screen are at the bottom, but a file starts at the top
    view:go(view:after(nil, nil, #view.rows > view.height and 1 or -1))
  end

  -- another screen without a cursor or wrapping, and with clicks
  run('stty raw -echo </dev/tty')
  io.stdout:write('\27[?1049h\27[?25l\27[?7l\27[?1000h\27[?1006h')
  local ok, err = pcall(function()
    repeat
      view:draw(explained)
      local typed, size = run('dd bs=99 count=1 2>/dev/null </dev/tty; echo; stty size </dev/tty 2>/dev/null'):match('^(.*)\n(.-\n)$')
      if not typed or typed == '' then
        return -- the terminal is gone
      end
      fit(size)
    until view:press(typed)
  end)
  io.stdout:write('\27[?1006l\27[?1000l\27[?7h\27[?25h\27[?1049l')
  io.stdout:flush()
  run('stty ' .. before .. ' </dev/tty')
  if not ok then
    error(err, 0)
  end
end
