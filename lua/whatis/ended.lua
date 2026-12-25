-- which program of a command line ended it, and what its exit code means. whatis.plugin.zsh and whatis.nu ask for that
local exits = require('whatis.exits')

local M = {}

local function set(text)
  local all = {}
  for word in text:gmatch('%S+') do
    all[word] = true
  end
  return all
end

-- cuts a line into commands with the operator in front of each, and those into words without quotes
---@return { op: string, words: string[] }[]
local function split(line)
  local list, words, word, op, i = {}, {}, nil, ';', 1
  local function more(text)
    word = (word or '') .. text
  end
  local function finish(next_op)
    words[#words + 1] = word
    list[#list + 1] = { op = op, words = words }
    words, word, op = {}, nil, next_op
  end
  -- what comes after the first line of <<EOF is text
  if line:find('<<%-?%s*["\'\\]?[%a_]') and not line:find('<<<') then
    line = line:match('^[^\n]*')
  end
  while i <= #line do
    local c, two = line:sub(i, i), line:sub(i, i + 1)
    local _, e
    if c == '\\' then
      more(two == '\\\n' and '' or line:sub(i + 1, i + 1))
      i = i + 1
    elseif c == "'" then
      e = line:find("'", i + 1, true) or #line + 1
      more(line:sub(i + 1, e - 1))
      i = e
    elseif c == '"' then
      e = i + 1
      while e <= #line and line:sub(e, e) ~= '"' do
        e = e + (line:sub(e, e) == '\\' and 2 or 1)
      end
      more((line:sub(i + 1, e - 1):gsub('\\(["\\$`])', '%1')))
      i = e
    elseif c == '`' then
      e = line:find('`', i + 1, true) or #line
      more(line:sub(i, e))
      i = e
    elseif two == '$(' or two == '${' or two == '<(' or two == '>(' then
      _, e = line:find(two:sub(2) == '(' and '^%b()' or '^%b{}', i + 1)
      e = e or #line
      more(line:sub(i, e))
      i = e
    elseif c == '\n' or c == ';' then
      finish(';')
    elseif two == '&&' or two == '||' then
      finish(two)
      i = i + 1
    elseif c == '|' then
      finish('|')
      i = two == '|&' and i + 1 or i
    elseif c == '&' and line:sub(i + 1, i + 1) ~= '>' and line:sub(i - 1, i - 1) ~= '>' then
      finish(';')
    elseif c == ' ' or c == '\t' or (c == '(' or c == ')') and not word then
      words[#words + 1], word = word, nil
    elseif c == ')' and i == #line then
      -- the end of (cd a && make)
      words[#words + 1], word = word, nil
    else
      more(c)
    end
    i = i + 1
  end
  finish(';')
  return list
end

-- what can stand in front of a command
local openers = set('if then else elif do while until ! { noglob nocorrect command builtin exec - time')
local closers = set('done fi } esac end')

-- programs that run another one: options that have a value in the next word, how many words come before the command,
-- and the word that has to be there, like run in docker run
local runs = {
  sudo = { with = '-u -g -h -p -C -D -R -r -t -T -U --user --group --host --prompt --chdir' },
  doas = { with = '-u -C' },
  env = { with = '-u -C -P --unset --chdir' },
  nohup = {}, setsid = {}, unbuffer = {}, caffeinate = { with = '-t -w' },
  time = { with = '-f -o' }, gtime = { with = '-f -o' },
  nice = { with = '-n' }, ionice = { with = '-c -n' }, stdbuf = { with = '-i -o -e' },
  strace = { with = '-e -o -p -s -u -P -a -b -E -I -O -S -X' }, ltrace = { with = '-e -o -p -s -u -l -n' },
  timeout = { with = '-k -s --kill-after --signal', before = 1 }, gtimeout = { with = '-k -s --kill-after --signal', before = 1 },
  flock = { with = '-w -E --timeout --conflict-exit-code', before = 1 },
  watch = { with = '-n --interval' },
  ssh = { with = '-p -i -l -o -F -J -L -R -D -b -c -e -I -m -O -Q -S -W -w -B -E', before = 1, line = true },
  npx = { with = '-p --package' }, bunx = { with = '-p --package' }, pnpx = {}, uvx = { with = '--from --with --python -p' }, pipx = { with = '--spec --python', words = 'run' },
  pnpm = { words = 'exec dlx', maybe = true, with = '-C --dir --filter -F' }, yarn = { words = 'exec dlx run', maybe = true, with = '--cwd' }, bun = { words = 'x run', maybe = true, with = '--cwd' }, npm = { words = 'exec x', with = '--prefix -w' },
  uv = { words = 'run', with = '-p --python --with --extra --group --env-file --directory --project --package' },
  poetry = { words = 'run', with = '-C -P --directory --project' }, pipenv = { words = 'run' }, pdm = { words = 'run' }, hatch = { words = 'run' }, rye = { words = 'run' }, pixi = { words = 'run' }, conda = { words = 'run', with = '-n -p --name --prefix' },
  bundle = { words = 'exec' },
  mise = { words = 'exec x', with = '-C --cd', rest = true }, ['nix-shell'] = {},
  docker = { words = 'run exec', container = true, before = 1 }, podman = { words = 'run exec', container = true, before = 1 },
  kubectl = { words = 'exec run', rest = true },
  python = { words = '-m' },
  sh = { shell = true }, bash = { shell = true }, zsh = { shell = true }, dash = { shell = true }, ksh = { shell = true }, fish = { shell = true },
}
-- options of docker run and docker exec that don't have a value
local alone = set('-i -t -d -it -ti -itd -dit -P --rm --init --privileged --read-only --interactive --tty --detach --publish-all --no-healthcheck --oom-kill-disable --quiet -q')

local ran

-- the command behind a program that runs others, as a list of words or as a line
local function inside(name, words, i)
  local how = runs[name]
  local with, starts = set(how.with or ''), how.words and set(how.words)
  local before = how.before or 0
  i = i + 1
  while i <= #words do
    local word = words[i]
    if how.shell then
      if word:find('^%-%-?%a*c$') then
        return nil, words[i + 1]
      elseif not word:find('^[-+]') then
        return
      end
    elseif starts and starts[word] then
      starts = nil
    elseif word == '--' then
      i = i + 1
      break
    elseif word:find('^%-') then
      if not word:find('=') and (with[word] or how.container and not starts and not alone[word]) then
        i = i + 1
      end
    elseif word:find('^[%a_][%w_]*=') and name ~= 'docker' and name ~= 'podman' then
      -- env A=1 make
    elseif starts and not how.maybe then
      return
    elseif how.rest then
      -- the command only comes behind --
    elseif before > 0 then
      before = before - 1
    else
      break
    end
    i = i + 1
  end
  if starts and not how.maybe or i > #words then
    return
  end
  local rest = { unpack(words, i) }
  if how.line then
    return nil, table.concat(rest, ' ')
  end
  rest[1] = rest[1]:gsub('(.)@[%w.^~-]+$', '%1') -- npx eslint@9
  return rest
end

-- what one command means with a code
---@param words string[]
---@param n integer
---@return string? name
---@return string? words
local function meaning(words, n, depth)
  local i = 1
  while words[i] and (openers[words[i]] or words[i]:find('^[%a_][%w_]*%+?=')) do
    i = i + 1
  end
  if not words[i] or depth > 5 then
    return
  end
  local name = exits.bare(words[i]:match('[^/]*$'):lower())
  local own = exits.meaning(name, n)
  for _, more in ipairs(exits.longer[name] or {}) do -- cargo nextest
    local longer = name .. ' ' .. more
    if (table.concat(words, ' ', i + 1) .. ' '):find(more .. ' ', 1, true) == 1 and exits.meaning(longer, n) then
      return longer, exits.meaning(longer, n)
    end
  end
  local how = runs[name] or name:find('^python') and runs.python
  if how then
    local list, line = inside(runs[name] and name or 'python', words, i)
    local inner, said
    if list then
      inner, said = meaning(list, n, depth + 1)
    elseif line then
      inner, said = ran(line, n, depth + 1)
    end
    -- 126 and 127 of docker are about the command in it
    if said and not (own and n > 123 and n < 128) then
      return inner, said
    end
    if list and own and n < 124 and name ~= 'xargs' then
      return -- it's from the other program, and nothing is known about that
    end
  end
  return own and name or nil, own
end

function ran(line, n, depth)
  local list = split(line)
  local last = #list
  while list[last] and (not list[last].words[1] or closers[list[last].words[1]]) do
    last = last - 1
  end
  -- in a && b || c && d it was c or d. of a pipe it's the last one, or with pipefail also one before
  local name, words, count = nil, nil, 0
  while list[last] do
    local n1, w1 = meaning(list[last].words, n, depth)
    while list[last].op == '|' and list[last - 1] do
      last = last - 1
      if not w1 and n > 2 then
        n1, w1 = meaning(list[last].words, n, depth)
      end
    end
    if w1 and w1 ~= words then
      name, words, count = n1, w1, count + 1
    end
    if list[last].op ~= '&&' then
      break
    end
    last = last - 1
  end
  if count == 1 then
    return name, words
  end
end

-- what the exit code of a whole line means, and for which program in it
---@param line string
---@param n integer
---@return string? words
---@return string? name nil if every program means the same with it
function M.explain(line, n)
  local name, words = ran(line, n, 0)
  if words then
    return words, name
  end
  local general, sure = exits.common(n)
  return sure and general or nil
end

return M
