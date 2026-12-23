local cron = require('whatis.cron')
local time = require('whatis.time')
local util = require('whatis.util')

local floor = math.floor

local month_numbers = {}
for i, name in ipairs(cron.months) do
  month_numbers[name:sub(1, 3)] = i
end

-- 2026-12-22, maybe with a time and a zone behind it
local function find_iso(line, init)
  local s, e = line:find('%f[%w]%d%d%d%d%-%d%d%-%d%d%f[%D]', init)
  if not s then
    return
  end
  local rest = line:sub(e + 1)
  local clock = rest:match('^[Tt ]%d%d:%d%d:%d%d[.,]%d+') or rest:match('^[Tt ]%d%d:%d%d:%d%d') or rest:match('^[Tt ]%d%d:%d%d')
  if clock then
    rest = rest:sub(#clock + 1)
    local zone = rest:match('^ ?[Zz]%f[%W]') or rest:match('^ UTC%f[%W]') or rest:match('^ ?[+-]%d%d:?%d%d%f[%D]')
      or rest:match('^[+-]%d%d%f[%D]')
    e = e + #clock + (zone and #zone or 0)
  end
  return s, e
end

local basic = '(%d%d%d%d)(%d%d)(%d%d)T(%d%d)(%d%d)(%d%d)(Z?)' -- calendars and aws
local http = '(%d%d?) (%a%a%a) (%d%d%d%d) (%d%d):(%d%d):(%d%d) ([+-]?%w+)' -- http headers and mail
local log = '(%d%d)/(%a%a%a)/(%d%d%d%d):(%d%d):(%d%d):(%d%d) ([+-]%d%d%d%d)' -- nginx and apache

---@return { y: integer, m: integer, d: integer, h?: integer, min?: integer, s?: integer, frac?: string, zone?: string }?
local function read(text)
  local y, m, d, h, min, s, zone = text:match('^' .. basic .. '$')
  if not y then
    d, m, y, h, min, s, zone = text:match(http .. '$')
    if not y then
      d, m, y, h, min, s, zone = text:match('^' .. log .. '$')
    end
    m = m and month_numbers[m:lower()]
  end
  local frac
  if not y then
    local rest
    y, m, d, rest = text:match('^(%d+)%-(%d+)%-(%d+)(.*)$')
    h, min, s, frac, zone = rest:match('^.(%d%d):(%d%d):?(%d?%d?)[.,]?(%d*)%s*(.*)$')
  end
  return m and {
    y = tonumber(y), m = tonumber(m), d = tonumber(d),
    h = tonumber(h), min = tonumber(min), s = tonumber(s) or 0,
    frac = frac, zone = zone,
  }
end

local function explain_day(days, ctx)
  local diff = days - floor((ctx.now + time.offset(ctx.now)) / 86400)
  local when = ({ [-1] = 'yesterday', [0] = 'today', [1] = 'tomorrow' })[diff] or time.relative(diff * 86400, 0)
  -- iso weeks run from monday and belong to the year their thursday is in
  local thursday = days - (time.weekday(days) + 6) % 7 + 3
  local week = floor((thursday - time.days(time.date(thursday), 1, 1)) / 7) + 1
  return {
    title = 'date',
    short = when,
    rows = { { 'day', ('%s, week %d'):format(time.weekdays[time.weekday(days)], week) }, { 'when', when } },
  }
end

local date = {
  name = 'date',
  rank = 0,
  find = function(line, init)
    local s, e = find_iso(line, init)
    local s2, e2 = util.patterns('%f[%w]' .. basic .. '%f[%W]', '%f[%w]' .. http .. '%f[%W]', '%f[%w]' .. log .. '%f[%W]')(line, init)
    if s2 and (not s or s2 < s) then
      -- take the weekday in "Tue, 22 Dec 2026" along
      local from = line:sub(init, s2 - 1):match('()%f[%w]%a%a%a,? $')
      return from and init + from - 1 or s2, e2
    end
    return s, e
  end,
  explain = function(text, ctx)
    local at = read(text)
    if not at or at.m < 1 or at.m > 12 or at.d < 1 or at.d > 31 then
      return
    elseif not time.valid(at.y, at.m, at.d) then
      local why = ("doesn't exist, %s %d has %d days"):format(cron.months[at.m], at.y, time.month_length(at.y, at.m))
      return { title = 'date', short = why, rows = { { 'day', why } } }
    end
    local days = time.days(at.y, at.m, at.d)
    if not at.h then
      return explain_day(days, ctx)
    elseif at.h > 24 or at.min > 59 or at.s > 60 then
      return
    end
    if at.zone == '' then
      local t = time.from_local(at.y, at.m, at.d, at.h, at.min, at.s)
      return {
        title = 'date and time',
        short = time.relative(t, ctx.now),
        rows = {
          { 'day', time.weekdays[time.weekday(days)] },
          { 'when', time.relative(t, ctx.now) .. ", if that's this machine's time" },
          { 'unix', ("%d if it's utc"):format(time.utc(at.y, at.m, at.d, at.h, at.min, at.s)) },
        },
      }
    end
    local sign, zh, zm = at.zone:match('^([+-])(%d%d):?(%d*)$')
    if not sign and not vim.list_contains({ 'z', 'utc', 'gmt' }, at.zone:lower()) then
      return -- names like est mean different things in different places
    end
    local shift = sign and (tonumber(zh) * 3600 + (tonumber(zm) or 0) * 60) * (sign == '-' and -1 or 1) or 0
    local t = time.utc(at.y, at.m, at.d, at.h, at.min, at.s) - shift
    local rows = util.moment(t, ctx, at.frac)
    rows[#rows + 1] = { 'unix', ('%d'):format(t) }
    return { title = 'date and time', short = util.short_time(t, ctx), rows = rows }
  end,
}

local iso_units = {
  { Y = { 'year' }, M = { 'month' }, W = { 'week', 604800 }, D = { 'day', 86400 } },
  { H = { 'hour', 3600 }, M = { 'minute', 60 }, S = { 'second', 1 } },
}

-- P1DT12H, used by youtube, calendars and java
local function iso_duration(text)
  local day_part, t, clock_part = text:match('^P([^T]*)(T?)(.*)$')
  if not day_part or (t == 'T' and clock_part == '') then
    return
  end
  local out, seconds, fixed = {}, 0, true
  for i, part in ipairs({ day_part, clock_part }) do
    local left = part:gsub('(%d+[.,]?%d*)(%a)', function(n, u)
      local unit = iso_units[i][u]
      n = tonumber((n:gsub(',', '.')))
      if not unit or not n then
        return
      end
      out[#out + 1] = ('%s %s%s'):format(tostring(n), unit[1], n == 1 and '' or 's')
      seconds, fixed = seconds + n * (unit[2] or 0), fixed and unit[2] ~= nil
      return ''
    end)
    if left ~= '' then
      return
    end
  end
  if #out == 0 then
    return
  end
  local words = table.concat(out, ' ')
  local rows = { { 'means', words } }
  if fixed and seconds >= 60 then
    rows[2] = { 'seconds', util.commas(seconds == floor(seconds) and seconds or tostring(seconds)) }
  end
  return { title = 'duration', short = words, rows = rows }
end

local span_words = { 'duration', 'period', 'interval', 'retention', 'ttl', 'expir', 'every', 'max_?age', 'lifecycle', 'delay', 'timeout' }

local duration = {
  name = 'duration',
  find = util.patterns('%f[%w]P[%d.,YMWDTHS]+%f[%W]', '%f[%w]%d+[hs]%f[%W]', '%f[%w]%d+ms%f[%W]'),
  explain = function(text, ctx, s)
    if text:find('^P') then
      -- P2D is also a drawing mode in processing
      local short = text:find('^P%d+%u$') and not ctx.line:find('^["\']', s - 1)
      return not (short and not util.mentions(ctx, span_words)) and iso_duration(text) or nil
    end
    -- 720h, the way go and kubernetes write it
    local n, unit = text:match('^(%d+)(%a+)$')
    local seconds = tonumber(n) * ({ h = 3600, s = 1, ms = 0.001 })[unit]
    if (unit == 'h' and seconds < 86400) or seconds < 60 or seconds >= 1e10 or (s > 1 and ctx.line:find('^[%[?;.%%]', s - 1)) then
      return
    end
    local words = time.exact(seconds)
    local days = unit == 'h' and seconds % 86400 == 0
    return { title = 'duration', short = words, rows = { { 'means', words } }, rank = days and 1 or 2 }
  end,
}

-- unique_id=1615142350 is not a time
local function is_id(line, s)
  local key = line:sub(math.max(s - 40, 1), s - 1):match('([%w_]+)["\']?%s*[=:]%s*["\']?$')
  return key ~= nil
    and (key:find('^%a?[iI][dD]$') or key:find('_[iI][dD]$') or key:find('%lI[dD]$') or key:lower():find('hash$') or key:lower():find('seed$')) ~= nil
end

local units = { [10] = 'seconds', [13] = 'milliseconds', [16] = 'microseconds', [19] = 'nanoseconds' }
local stamp_words = { 'time', 'stamp', 'nano', '_ns%f[%W]', '%f[%w]ns%f[%W]', '%f[%w]ts%f[%W]', '_at%f[%W]', 'date', 'epoch', 'expir', '%f[%a]exp%f[%A]' }

local unix = {
  name = 'unix time',
  find = function(line, init)
    local s, e = line:find('%f[%w]%d+%f[%W]', init)
    local fraction = s and line:match('^%.%d+%f[%W]', e + 1)
    return s, fraction and e + #fraction or e
  end,
  explain = function(text, ctx, s)
    if s > 1 and ctx.line:find('^%-', s - 1) and (s == 2 or ctx.line:find('^[^%w_)%]]', s - 2)) then
      return -- negative
    elseif is_id(ctx.line, s) then
      return
    end
    local int, frac = text:match('^(%d+)%.?(%d*)$')
    local unit = units[#int]
    if not unit or (frac ~= '' and #int ~= 10) then
      return
    end
    local t = tonumber(int:sub(1, 10))
    if t < 1e9 or t >= 4102444800 then -- 2001 to 2100
      return
    end
    if t > ctx.now + 20 * 31556952 and not util.mentions(ctx, stamp_words) then -- 20 years from now
      return
    end
    -- 1000000000 and 1073741824 (1 gib) are more likely to be themselves
    local n = tonumber(int)
    if not ctx.asked and (int:find('^%d0+$') or n % 2 ^ 20 == 0 or (n + 1) % 2 ^ 20 == 0) then
      return
    end
    frac = int:sub(11) .. frac
    return {
      title = 'unix time in ' .. unit,
      short = util.short_time(t, ctx),
      rows = util.moment(t, ctx, not frac:find('^0*$') and frac or nil),
      -- ids from discord and x have 19 digits too
      rank = #int == 19 and (ctx.asked or not util.mentions(ctx, stamp_words)) and 3 or 1,
    }
  end,
}

---@type whatis.Kind[]
return { date, duration, unix }
