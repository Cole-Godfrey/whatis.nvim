-- the formats that dates get written in, like %Y-%m-%d, yyyy-MM-dd, YYYY-MM-DD and 2006-01-02
local util = require('whatis.util')

local module
local function dates()
  module = module or require('whatis.dates')
  return module
end

local names = {
  java = 'java, kotlin, swift', moment = 'moment, day.js', dotnet = '.net', strftime = 'strftime', mysql = 'mysql', php = 'php', sql = 'postgres, oracle', go = 'go',
}

local by_language = {
  java = 'java', swift = 'java', dart = 'java', xml = 'java', yaml = 'java', json = 'java', toml = 'java', properties = 'java', markdown = 'java',
  csharp = 'dotnet', powershell = 'dotnet', javascript = 'moment', html = 'moment', go = 'go',
}

-- what's in front of a format, in lowercase. () is where it starts and where it ends
local called = {
  { 'java', 'simpledateformat', 'simpledateformat%(%s*"()[^"]+()"' }, { 'java', 'ofpattern', 'ofpattern%(%s*"()[^"]+()"' },
  { 'java', 'forpattern', 'forpattern%(%s*"()[^"]+()"' }, { 'java', 'appendpattern', 'appendpattern%(%s*"()[^"]+()"' },
  { 'java', 'fastdateformat', 'getinstance%(%s*"()[^"]+()"' }, { 'java', 'jsonformat', 'pattern%s*=%s*"()[^"]+()"' },
  { 'java', 'datetimeformat', 'datetimeformat%(%s*[pattern%s=]*"()[^"]+()"' }, { 'java', 'dateformat', '%f[%w]dateformat%(%s*[\'"]()[^\'"]+()[\'"]' },
  { 'java', 'dateformat', '%.dateformat%s*=%s*"()[^"]+()"' }, { 'java', 'setdateformat', 'setdateformat[:(]%s*@?"()[^"]+()"' },
  { 'java', '%d{', '%%d{()[^{}]+()}' }, { 'java', '%date{', '%%date{()[^{}]+()}' }, { 'java', 'date', '|%s*date%s*:%s*[\'"]()[^\'"%%]+()[\'"]' },
  { 'java', 'toformat', '%.toformat%(%s*[\'"`]()[^"`]-()[\'"`]%)' },
  { 'dotnet', 'parseexact', 'parseexact%([^"]*"()[^"]+()"' }, { 'dotnet', 'customformat', 'customformat%s*=%s*"()[^"]+()"' },
  { 'dotnet', 'get-date', '%-format%s+["\']?()[%w%-/.:_ \']-()["\')|;]' },
  { 'mysql', 'date_format', 'date_format%([^"\']-,%s*["\']()[^"\']*%%[^"\']*()["\']' }, { 'mysql', 'str_to_date', 'str_to_date%(.-,%s*["\']()[^"\']*%%[^"\']*()["\']' },
  { 'mysql', 'time_format', 'time_format%([^"\']-,%s*["\']()[^"\']*%%[^"\']*()["\']' }, { 'mysql', 'from_unixtime', 'from_unixtime%([^"\']-,%s*["\']()[^"\']*%%[^"\']*()["\']' },
  { 'php', 'date', '%f[%w]g?m?date%(%s*["\']()[^"\'%%]+()["\']' }, { 'php', 'format', '%->%l-format%(%s*["\']()[^"\'%%]+()["\']' },
  { 'php', 'createfrom', 'createfrom%l*format%(%s*["\']()[^"\'%%]+()["\']' }, { 'php', 'date', '|%s*date%(%s*["\']()[^"\'%%]+()["\']' },
  { 'php', '_date(', '_date%(%s*["\']()[^"\'%%]+()["\']' },
  { 'sql', 'to_char', 'to_char%([^\']-,%s*\'()[^\']+()\'' }, { 'sql', 'to_date', 'to_date%(.-,%s*\'()[^\']+()\'%s*[,)]' },
  { 'sql', 'to_timestamp', 'to_timestamp%(.-,%s*\'()[^\']+()\'%s*[,)]' }, { 'sql', 'nls_', 'nls_%l*_format%s*=%s*\'()[^\']+()\'' },
  { 'strftime', 'date', '%f[%w]date%s[^|;]-["\']%+()[^"\']*%%[^"\']+()["\']' }, { 'strftime', 'date', '%f[%w]date%s[^|;]-%+["\']()[^"\']*%%[^"\']+()["\']' },
  { 'strftime', 'date', '%f[%w]date%s[^|;]-%s%+()[^%s"\'`)|;%%]*%%[^%s"\'`)|;\\]*()' }, { 'strftime', 'date', '%f[%w]date%s%+()[^%s"\'`)|;%%]*%%[^%s"\'`)|;\\]*()' }, { 'strftime', 'date=format', 'date=format[%-local]*:["\']?()[^"\']+()' },
  { 'strftime', 'os.date', 'os%.date%(%s*["\']()[^"\']+()["\']' }, { 'strftime', 'dateformat', '^%s*dateformat%s+()%S*%%%S+()' }, { 'strftime', 'strftime', 'strftime%([^"\']-["\']()[^"\']*%%[^"\']+()["\']' },
}

-- where a % often stands for something else
local not_dates = {
  'statusline', 'winbar', 'tabline', 'errorformat', 'grepformat', 'pretty', 'printf', 'sprintf', 'titlestring', 'rulerformat', 'log-format', 'log_format', 'logformat',
}
-- where one part is enough because the line says it's about time
local about_time = { 'strftime', 'strptime', 'os.date', 'put_time', 'timeformat', 'time_format', 'datefmt', 'dateformat', 'date_format', 'parse_from_str' }

local function has_parts(list)
  local has, count = {}, 0
  for _, part in ipairs(list) do
    local name = part.made_of and (part.made_of:find('%%Y') and 'year' or part.made_of:find('%%y') and 'month' or 'minute') or part.name
    if name and not has[name] and not name:find('^percent') and name ~= 'newline' and name ~= 'tab' and name ~= 'fill' then
      has[name], count = true, count + 1
    end
  end
  has.month = has.month or has.month_name or has.month_th
  has.day = has.day or has.day_th
  has.hour = has.hour or has.hour12 or has.hour24 or has.hour11
  return has, count
end

-- whether a text is a format and nothing else. letters stand on their own there, or in runs of the same letter
---@param loose? boolean one part is enough
local function only_format(text, family, loose)
  local list, long = dates().read(text, family), loose or family == 'php' or family == 'go'
  local has, count = has_parts(list)
  for n, part in ipairs(list) do
    long = long or part.name ~= nil and #part.source > 1
    if not part.name and part.source == part.text then
      local plain = part.text:gsub('[年月日时時分秒号號년월일시분초]', '')
      local between = part.text:find('^[Tt]$') and n > 1 and list[n + 1] ~= nil
      if plain:find('[^%-/.:,_%s()]') and not between then
        return false
      end
    elseif part.name and #part.source == 1 and family ~= 'php' and family ~= 'go' then
      local before, after = list[n - 1], list[n + 1]
      if before and before.name and #before.source == 1 or after and after.name and not (n == 1 and #after.source > 1) then
        return false
      end
    end
  end
  local pair = has.year and has.month or has.month and has.day or has.hour and has.minute or has.minute and has.second
  return long and pair and count > 1 or loose and count > 0 or false
end

---@param family string
---@param sure? boolean whether the program really reads it like that
---@return whatis.Answer?
local function explain(text, family, ctx, sure)
  local utc = ctx.utc
  local bang = family == 'strftime' and text:find('^!') and util.language(ctx) == 'lua'
  if bang then
    text, utc = text:sub(2), true
  end
  local careful = #text <= 200 and dates().careful(text, family)
  if careful and family == 'dotnet' and (text:find('\\') or text:find("'[:.]'")) then
    careful = nil -- a TimeSpan, hh goes to 23 there
  end
  if #text > 200 or careful and not sure then
    return
  end
  local gives = dates().write(text, family, ctx.now, utc)
  local rows = { { 'gives', (gives:gsub('\n', '\\n'):gsub('\t', '\\t')) } }
  if careful then
    rows[2] = { 'careful', careful }
  end
  if bang then
    rows[#rows + 1] = { '!', 'in utc' }
  end
  vim.list_extend(rows, dates().rows(text, family, ctx.now, utc))
  local name = family == 'java' and by_language[util.language(ctx)] == 'moment' and 'date-fns, luxon, angular' or names[family]
  return { title = 'date format (' .. name .. ')', short = 'like ' .. rows[1][2], rows = rows }
end

-- which one it is if nothing around it says so
local function guess(text)
  if text:find('%%') then
    return text:find('%%i') and 'mysql' or 'strftime'
  elseif text:find('2006') and text:find('0?[12]') or text:find('15:04') or text:find('3:04') then
    return 'go'
  elseif text:find('HH24') or text:find('%f[%a]MI%f[%A]') or text:find('MON') then
    return 'sql'
  elseif text:find('YYYY') then
    return text:find('dd') and not text:find('ddd') and not text:find('DD') and 'java' or 'moment'
  elseif text:find('DD?/M') or text:find('MM?[/.-]DD?') or text:find('Do') or text:find('dddd') and not text:find('tt') then
    return 'moment'
  elseif text:find('tt') or text:find('fff') then
    return 'dotnet'
  elseif text:find('%a%a') then
    return 'java'
  end
  return 'php'
end

-- several rules can find the same one
local function add(found, s, e, answer)
  for _, hit in ipairs(found) do
    if s <= hit.e and e >= hit.s then
      return
    end
  end
  found[#found + 1] = answer and { s = s, e = e, answer = answer } or nil
end

-- the text a function gets for sure
local function in_calls(ctx, found)
  for _, rule in ipairs(called) do
    local init = ctx.lower:find(rule[2], 1, true) and 1 or nil
    while init do
      local _, last, s, e = ctx.lower:find(rule[3], init)
      if s then
        local text = ctx.line:sub(s, e - 1)
        local family = rule[1] ---@type string?
        if family == 'sql' and not text:find('%u%u') or family == 'mysql' and not text:find('%%') then
          family = 'java' -- spark and hive
        elseif family == 'php' and util.language(ctx) ~= 'php' and not only_format(text, 'php') then
          family = nil
        elseif family == 'java' and rule[2] == 'date' and not text:find('yy') and not text:find('MM') and not text:find('mm') then
          family = only_format(text, 'php') and 'php' or nil -- django and twig
        end
        local _, count = has_parts(family and not text:find('%$[%a{]') and dates().read(text, family) or {})
        local word = family and family ~= 'strftime' and text:find('^%l%l%l+$') and not text:find('^(%l)%1+$')
        if count > 0 and not word and (family ~= 'php' or text:find('[^%a]') or text:find('%u')) then
          add(found, s, e - 1, explain(text, family, ctx, true))
        end
      end
      init = last and last + 1
    end
  end
end

local function in_strings(ctx, found)
  local language = util.language(ctx)
  local family = by_language[language]
  local said = util.has(ctx, about_time)
  for _, string in ipairs(util.strings(ctx.line)) do
    local s, text = string.s, ctx.line:sub(string.s, string.e)
    local before = ctx.lower:sub(1, s - 2)
    if text:find('%%[-_0^#:EO]*%a') then
      -- {:%H:%M} and {now:%Y-%m-%d}
      local from, inside = text:match('{[^{}]*:()(%%[^{}]+)}')
      s, text = from and s + from - 1 or s, inside or text
      -- printf and others have their own meaning for most letters
      local has = {}
      for letter in text:gmatch('%%[-_0^#:EO]*(%a)') do
        has[letter] = true
      end
      local month = has.m or has.b or has.B
      local pair = (has.Y or has.y) and month or month and (has.d or has.e) or (has.H or has.I) and has.M or has.M and has.S or has.F and has.T
      pair = pair and not text:find('%%%x%d') and not text:find('%%%d%x') and not text:find('%%I64')
      local one = said and (month or has.Y or has.y or has.H or has.I or has.M or has.T or has.F or has.D or has.j or text:find('^%%%p?%a$'))
      local numbers = text:find('%%[%d.]+[df]') and language ~= 'rust'
      if (pair or one) and not numbers and not util.has(ctx, not_dates) then
        add(found, s, s + #text - 1, explain(text, 'strftime', ctx, true))
      end
    elseif #text > 1 and #text < 80 and not text:find('%$[%a{]') and (text:find('%a%A') or text:find('^%l*y%l*M+%l+$')) then
      local is, sure = family, false
      if family == 'moment' then
        is = (text:find('yy') or text:find('%f[%a]dd?%f[%A]')) and not text:find('[YD]') and 'java' or 'moment'
        sure = is == 'moment' and before:find('%.format%(%s*$') ~= nil or before:find('moment%([^"\']+,%s*$') ~= nil or before:find('dayjs%([^"\']+,%s*$') ~= nil
      elseif family == 'dotnet' then
        sure = before:find('%.tostring%(%s*$') ~= nil and not text:find('%d')
      elseif not family and util.has(ctx, { 'arrow', 'pendulum' }) then
        is = 'moment'
      end
      for from, inside, to in (family == 'dotnet' and text or ''):gmatch('{[^{}:]*:()([yMdHhms][^{}]*)()}') do
        if only_format(inside, 'dotnet') then
          add(found, s + from - 1, s + to - 2, explain(inside, 'dotnet', ctx, true))
        end
      end
      if is and only_format(text, is, sure) then
        add(found, s, s + #text - 1, explain(text, is, ctx, sure))
      end
    end
  end
end

-- without quotes, in settings
local function in_settings(ctx, found)
  if by_language[util.language(ctx)] ~= 'java' then
    return
  end
  local family = ctx.line:find('%%') and 'strftime' or 'java'
  local s, text = ctx.line:match('[:=]%s*()([%a%%][%w%%\'%-/.:,_ ]*)$')
  if s and only_format(text, family) and (family == 'strftime' or text:find('yyyy')) then
    add(found, s, s + #text - 1, explain(text, family, ctx, false))
  end
end

local find, words = util.all_at_once(function(ctx)
  local line, found = ctx.line, {}
  if not line:find('%%%p?%a') and not line:find('[yYMdDHhms][yYMdDHhms]') and not line:find('2006') and not line:find(':04')
    and not (ctx.lower:find('date', 1, true) or ctx.lower:find('format', 1, true) or ctx.asked) then
    return found
  end
  in_calls(ctx, found)
  if ctx.asked and #found == 0 then
    local family = guess(line)
    if only_format(line, family) or family == 'strftime' and line:find('^[%%%a%s%p]+$') and select(2, has_parts(dates().read(line, family))) > 0 and #line < 60 then
      return { { s = 1, e = #line, answer = explain(line, family, ctx, true) } }
    end
  end
  in_strings(ctx, found)
  in_settings(ctx, found)
  return found
end)

-- go writes them as a certain moment, so they look like a date
local layout = {
  name = 'date format',
  rank = 0,
  find = function(line, init, ctx)
    if not line:find('2006') and not line:find(':04') then
      return
    elseif ctx.asked and init == 1 and #line < 60 and only_format(line, 'go') and not dates().careful(line, 'go') then
      return 1, #line
    elseif util.language(ctx) ~= 'go' and not util.has(ctx, { 'format', 'layout' }) then
      return
    end
    for _, string in ipairs(util.strings(line)) do
      local text = line:sub(string.s, string.e)
      if string.s >= init and (text:find('2006') or text:find('%d:04')) and only_format(text, 'go') then
        return string.s, string.e
      end
    end
  end,
  explain = function(text, ctx)
    return explain(text, 'go', ctx, true)
  end,
}

---@type whatis.Kind[]
return { layout, { name = 'date format', find = find, explain = words } }
