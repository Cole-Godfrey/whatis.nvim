local time = require('whatis.time')

local M = {}

local months = {
  'january', 'february', 'march', 'april', 'may', 'june',
  'july', 'august', 'september', 'october', 'november', 'december',
}
M.months = months
local month_names, day_names = {}, {}
for i, name in ipairs(months) do
  month_names[name:sub(1, 3)] = i
end
for i = 0, 6 do
  day_names[time.weekdays[i]:sub(1, 3)] = i
end

local macros = {
  ['@yearly'] = '0 0 1 1 *',
  ['@annually'] = '0 0 1 1 *',
  ['@monthly'] = '0 0 1 * *',
  ['@weekly'] = '0 0 * * 0',
  ['@daily'] = '0 0 * * *',
  ['@midnight'] = '0 0 * * *',
  ['@hourly'] = '0 * * * *',
}

---@class whatis.CronField
---@field has table<integer, boolean>
---@field list integer[]
---@field any boolean matches every value
---@field star boolean starts with a star, which changes how the two day fields combine
---@field step? integer
---@field too_big? string a step that never gets past the first value, like */90 for minutes

---@return whatis.CronField?
local function field(text, lo, hi, names)
  local has, step = {}, nil
  local function number(s)
    return s:match('^%d+$') and tonumber(s) or (names and names[s:lower()])
  end
  for part in (text .. ','):gmatch('([^,]*),') do
    local range, by = part:match('^([^/]+)/(%d+)$')
    range = range or part
    local n = tonumber(by or 1)
    if n == 0 then
      return
    end
    local a, b
    if range == '*' or range == '?' then
      a, b = lo, hi
      step = by and text == part and n or nil
    else
      local x, y = range:match('^(%w+)%-(%w+)$')
      a = number(x or range)
      b = y and number(y) or a
      if by and not x then
        b = hi -- 5/15 means every 15 starting from 5
      end
      if b == 0 and a and a > 0 and names == day_names then
        b = 7 -- fri-sun
      end
    end
    if not a or not b or a < lo or b > hi or a > b then
      return
    end
    for i = a, b, n do
      has[i] = true
    end
  end
  if names == day_names and has[7] then
    has[0], has[7] = true, nil
  end
  local list = vim.tbl_keys(has)
  table.sort(list)
  local size = names == day_names and 7 or hi - lo + 1
  return {
    has = has,
    list = list,
    any = #list == size,
    star = text:find('^[*?]') ~= nil,
    step = #list > 1 and step or nil,
    too_big = step and #list == 1 and text or nil,
  }
end

---@param text string five fields, six with seconds first, or a name like @daily
---@param aws? boolean minute hour day month weekday year, with sunday as 1
function M.parse(text, aws)
  if text:lower() == '@reboot' then
    return { reboot = true }
  end
  local f = vim.split(vim.trim(macros[text:lower()] or text), '%s+')
  local spec = {}
  if aws then
    if #f ~= 6 or f[6] ~= '*' or f[5]:find('/') then
      return
    end
    f[5] = f[5]:gsub('%d+', function(n)
      return tostring(tonumber(n) - 1)
    end)
    f[6] = nil
  elseif #f == 6 then
    -- quartz counts weekdays from 1 and spring from 0, so with a ? a number could be either
    if text:find('?', 1, true) and f[6]:find('%d') then
      return
    end
    spec.second = field(table.remove(f, 1), 0, 59)
    if not spec.second then
      return
    end
  end
  if #f ~= 5 then
    return
  end
  spec.minute = field(f[1], 0, 59)
  spec.hour = field(f[2], 0, 23)
  spec.dom = field(f[3], 1, 31)
  spec.month = field(f[4], 1, 12, month_names)
  spec.dow = field(f[5], 0, 7, day_names)
  if spec.minute and spec.hour and spec.dom and spec.month and spec.dow then
    return spec
  end
end

local function join(list)
  if #list < 2 then
    return list[1] or ''
  end
  return table.concat(list, ', ', 1, #list - 1) .. ' and ' .. list[#list]
end

-- { 1, 2, 3, 5 } with a name for each number becomes "one to three and five"
local function ranges(list, name)
  local out, i = {}, 1
  while i <= #list do
    local j = i
    while list[j + 1] == list[j] + 1 do
      j = j + 1
    end
    if j - i >= 2 then
      out[#out + 1] = name(list[i]) .. ' to ' .. name(list[j])
    else
      for k = i, j do
        out[#out + 1] = name(list[k])
      end
    end
    i = j + 1
  end
  return join(out), #out
end

local function contiguous(list)
  return list[#list] - list[1] == #list - 1
end

local function clock(h, m)
  return ('%02d:%02d'):format(h, m)
end

local function past(m)
  return (':%02d'):format(m)
end

local function ordinal(n)
  local tens = n % 100
  local suffix = (tens < 11 or tens > 13) and ({ 'st', 'nd', 'rd' })[n % 10] or 'th'
  return n .. suffix
end

-- { 8, 9, 20 } from :00 to :55 becomes "08:00 to 09:55 and 20:00 to 20:55"
local function blocks(hours, first, last)
  local out, i = {}, 1
  while i <= #hours do
    local j = i
    while hours[j + 1] == hours[j] + 1 do
      j = j + 1
    end
    out[#out + 1] = clock(hours[i], first) .. ' to ' .. clock(hours[j], last)
    i = j + 1
  end
  return join(out)
end

-- the part about hours and minutes, and whether it already covers a whole day
local function describe_time(spec)
  local minute, hour = spec.minute, spec.hour
  local mins, hours = minute.list, hour.list
  local every
  if spec.second and not (#spec.second.list == 1) then
    local s = spec.second
    if not minute.any or not (s.any or s.step) then
      return
    end
    every = s.any and 'every second' or ('every %d seconds'):format(s.step)
  elseif minute.any then
    every = 'every minute'
  elseif minute.step then
    every = ('every %d minutes'):format(minute.step)
    if 60 % minute.step ~= 0 then
      every = every .. ' (starting over each hour)'
    end
  elseif #mins > 2 and contiguous(mins) and #hours == 1 then
    every = 'every minute'
  end

  local even_hours = hour.step and 24 % hour.step == 0
  if every then
    if hour.any then
      return every, true
    elseif even_hours then
      return ('%s, but only in every %s hour from midnight'):format(every, ordinal(hour.step)), true
    end
    return every .. ' from ' .. blocks(hours, mins[1], mins[#mins]), true
  end

  if #mins == 1 then
    local at = mins[1] == 0 and '' or ' at ' .. past(mins[1])
    if hour.any then
      return 'every hour' .. (at == '' and ', on the hour' or at), true
    elseif even_hours then
      return ('every %d hours%s'):format(hour.step, at == '' and '' or at), true
    elseif #hours > 3 and contiguous(hours) then
      return ('every hour from %s to %s'):format(clock(hours[1], mins[1]), clock(hours[#hours], mins[1])), true
    end
  end
  if #mins * #hours <= 6 or #mins == 1 then
    local times = {}
    for _, h in ipairs(hours) do
      for _, m in ipairs(mins) do
        times[#times + 1] = clock(h, m)
      end
    end
    return 'at ' .. join(times), false
  end
  local at = 'every hour ' .. (contiguous(mins) and 'from ' or 'at ') .. ranges(mins, past)
  if hour.any then
    return at, true
  end
  return at .. ', from ' .. blocks(hours, mins[1], mins[#mins]), true
end

local function describe_days(spec)
  local dom, dow, month = spec.dom, spec.dow, spec.month
  local on_date, on_weekday
  if not dom.any then
    on_date = dom.step and ('every %d days, starting over on the 1st'):format(dom.step)
      or 'on the ' .. ranges(dom.list, ordinal)
  end
  if not dow.any then
    local list = vim.deepcopy(dow.list)
    if list[1] == 0 then
      table.remove(list, 1)
      list[#list + 1] = 7 -- say sunday last, so a weekend is "saturday and sunday"
    end
    local text = ranges(list, function(d)
      return time.weekdays[d % 7]
    end)
    on_weekday = #list == 1 and 'every ' .. text or text
  end
  local in_months
  if not month.any then
    local text, n = ranges(month.list, function(m)
      return months[m]
    end)
    in_months = (n == 1 and #month.list > 2 and 'from ' or 'in ') .. text
  end

  local days
  if on_date and on_weekday then
    if dom.star or dow.star then
      days = on_weekday .. ', but only on '
        .. (dom.step == 2 and 'odd days' or 'day ' .. ranges(dom.list, tostring)) .. ' of the month'
    else
      days = on_date .. ', and also ' .. on_weekday
    end
  elseif on_date and in_months and #dom.list == 1 and #month.list == 1 then
    return ('on %s %s'):format(months[month.list[1]], ordinal(dom.list[1]))
  elseif on_date and not in_months and not dom.step then
    days = on_date .. ' of every month'
  else
    days = on_date or on_weekday
  end
  return days, in_months
end

---@return string?
function M.describe(spec)
  if spec.reboot then
    return 'once, each time the machine starts'
  end
  local at, whole_day = describe_time(spec)
  if not at then
    return
  end
  local days, in_months = describe_days(spec)
  if days then
    at = at .. (not whole_day and (days:find('^on ') or days:find('^every ')) and ' ' or ', ') .. days
  elseif not whole_day then
    at = at .. ' every day'
  end
  if in_months then
    at = at .. ', ' .. in_months
  end
  if spec.second and #spec.second.list == 1 and spec.second.list[1] ~= 0 then
    at = ('%s, at second %d'):format(at, spec.second.list[1])
  end
  return at
end

-- the next runs after a day and minute, both on whatever clock the cron job uses
---@return { days: integer, minute: integer }[]
function M.next(spec, days, minute, count)
  local out = {}
  -- 29 february on one weekday can be 40 years away, when a year like 2100 is in between
  for i = 0, 15000 do
    local _, m, d = time.date(days + i)
    local dom, dow = spec.dom.has[d], spec.dow.has[time.weekday(days + i)]
    local match
    if spec.dom.star or spec.dow.star then
      match = dom and dow
    else
      match = dom or dow -- with both set, cron runs when either one fits
    end
    if match and spec.month.has[m] then
      for _, h in ipairs(spec.hour.list) do
        for _, mi in ipairs(spec.minute.list) do
          local at = h * 60 + mi
          if i > 0 or at > minute then
            out[#out + 1] = { days = days + i, minute = at }
            if #out == count then
              return out
            end
          end
        end
      end
    end
  end
  return out
end

local function looks_like_field(word)
  for part in (word .. ','):gmatch('([^,]*),') do
    local base = part:gsub('/%d+$', '')
    local a, b = base:match('^(%w+)%-(%w+)$')
    for _, v in ipairs(a and { a, b } or { base }) do
      local name = v:lower()
      if not (v:find('^[*?]$') or v:find('^%d+$') or month_names[name] or day_names[name] or v:find('^%d*[LW]$')) then
        return false
      end
    end
  end
  return true
end

-- finds five or six fields in a row. longer rows are left alone instead of guessed at
function M.find(line, init, hint)
  local best_s, best_e
  local function offer(s, e)
    if s >= init and (not best_s or s < best_s) then
      best_s, best_e = s, e
    end
  end

  for s, word in line:gmatch('%f[@%w]()(@%a+)') do
    if macros[word:lower()] or word:lower() == '@reboot' then
      offer(s, s + #word - 1)
    end
  end
  for s, args in line:gmatch('()cron(%b())') do
    if M.parse(args:sub(2, -2), true) then
      offer(s, s + #args + 3)
    end
  end

  -- 2 * 3 * 4 is more likely a multiplication, without quotes around it
  local function is_product(text, s, e)
    local shape = text:gsub('%d+', 'n'):gsub('%s+', ' '):gsub('^%* ', '') .. ' '
    return shape:gsub('n %* ', ''):find('^n? ?$') and not (line:find('^["\'`]', s - 1) and line:find('^["\'`]', e + 1))
  end

  local run = {}
  local function close()
    if #run == 5 or #run == 6 then
      local s, e = run[1].s, run[#run].e
      local text = line:sub(s, e)
      if (hint or (text:find('[*?]') and not is_product(text, s, e))) and M.parse(text) then
        offer(s, e)
      end
    end
    run = {}
  end
  for at, raw in line:gmatch('()(%S+)') do
    local opening = raw:match('^["\'`(%[]*')
    local word = raw:sub(#opening + 1):gsub('["\'`)%],;]+$', '')
    if opening ~= '' then
      close()
    end
    if word ~= '' and looks_like_field(word) then
      local s = at + #opening
      run[#run + 1] = { s = s, e = s + #word - 1 }
      if #raw > #opening + #word then
        close()
      end
    else
      close()
    end
  end
  close()
  return best_s, best_e
end

return M
