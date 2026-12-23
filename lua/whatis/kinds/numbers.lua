local characters = require('whatis.characters')
local time = require('whatis.time')
local util = require('whatis.util')

local floor = math.floor

local shapes = {
  { 16, "^0[xX](%x[%x_']*)(.*)$" },
  { 2, "^0[bB]([01][01_']*)(.*)$" },
  { 8, '^0[oO]([0-7][0-7_]*)(.*)$' },
  { 10, "^(%d[%d_']*)(.*)$" },
}
local endings = { '^$', '^[uUlLnNzZ]+$', '^[iuf]%d+$', '^[iu]size$' }

-- splits 0x9e3779b9u into its base and digits. the digits can be grouped with _ or '
-- and the end can say what type it is
---@return integer? base
---@return string? digits
local function parse(text)
  for _, shape in ipairs(shapes) do
    local digits, rest = text:match(shape[2])
    for _, ending in ipairs(digits and endings or {}) do
      if rest:find(ending) then
        return shape[1], (digits:gsub("[_']", ''))
      end
    end
  end
end

-- a whole number the way code writes it. 3.14, 100px and the 12 in x_12 don't count
---@param zeros? boolean 299792458.0 counts too
local function find_literal(line, init, zeros)
  while true do
    local s, e = line:find("%f[%w_]%d[%w_']*", init)
    if not s then
      return
    end
    local text = line:sub(s, e):gsub("[_']+$", ''):gsub("'%w%w?$", '')
    e = s + #text - 1
    local tail = zeros and line:match('^%.0+[fFdDlLmM]?%f[^%w_.]', e + 1)
    if tail and text:find('^%d+$') then
      return s, e + #tail
    elseif line:find('^%.%d', e + 1) then
      init = line:match('^[%w.]*()', e + 1)
      if line:find('^[eE][+-]%d', init - 1) then -- the 23 in 6.02e+23
        init = line:match('^%d+()', init + 1)
      end
    elseif (line:byte(s - 1) == 46 and line:byte(s - 2) ~= 46) or not parse(text) then -- .5, but not 0..5
      init = e + 1
    else
      return s, e
    end
  end
end

-- the same bits as a signed number, without the minus
local function negative(digits)
  local out, carry = {}, 1
  for i = #digits, 1, -1 do
    local v = 15 - tonumber(digits:sub(i, i), 16) + carry
    out[i], carry = ('%x'):format(v % 16), floor(v / 16)
  end
  return util.to_decimal(table.concat(out), 16)
end

-- a kind for a list of numbers and what they mean
---@param list table<string, string>
---@return whatis.Kind
local function known(name, list)
  local plain, minus = {}, {}
  for number, words in pairs(list) do
    local base, digits = parse(number:match('^%-?(.*)$'))
    local decimal = util.to_decimal(digits, base)
    if number:find('^%-') then
      minus[decimal] = { words = words }
    else
      plain[decimal] = { words = words }
    end
    -- java and windows show 32 and 64-bit values with the top bit set as negative numbers
    if base == 16 and digits:find('^[89a-f]') and (#digits == 8 or #digits == 16) then
      minus[negative(digits)] = { words = words, unsigned = number }
    end
  end
  return {
    name = name,
    find = function(line, init)
      local s, e = find_literal(line, init, true)
      if s and s > init and line:find('^%-', s - 1) and (s == 2 or line:find('^[^%w_)%]]', s - 2)) then
        s = s - 1
      end
      return s, e
    end,
    explain = function(text)
      local sign, number = text:match('^(%-?)(.*)$')
      local base, digits = parse((number:gsub('%.0+%a?$', '')))
      local decimal = util.to_decimal(digits, base)
      local found = (sign == '-' and minus or plain)[decimal]
      if not found then
        return
      end
      local rows = { { 'means', found.words } }
      if found.unsigned then
        rows[2] = { 'unsigned', found.unsigned }
      elseif base ~= 10 then
        rows[2] = { 'decimal', sign .. util.commas(decimal) }
      elseif #decimal <= 15 and sign == '' then
        rows[2] = { 'hex', ('0x%x'):format(tonumber(decimal)) }
      end
      -- small numbers have plenty of other uses
      return { title = 'well-known number', short = found.words, rows = rows, rank = #decimal > 5 and 0 or 2 }
    end,
  }
end

local nothing = ' of nothing, so whatever got hashed was empty'
local hashes = {
  ['d41d8cd98f00b204e9800998ecf8427e'] = 'md5' .. nothing,
  ['da39a3ee5e6b4b0d3255bfef95601890afd80709'] = 'sha-1' .. nothing,
  ['e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'] = 'sha-256' .. nothing,
  ['cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e'] = 'sha-512'
    .. nothing,
  ['e69de29bb2d1d6434b8b29ae775ad8c2e48c5391'] = 'an empty file in git',
  ['4b825dc642cb6eb9a060e54bf8d69288fbee4904'] = 'an empty folder in git, handy to compare a commit with nothing',
}
local sizes = {
  [32] = 'md5, or a uuid without the dashes',
  [40] = 'sha-1, like a git commit',
  [56] = 'sha-224',
  [64] = 'sha-256',
  [96] = 'sha-384',
  [128] = 'sha-512',
}

local hash = {
  name = 'hash',
  find = util.patterns('%f[%w]%x+%f[%W]'),
  explain = function(text, ctx)
    if #text < 7 then
      return
    end
    local lower = text:lower()
    if lower:find('^0+$') and (#text == 40 or ctx.line:find('^index ')) then
      local words = 'no commit or file, git uses it for something that was just made or deleted'
      return { title = 'hash', short = words, rows = { { 'means', words } }, rank = 0 }
    end
    for full, words in pairs(hashes) do -- git and docker often show only the start
      if lower:find('%a') and vim.startswith(full, lower) then
        return { title = 'hash', short = words, rows = { { 'means', words } }, rank = 0 }
      end
    end
    local size = sizes[#text]
    if size and text:find('%a') and text:find('%d') then
      return { title = 'hash', short = size, rows = { { 'size of', size } }, rank = 2 }
    end
  end,
}

-- only the numbers that are the same on linux and macs
local signals = {
  [1] = 'sighup, its terminal went away',
  [2] = 'sigint, ctrl+c',
  [3] = 'sigquit',
  [4] = 'sigill, a bad instruction',
  [5] = 'sigtrap',
  [6] = 'sigabrt, it stopped itself',
  [8] = 'sigfpe, bad math like dividing by zero',
  [9] = 'sigkill, often because memory ran out',
  [11] = 'sigsegv, it touched memory it should not',
  [13] = 'sigpipe, nobody was reading its output',
  [14] = 'sigalrm',
  [15] = 'sigterm, it was asked to stop',
}
local exits = {
  [124] = 'the timeout command ran out of time',
  [126] = "found, but it can't be run",
  [127] = 'command not found',
  [255] = 'exit -1, or ssh itself failed',
}

local exit_words = { 'exit', 'status', 'return', '%f[%w]code', 'errorlevel', '%$%?' }
local between = { ed = true, s = true, with = true, code = true, status = true, error = true, value = true }

-- "exited with code 137" says what it is, the other words only make it likely
local function says_exit(text, ctx)
  local words = ctx.lower:match('.*exit(.-)%f[%w]' .. text)
  for word in (words or ''):gmatch('%w+') do
    if not between[word] then
      return false
    end
  end
  return words ~= nil
end

local exit = {
  name = 'exit code',
  rank = 2,
  find = util.patterns('%f[%w]%d%d%d%f[%W]'),
  explain = function(text, ctx)
    local n = tonumber(text)
    local signal = signals[n - 128]
    local words = exits[n] or (signal and ('stopped by signal %d: %s'):format(n - 128, signal))
    if words and util.mentions(ctx, exit_words) then
      return { title = 'exit code', short = words, rows = { { 'means', words } }, rank = says_exit(text, ctx) and 1 or 2 }
    end
  end,
}

local function binary(n)
  local bits = ''
  repeat
    bits, n = (n % 2) .. bits, floor(n / 2)
  until n == 0
  return vim.trim(((('0'):rep(-#bits % 4) .. bits):gsub('....', '%0 ')))
end

local function bytes(n)
  local units, i = { 'KiB', 'MiB', 'GiB', 'TiB', 'PiB', 'EiB' }, 0
  while n >= 1024 and i < #units do
    n, i = n / 1024, i + 1
  end
  return (n == floor(n) and '%d %s' or '%.2f %s'):format(n, units[i])
end

-- 0x58465342 is "XFSB". lots of magic numbers are just letters
local function as_text(digits)
  if #digits % 2 == 1 or #digits < 4 then
    return
  end
  local text = digits:gsub('..', function(h)
    return string.char(tonumber(h, 16))
  end)
  return text:find('^[ -~]+$') and text:find('%w%w') and text or nil
end

-- 0x3dcccccd is 0.1. only for floats that come out short, since any number is some float
local function as_float(digits)
  local wide = #digits == 16
  if not wide and #digits ~= 8 then
    return
  end
  local high = tonumber(digits:sub(1, 8), 16)
  local sign = high >= 2 ^ 31 and -1 or 1
  local steps = wide and 2 ^ 20 or 2 ^ 23
  local exponent = floor(high % 2 ^ 31 / steps)
  if exponent == 0 or exponent == (wide and 2047 or 255) then
    return
  end
  local fraction = (high % steps + (wide and tonumber(digits:sub(9), 16) / 2 ^ 32 or 0)) / steps
  local value = sign * (1 + fraction) * 2 ^ (exponent - (wide and 1023 or 127))
  local text = (wide and '%.15g' or '%.7g'):format(value)
  return #text <= 8 and (text:find('[.e]') and text or text .. '.0') or nil
end

-- what javascript, and with it a lot of json, makes of a number that's too big for it
local function in_javascript(value)
  for digits = 15, 17 do
    local text = ('%%.%de'):format(digits - 1):format(value)
    if tonumber(text) == value then
      local head, power = text:gsub('%.', ''):match('^(%d+)e%+(%d+)$')
      return head .. ('0'):rep(power + 1 - digits)
    end
  end
end

local time_words = {
  'timeout', 'ttl', 'expir', 'interval', 'delay', '%f[%a]age%f[%A]', 'duration', 'wait', 'poll', 'retry', 'refresh', 'second',
  'secs?%f[%W]', 'lifetime', 'period', 'sleep', 'validity',
}
local ms_words = { 'settimeout', 'setinterval', 'milli', '_ms%f[%W]', '%f[%w]ms%f[%W]', 'debounce', 'throttle' }
local size_words = { 'size', 'byte', 'limit', 'mem', 'buffer', 'length', 'capacity', 'quota', 'heap', 'storage' }

local number = {
  name = 'number',
  rank = 3,
  find = function(line, init)
    local s, e = find_literal(line, init)
    if not s or line:find('^0%a', s) then
      return s, e
    end
    while true do -- take all of 60 * 60 * 24 and 1 << 20
      local _, more = line:find('^%s*%*%s*%d[%d_]*%f[%W]', e + 1)
      if not more then
        _, more = line:find('^%s*<<%s*%d+%f[%W]', e + 1)
      end
      if not more or line:find('^%.%d', more + 1) then
        return s, e
      end
      e = more
    end
  end,
  explain = function(text, ctx)
    local rows, base, digits, value = {}, 10, '', 1
    if text:find('[*<]') then
      for op, n in ('*' .. text:gsub('[_%s]', ''):gsub('<<', '<')):gmatch('([*<])(%d+)') do
        value = op == '*' and value * tonumber(n) or value * 2 ^ tonumber(n)
      end
      digits = ('%.0f'):format(value)
      rows[1] = { 'equals', util.commas(digits) }
    else
      base, digits = parse(text)
      local decimal = util.to_decimal(digits, base)
      if base ~= 10 then
        rows[1] = { 'decimal', util.commas(decimal) }
      end
      value = tonumber(decimal) or 0
    end
    if base == 16 then
      local letters = as_text(digits)
      if letters then
        rows[#rows + 1] = { 'as text', ('"%s", or "%s" in the other byte order'):format(letters, letters:reverse()) }
      end
      rows[#rows + 1] = as_float(digits) and { 'as a float', as_float(digits) }
      local char = #digits == 2 and value < 128 and (characters[value] or (value > 32 and string.char(value)))
      rows[#rows + 1] = char and { 'character', char } or nil
    end
    if value >= 2 ^ 53 then -- lua can't do exact math with these
      if base == 10 then
        rows[#rows + 1] = { 'hex', '0x' .. util.to_hex(digits) }
      end
      local other = value < 1e21 and in_javascript(value)
      if other and other ~= util.to_decimal(digits, base) then
        rows[#rows + 1] = { 'javascript', 'turns it into ' .. other }
      end
      return { title = 'number', short = rows[1][2], rows = rows }
    end
    if base ~= 16 then
      rows[#rows + 1] = { 'hex', ('0x%x'):format(value) }
    end
    if base ~= 2 and value < 2 ^ 32 then
      rows[#rows + 1] = { 'binary', binary(value) }
    end
    if base == 16 and value >= 2 ^ 31 and value < 2 ^ 32 then
      rows[#rows + 1] = { 'signed', ('%.0f as a 32-bit integer'):format(value - 2 ^ 32) }
    end
    if base == 10 then
      local ms = not ctx.asked and util.mentions(ctx, ms_words)
      local a_time = ms or util.mentions(ctx, time_words) or (value % 60 == 0 and value % 1024 ~= 0)
      local a_size = util.mentions(ctx, size_words) or value % 1024 == 0
      if value >= 1024 and (a_size or not a_time) then
        rows[#rows + 1] = { 'as bytes', bytes(value) }
      end
      if value >= 60 and value < 1e9 and a_time and not ms then
        rows[#rows + 1] = { 'as seconds', time.exact(value) }
      end
      if value >= 1000 and value < 1e12 and (ms or (a_time and value % 1000 == 0)) then
        rows[#rows + 1] = { 'as ms', value < 60000 and ('%g seconds'):format(value / 1000) or time.exact(value / 1000) }
      end
    end
    return { title = 'number', short = rows[1][2], rows = rows }
  end,
}

local size = {
  name = 'size',
  rank = 2,
  find = util.patterns('%f[%w.]%d+%.?%d* ?[kKmMgGtTpP]i?[bB]?%f[%W]'),
  explain = function(text)
    local n, unit = text:match('^([%d.]+) ?(%a+)$')
    local power = ('kmgtp'):find(unit:sub(1, 1):lower(), 1, true)
    n = tonumber(n)
    if unit:find('^%ui') or unit:find('^.ib$') then -- 128Mi in kubernetes, but not 2pi
      local words = util.commas(n * 1024 ^ power) .. ' bytes'
      return { title = 'size', short = words, rows = { { 'is', words } } }
    elseif unit:find('^.B$') or unit:find('^%lb$') then -- Mb is a megabit
      local small, big = n * 1000 ^ power, n * 1024 ^ power
      local words = util.commas(small) .. ' bytes'
      return {
        title = 'size',
        short = words,
        rows = { { 'is', words .. ', the same as ' .. bytes(small) }, { 'or', util.commas(big) .. ' bytes, for programs that count in 1024s' } },
      }
    end
  end,
}

---@type whatis.Kind[]
return { known('constant', require('whatis.constants')), known('limit', require('whatis.limits')), hash, exit, size, number }
