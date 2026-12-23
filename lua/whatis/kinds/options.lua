-- vim's options where they get set: set fo-=cro, vim.opt.completeopt = { 'menu' }, let &stl = '%f' and vim: ts=2 et
local util = require('whatis.util')

local options ---@type table
local function get(name)
  options = options or require('whatis.options')
  return options.get(name)
end

---@class whatis.Setting
---@field option whatis.Option
---@field op string
---@field value? string
---@field parts? whatis.Parts from a lua table
---@field name { s: integer, e: integer }
---@field at? { s: integer, e: integer } where the value is, with its quotes
---@field chain? boolean one of several + and - after each other

local sets = { se = true, set = true, setl = true, setlocal = true, setg = true, setglobal = true }

---@param ctx whatis.Context
local function is_vim(ctx, language)
  local name = ctx.path:match('[^/\\]*$'):lower()
  return language == 'vim' or name:find('vimrc') ~= nil or name == '.exrc'
end

-- one option in the arguments of :set, like fo-=cro, nowrap and nu!
---@param line string
---@param i integer
---@param last integer
---@return whatis.Setting?
---@return integer next
local function one(line, i, last)
  local word = line:match('^t_%w%w', i) or line:match('^%l+', i)
  local option = word and get(word)
  local op = ''
  if word and not option then
    local start, rest = word:match('^(no)(%l+)$')
    if not start then
      start, rest = word:match('^(inv)(%l+)$')
    end
    option = rest and get(rest)
    op = start == 'no' and 'no' or '!'
    option = option and option.sort == 'on' and option or nil
  end
  local e = word and i + #word - 1 or i
  local sign, s = line:match('^%s*([-+^]?=)()', e + 1)
  if not sign then
    sign, s = line:match('^(:)()', e + 1)
  end
  local value, at
  if word and sign and s - 1 <= last then
    local j = s
    while j <= last and not line:find('^[%s|]', j) and not line:find('^<%u?%l?[rRa]%l?>', j) do
      j = j + (line:sub(j, j) == '\\' and 2 or 1)
    end
    j = math.min(j, last + 1)
    value = line:sub(s, j - 1):gsub('\\+([%s|"])', '%1'):gsub('\\\\', '\\')
    at = j > s and { s = s, e = j - 1 } or nil
    op = sign == ':' and '=' or sign
    if not option then
      return nil, j
    end
    return { option = option, op = op, value = value, name = { s = i, e = e }, at = at }, j
  end
  local after = line:match('^[!?<]', e + 1) or line:match('^&%l*', e + 1) or ''
  if after ~= '' then
    op = after
  end
  local next = e + 1 + #after
  if not option or next <= last and not line:find('^[%s|"\'%)%]<]', next) then
    return nil, line:find('[%s|]', next) or #line + 1
  end
  return { option = option, op = op, name = { s = i, e = e } }, next
end

-- everything after :set, up to a | or a comment
---@return whatis.Setting[] list
---@return boolean all whether vim knows all of them
---@return integer last where the last one ends
local function arguments(line, i, last)
  local list, all, e = {}, true, i
  while true do
    i = line:match('^%s*()', i)
    if i > last or line:find('^[|"]', i) or line:find('^<%u?%l?[rRa]%l?>', i) then
      return list, all, e
    end
    local setting, next = one(line, i, last)
    if setting then
      list[#list + 1] = setting
      e = setting.at and setting.at.e or next - 1
    else
      all = false
    end
    i = math.max(next, i + 1)
  end
end

---@return whatis.Answer
local function several(title, list, ...)
  local rows = { ... }
  for _, setting in ipairs(list) do
    rows[#rows + 1] = options.row(setting.option, setting.op, setting.value)
  end
  return { title = title, rows = rows }
end

-- vim: set ts=2 et: at the start or end of any file
---@return whatis.Found?
local function modeline(line)
  local s, i = line:match('%f[^%s%z]()[vV]im?[<=>]?%d*:()')
  if not s then
    s, i = line:match('%s()ex:()')
  end
  if not s or s > 1 and not line:find('^%s', s - 1) then
    return
  end
  local list, last = {}, i
  local first = line:match('^%s*set?%s+()', i)
  if first then
    local colon = first
    while colon <= #line and line:sub(colon, colon) ~= ':' do
      colon = colon + (line:sub(colon, colon) == '\\' and 2 or 1)
    end
    local all
    list, all, last = arguments(line, first, math.min(colon - 1, #line))
    if not all then
      return
    end
  else
    while true do
      i = line:match('^[%s:]*()', i)
      local e = (line:find('[%s:]', i) or #line + 1) - 1
      local setting = i <= #line and one(line:sub(1, e), i, e) or nil
      if not setting then
        local rest = line:sub(i)
        if rest ~= '' and not rest:find('^[^%w%s]+%s*$') then
          return
        end
        break
      end
      list[#list + 1], last, i = setting, e, e + 1
    end
  end
  if #list == 0 or #list == 1 and not first and not list[1].value and list[1].op ~= 'no' then
    return
  end
  return { s = s, e = last, answer = several('vim modeline', list, { 'for', 'vim, which uses these settings for this file' }) }
end

-- a string in lua, or in vim with quotes
---@return string? text
---@return integer? e
local function quoted(line, i, vim_file)
  local quote = line:sub(i, i)
  if quote == '"' or quote == "'" then
    local e = i + 1
    while e <= #line and line:sub(e, e) ~= quote do
      e = e + (line:sub(e, e) == '\\' and not (vim_file and quote == "'") and 2 or 1)
    end
    if e > #line then
      return
    end
    local text = line:sub(i + 1, e - 1)
    if not (vim_file and quote == "'") then
      text = text:gsub('\\([\\"\'])', '%1'):gsub('\\t', '\t')
    end
    return text, e
  end
  local open = line:match('^%[=*%[', i)
  local close = open and not vim_file and open:gsub('%[', ']')
  local s, e = line:find(close or '\0', i, true)
  if close and s then
    return line:sub(i + #open, s - 1), e
  end
end

-- { 'c', 'r', o = true, tab = '» ' }
---@return whatis.Parts? parts
---@return integer? e
local function items(line, i)
  local parts, list = {}, {}
  i = i + 1
  while true do
    i = line:match('^[%s,;]*()', i)
    if line:sub(i, i) == '}' then
      parts.pairs = #list > 0 and list or nil
      return parts, i
    end
    local key, after = line:match('^([%a_][%w_]*)%s*=%s*()', i)
    if not key then
      key, after = line:match('^%[%s*["\']([^"\']+)["\']%s*%]%s*=%s*()', i)
    end
    i = after or i
    local text, e = quoted(line, i)
    if not text then
      text = line:match('^%-?[%d.]+', i) or line:match('^true%f[^%w]', i) or line:match('^false%f[^%w]', i)
      e = text and i + #text - 1
    end
    if not text then
      return
    end
    if key and text == 'true' then
      parts[#parts + 1], parts.keyed = key, true
    elseif key then
      list[#list + 1] = { key, text }
    else
      parts[#parts + 1] = text
    end
    i = e + 1
  end
end

-- the value in front of which an = or a ( is
---@return whatis.Setting? with only value, parts and at
local function value_at(line, i, option, vim_file)
  i = line:match('^%s*()', i)
  local text, e = quoted(line, i, vim_file)
  if text then
    return { value = text, at = { s = i, e = e } }
  elseif line:sub(i, i) == '{' and not vim_file then
    local parts, last = items(line, i)
    if parts then
      return { value = table.concat(parts, option.sort == 'flags' and '' or ','), parts = parts, at = { s = i, e = last } }
    end
    return
  end
  local word = line:match('^%-?%d+%f[^%w.]', i) or line:match('^true%f[^%w]', i) or line:match('^false%f[^%w]', i)
  if word then
    return { value = word, at = { s = i, e = i + #word - 1 } }
  end
end

-- the values after an = in lua and vim: one, a chain like vim.opt.fo - 'o' + 'j', or strings with something else around them
---@return whatis.Setting[]
local function values(line, i, name, option, op, vim_file)
  local list = {}
  local function add(setting, how)
    if setting then
      setting.option, setting.op, setting.name = option, how, name
      list[#list + 1] = setting
      return setting.at.e + 1
    end
  end
  local after = line:match('^%s*[%w_.]*%.' .. line:sub(name.s, name.e) .. '%s*()[-+^.]', i) or vim_file and line:match('^%s*&' .. line:sub(name.s, name.e) .. '%s*()%.', i)
  while after do
    local sign, next = line:match('^%s*([-+^])%s*()', after)
    if not sign then
      sign, next = line:match('^%s*(%.%.?)%s*()', after)
    end
    after = next and add(value_at(line, next, option, vim_file), sign:find('%.') and '+=' or sign)
  end
  for _, setting in ipairs(list) do
    setting.chain = #list > 1 and not vim_file
  end
  if #list == 0 then
    local e = add(value_at(line, i, option, vim_file), op)
    if e and line:find('^%s*%.%.?%s*%S', e) then -- only the start of a longer text
      list[1].value, list[1].parts = option.sort == 'bar' and list[1].value or nil, nil
    end
  end
  if #list == 0 and option.sort ~= 'on' then
    local comment = line:find(vim_file and '%s"%s' or '%s%-%-', i) or #line + 1
    for _, string in ipairs(util.strings(line)) do
      local text = line:sub(string.s, string.e)
      if string.s > i and string.e < comment and option.words[text] then
        list[#list + 1] = { option = option, op = op, value = text, name = name, at = { s = string.s - 1, e = string.e + 1 } }
      end
    end
  end
  if #list == 0 then
    list[1] = { option = option, op = '', name = name }
  end
  return list
end

-- words that mean something else in most tables, so they only count after vim.opt
local general = {}
for word in ([[aleph autocomplete background backup binary bomb busy cdpath channel clipboard columns comments compatible complete confirm debug
define dictionary diff digraph directory display emoji encoding filetype follow helpfile hidden highlight history icon include key
lines linespace lisp list magic modified modifiable more mouse number paragraphs paste path prompt readonly remap report ruler
scroll scrollback secure selection sections shell spell suffixes syntax tabline tags term terse timeout title toolbar transparency
verbose warn window wrap write statusline winbar]]):gmatch('%S+') do
  general[word] = true
end

local scopes = { opt = true, o = true, opt_local = true, opt_global = true, bo = true, wo = true, go = true }

---@param add fun(setting: whatis.Setting)
local function in_lua(line, add, lua_file)
  -- vim.opt.x = 1, opt.x:append('a') and vim.bo[buf].x == 'b'
  local i = 1
  while true do
    local s, e, name = line:find('%.(%l+)', i)
    if not s then
      break
    end
    i = e + 1
    local before = line:sub(1, s - 1):gsub('%b[]$', '')
    local scope = before:match('[%w_]+$')
    local option = scope and (scopes[scope] and (lua_file or before:find('vim%.[%w_]+$')) or lua_file and not general[name] and #name > 6 and not before:find('[%w_]%.[%w_]+$')) and get(name)
    if option and not line:find('^[%w_(]', i) then
      local at = { s = s + 1, e = e }
      local how, next = line:match('^%s*(:%l+)%s*%(?()', i)
      if how == ':append' or how == ':remove' or how == ':prepend' then
        for _, setting in ipairs(values(line, next, at, option, how)) do
          add(setting)
        end
      else
        next = line:match('^%s*[=~]?=()', i)
        local list = next and values(line, next, at, option, '=') or { { option = option, op = '', name = at } }
        for _, setting in ipairs(list) do
          add(setting)
        end
        i = list[#list].at and math.max(i, list[#list].at.e + 1) or i
      end
    end
  end
  -- vim.api.nvim_set_option_value('x', 1, {}) and nvim_buf_set_option(buf, 'x', 1)
  for start in line:gmatch('nvim_%l*_?set_option[_%l]*%s*%(()') do
    local s, name, next = line:match('^[^"\']-["\']()(%l+)["\']%s*,()', start)
    local option = name and get(name)
    if option then
      for _, setting in ipairs(values(line, next, { s = s, e = s + #name - 1 }, option, '=')) do
        add(setting)
      end
    end
  end
  -- { signcolumn = 'yes' }
  if lua_file then
    for before, s, name, next in line:gmatch('([{,%s]?)()(%l+)%s*=%s*()') do
      local option = (before ~= '' or s == 1) and #name > 6 and not general[name] and not line:find('^=', next) and get(name)
      option = option and (name ~= 'foldopen' and name ~= 'foldclose' or option.words[(line:match('^["\'](%l+)', next))]) and option or nil -- also a part of fillchars
      if option then
        for _, setting in ipairs(values(line, next, { s = s, e = s + #name - 1 }, option, '=')) do
          add(setting)
        end
      end
    end
  end
end

-- let &x = 'a', let &l:x .= 'b' and setwinvar(win, '&x', 'c')
local function in_let(line, add)
  for start, op, next in line:gmatch('%f[%w]let%s+&[lg]?:?()[%w_]+%s*([-+.]?%.?=)()') do
    local name = line:match('^[%w_]+', start)
    local option = get(name)
    if option then
      for _, setting in ipairs(values(line, next, { s = start, e = start + #name - 1 }, option, op:find('%.') and '+=' or op, true)) do
        add(setting)
      end
    end
  end
  for s, name, next in line:gmatch('["\']&()(%l+)["\']%s*,()') do
    local option = get(name)
    if option then
      for _, setting in ipairs(values(line, next, { s = s, e = s + #name - 1 }, option, '=', true)) do
        add(setting)
      end
    end
  end
end

-- which option a line of a longer lua table is about, or - 'o' in the line after vim.opt.fo = vim.opt.fo
---@param ctx whatis.Context
---@return whatis.Option?
local function around(ctx)
  local lines = ctx.lines()
  for at, line in ipairs(lines) do
    if line == ctx.line then
      for i = at - 1, math.max(at - 60, 1), -1 do
        local name = lines[i]:match('([%l]+)%s*=%s*{%s*$') or lines[i]:match('([%l]+)%s*=%s*{%s*%-%-') or lines[i]:match('([%l]+)%s*:%l+%s*%(?%s*{') or lines[i]:match('%.(%l+)%s*=%s*[%w_.]+%.%l+%s*$') or lines[i]:match('%.(%l+)%s*=%s*$')
        if name or lines[i]:find('^%s*[%]})]') then
          return name and get(name)
        end
      end
      return
    end
  end
end

local names ---@type table<string, boolean>? what lines of a longer table can start with
local function known(word)
  if not names then
    names = {}
    for _, name in ipairs({ 'listchars', 'fillchars', 'completeopt', 'diffopt', 'sessionoptions', 'viewoptions', 'wildmode', 'foldopen', 'jumpoptions', 'switchbuf', 'backspace', 'clipboard', 'nrformats' }) do
      for item in pairs(get(name).words) do
        names[item:gsub(':#$', '')] = true
      end
    end
  end
  return names[word]
end

---@param add fun(setting: whatis.Setting)
local function in_table(ctx, add)
  local line = ctx.line
  local s, name, next = line:match('^%s*()(%l+)%s*=%s*()["\']')
  if not name then
    s, name, next = line:match('^%s*%[["\']()(%l+)["\']%]%s*=%s*()["\']')
  end
  local quote, word = line:match('^%s*()["\'](%l[%l_-]*)')
  local sign, letter = line:match('^%s*([-+^])%s*()["\']')
  if name and known(name) then
    local option = around(ctx)
    local text, e = quoted(line, next)
    if option and option.sort == 'chars' and e and option.words[name] then
      add({ option = option, op = '=', value = '', parts = { pairs = { { name, text } } }, name = { s = s, e = s + #name - 1 }, at = { s = s, e = e } })
    end
  elseif quote and known(word) then
    local option = around(ctx)
    while option and quote do
      local text, e = quoted(line, quote)
      if not e or not text or not option.words[text] and not option.words[text:gsub(':.*', ':#')] then
        break
      end
      add({ option = option, op = '=', value = text, name = { s = quote, e = e }, at = { s = quote, e = e } })
      quote = line:match('^%s*,%s*()["\']', e + 1)
    end
  elseif sign then
    local option = around(ctx)
    local text, e = quoted(line, letter)
    if option and e then
      add({ option = option, op = sign, value = text, name = { s = letter, e = e }, at = { s = letter, e = e }, chain = true })
    end
  end
end

-- where a :set is, and where the command ends
---@return fun(): integer?, integer?, integer?
local function commands(line, vim_file, lua_file, typed)
  local i = 1
  local mapping = line:find('^%s*"?%s*autocmd') or line:find('^%s*"?%s*au!?%s') or line:find('autocmd%s')
  return function()
    while true do
      local s, e, word = line:find('%f[%w](%l+)%s+', i)
      if not s then
        return
      end
      i = e + 1
      if sets[word] then
        local before = line:sub(1, s - 1)
        local colon = before:find(':%s*$') ~= nil
        local start = before:find('^%s*$') or before:find('^%s*"%s*$') or before:find('|%s*$') or before:find('<[Cc][Mm][Dd]>$') or before:find('silent!?%s+$') or before:find('windo%s+$') or before:find('bufdo%s+$') or mapping
        local quote = before:find('["\'%[]%s*$')
        if colon and (vim_file or lua_file or not before:find('%w:%s*$')) or start and (vim_file or lua_file or typed) or quote and (lua_file or line:find('vim%.cmd') or line:find('execute') or line:find('nvim_')) then
          -- it ends where the string around it does
          local open = before:match('.*(["\'])[^"\']*$')
          local last = open and not (vim_file and before:find('^%s*"[^"]*$')) and line:find(open, e + 1, true)
          last = last or line:find(']]', e + 1, true) or line:find('`', e + 1, true)
          return s, e + 1, last and last - 1 or #line
        end
      end
    end
  end
end

local find, explain = util.all_at_once(function(ctx)
  local line, found, taken = ctx.line, {}, {}
  local language = util.language(ctx)
  local vim_file, lua_file = is_vim(ctx, language), language == 'lua'
  local typed = ctx.typed or ctx.asked

  local mode = (line:find('[vV]im?[<=>%d]*:') or line:find('%sex:')) and get('ts') and modeline(line)
  if mode then
    return { mode }
  end
  local vim_line = vim_file or lua_file or typed
  if not vim_line and not line:find('vim%.%l+[.%[]') and not line:find(':set') and not line:find('nvim_%l*_?set_option') and not line:find('%%f:%%l:') then
    return found
  end
  get('ts')

  -- where file types can set it again later
  local again = not line:find('%f[%w]au%f[%W]') and not line:find('autocmd') and not line:find('setl') and not line:find('_local') and not line:find('%.bo%f[%W]') and not ctx.path:find('ftplugin')
  local function put(s, e, answer)
    if not taken[s] then
      found[#found + 1], taken[s] = { s = s, e = e, answer = answer }, true
    end
  end
  ---@param setting whatis.Setting
  local function add(setting)
    local answer, told = options.explain(setting.option, setting.op, setting.value, setting.parts, { lua = lua_file, chain = setting.chain, again = again })
    if setting.at and told then
      answer.rank = 0
      put(setting.at.s, setting.at.e, answer)
    end
    if not (setting.at and setting.at.s == setting.name.s) then
      -- in a config, K on the name is for the help and the language server
      put(setting.name.s, setting.name.e, vim.tbl_extend('force', answer, { rank = vim_line and not typed and 2 or 1 }))
    end
  end

  -- typed text gets one answer for all of it
  if typed then
    local whole ---@type whatis.Setting[]
    local all, s, last = true, line:match('^:?()'), #line
    for start, first, e in commands(line, true, false, true) do
      if not whole and line:sub(1, start - 1):find('^%s*:?%s*$') then
        whole, all, last = arguments(line, first, e)
        s = 1
      end
    end
    if not whole and line:find('^:?%l+%s*[-+^]?=%S') then
      whole, all, last = arguments(line, s, #line)
      if whole[1] and whole[1].option.short == line:match('^:?(%l+)') and #whole == 1 then -- fo=tcq could be anything, ts=2 too
        local _, told = options.explain(whole[1].option, whole[1].op, whole[1].value, nil, {})
        all = told and whole[1].option.sort ~= ''
      end
    end
    if whole and all and #whole > 0 then
      local answer = #whole > 1 and several('vim options', whole) or options.explain(whole[1].option, whole[1].op, whole[1].value, nil, { again = again })
      answer.rank = 0
      put(1, line:find('^%s*$', last + 1) and #line or last, answer)
      return found
    end
    local option = not whole and options.guess(line)
    if option then
      local answer, told = options.explain(option, '=', line, nil, {})
      if told then
        answer.rank = 1
        return { { s = 1, e = #line, answer = answer } }
      end
    end
  end

  for _, first, last in commands(line, vim_file, lua_file, typed) do
    local list, all = arguments(line, first, last)
    if all or vim_file and not line:find('^%s*"') then
      for _, setting in ipairs(list) do
        add(setting)
      end
    end
  end
  local settings = {}
  if not vim_file or line:find('vim%.%l+[.%[]') then
    in_lua(line, function(setting) settings[#settings + 1] = setting end, lua_file or typed)
  end
  -- opt.wrap = false can be from another program written in lua
  if #settings > 0 and not typed and not line:find('vim') then
    local about_vim = ctx.path:find('vim') ~= nil
    for _, other in ipairs(about_vim and {} or ctx.lines()) do
      about_vim = about_vim or other:find('%f[%w]vim[.%[]') ~= nil
    end
    settings = about_vim and settings or {}
  end
  if line:find('&%l') then
    in_let(line, function(setting) settings[#settings + 1] = setting end)
  end
  local whole = typed and #settings > 0 and settings[#settings].at and (line:find('^%s*[%w_.]+%s*[=:]') or line:find('^%s*let%s+&')) and line:find('^[%s)}%]]*$', settings[#settings].at.e + 1)
  if whole then
    local answer, told ---@type whatis.Answer, boolean
    for i, setting in ipairs(settings) do
      local new, good = options.explain(setting.option, setting.op, setting.value, setting.parts, { lua = true, chain = setting.chain and i == #settings, again = again and i == #settings })
      if i == 1 then
        answer, told = new, good
      elseif setting.option ~= settings[1].option then
        told = false
      else
        vim.list_extend(answer.rows, new.rows, 2)
      end
    end
    if told then
      answer.rank = 0
      return { { s = 1, e = #line, answer = answer } }
    end
  end
  for _, setting in ipairs(settings) do
    add(setting)
  end
  if lua_file and #found == 0 then
    in_table(ctx, add)
  end
  if #found == 0 and line:find('%%f:%%l:') then
    for _, string in ipairs(util.strings(line)) do
      local text = line:sub(string.s, string.e)
      if text:find('%%f:%%l:') then
        local answer = options.explain(get('errorformat'), '=', text, nil, { lua = true })
        put(string.s, string.e, answer)
      end
    end
  end
  return found
end)

return { { name = 'option', rank = 1, find = find, explain = explain } }
