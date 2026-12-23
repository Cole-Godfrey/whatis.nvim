local time = require('whatis.time')

local M = {}

-- a find function that tries several patterns. the earliest match wins, then the longest.
-- it remembers the next match of each pattern, or long lines would get searched over and over
function M.patterns(...)
  local list = { ... }
  local seen, found
  return function(line, init)
    if line ~= seen then
      seen, found = line, {}
    end
    local bs, be
    for i, p in ipairs(list) do
      local next = found[i]
      if not next or init < next.from or init > next.s then
        local s, e = line:find(p, init)
        next = { from = init, s = s or math.huge, e = e }
        found[i] = next
      end
      if next.e and (not bs or next.s < bs or (next.s == bs and next.e > be)) then
        bs, be = next.s, next.e
      end
    end
    return bs, be
  end
end

-- a pattern for n hex digits
function M.hex(n)
  return ('%x'):rep(n)
end

-- whether the line says what the value is. asking about a value directly counts too
---@param ctx whatis.Context
---@param words string[] patterns, always the same table so the answer can be remembered
function M.mentions(ctx, words)
  if ctx.asked then
    return true
  end
  ctx.said = ctx.said or {}
  if ctx.said[words] == nil then
    ctx.said[words] = vim.iter(words):any(function(word)
      return ctx.lower:find(word) ~= nil
    end)
  end
  return ctx.said[words]
end

-- the rows every moment in time gets
function M.moment(t, ctx, frac)
  local rows = { { 'utc', time.format(t, { utc = true, frac = frac }) } }
  if time.offset(t) ~= 0 then
    rows[2] = { 'local', time.format(t, { frac = frac }) }
  end
  rows[#rows + 1] = { 'when', time.relative(t, ctx.now) }
  return rows
end

function M.short_time(t, ctx)
  return time.format(t, { utc = ctx.utc, weekday = false })
end

function M.clip(text, max)
  return vim.fn.strchars(text) > max and vim.fn.strcharpart(text, 0, max) .. '…' or text
end

function M.commas(n)
  local text = type(n) == 'string' and n or ('%.0f'):format(n)
  return (text:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))
end

-- also takes the kind made for urls, which has - and _ and no = at the end
function M.from_base64(text)
  local b = text:gsub('%-', '+'):gsub('_', '/'):gsub('=+$', '')
  local ok, out = pcall(vim.base64.decode, b .. ('='):rep(-#b % 4))
  return ok and out or nil
end

-- valid utf-8 without control characters, so something a person could read
function M.readable(text)
  if not text or text:find('^%s*$') or text:find('[%z\1-\8\11\12\14-\31\127]') then
    return false
  end
  local i = 1
  while i <= #text do
    local b = text:byte(i)
    local more = b < 0x80 and 0 or b < 0xC2 and -1 or b < 0xE0 and 1 or b < 0xF0 and 2 or b < 0xF5 and 3 or -1
    if more < 0 or not text:find('^' .. ('[\128-\191]'):rep(more), i + 1) then
      return false
    end
    i = i + more + 1
  end
  return true
end

-- digits in any base to a decimal string, since 64-bit values don't fit in a lua number
function M.to_decimal(digits, base)
  local limbs = { 0 }
  for c in digits:gmatch('%w') do
    local carry = tonumber(c, 16)
    for i = 1, #limbs do
      local v = limbs[i] * base + carry
      limbs[i], carry = v % 1e7, math.floor(v / 1e7)
    end
    if carry > 0 then
      limbs[#limbs + 1] = carry
    end
  end
  local out = { ('%d'):format(limbs[#limbs]) }
  for i = #limbs - 1, 1, -1 do
    out[#out + 1] = ('%07d'):format(limbs[i])
  end
  return table.concat(out)
end

-- the other way around, from a decimal string to hex
function M.to_hex(decimal)
  local out = ''
  repeat
    local left, carry = '', 0
    for c in decimal:gmatch('%d') do
      carry = carry * 10 + tonumber(c)
      left, carry = left .. math.floor(carry / 16), carry % 16
    end
    decimal, out = left:gsub('^0+', ''), ('%x'):format(carry) .. out
  until decimal == ''
  return out
end

return M
