-- what kubectl whatis does: kubectl's own commands with notes, and everything that's wrong in a cluster
local cluster = require('whatis.cluster')
local util = require('whatis.util')
local whatis = require('whatis')

local M = {}

local here = { path = '', ft = 'kubectl' }

-- commands of kubectl that print something. the ones that need the terminal for themselves don't get notes
local prints, needs = {}, {}
for word in ([[
  annotate api-resources api-versions apply auth autoscale certificate cluster-info config cordon create delete describe diff drain events explain expose get
  kustomize label logs patch replace rollout scale set taint top uncordon version wait
]]):gmatch('%S+') do
  prints[word] = true
end
for word in ('alpha attach completion cp debug edit exec kuberc options plugin port-forward proxy run __complete __completeNoDesc'):gmatch('%S+') do
  needs[word] = true
end

-- flags that have their value in the next word
local valued = {}
for flag in ([[
  -n --namespace --context --kubeconfig --cluster --user --as --as-group --as-uid --token --server -s --request-timeout --cache-dir
  --certificate-authority --client-certificate --client-key --tls-server-name -v --profile --profile-output --username --password
  -l --selector --field-selector
]]):gmatch('%S+') do
  valued[flag] = true
end

---@param args string[]
---@return string[] words what isn't a flag
---@return string[] flags
local function split(args)
  local words, flags, i = {}, {}, 1
  while i <= #args do
    if args[i]:find('^%-') then
      flags[#flags + 1] = args[i]
      if valued[args[i]] and args[i + 1] then
        i = i + 1
        flags[#flags + 1] = args[i]
      end
    else
      words[#words + 1] = args[i]
    end
    i = i + 1
  end
  return words, flags
end

-- what somebody has to know about a line of kubectl. a few things are in every pod or in many lines, and are fine
local function note(line)
  if not (line:find('^%s*TokenExpirationSeconds:') or line:find('SIGCHLD', 1, true)) then
    return whatis.notes(line, here)
  end
end

-- runs a program and hands over each line it prints. returns its exit code and what it complained about
---@param command string[]
---@param each? fun(line: string): boolean? without it, the program gets the terminal for itself
local function stream(command, each)
  local program = rawget(_G, 'outside')
  if program then
    return program.lines(command, each)
  end
  local uv = vim.uv
  local out, err = each and uv.new_pipe() or nil, each and uv.new_pipe() or nil
  local rest, complaints, code = '', {}, nil
  local queue, open = {}, each and 2 or 0
  local handle = uv.spawn(command[1], { args = { unpack(command, 2) }, stdio = { 0, out or 1, err or 2 } }, function(exit)
    code = exit
  end)
  if not handle then
    return nil
  end
  if each and out and err then
    out:read_start(function(_, part)
      queue[#queue + 1] = part
      open = part and open or open - 1
    end)
    err:read_start(function(_, part)
      complaints[#complaints + 1] = part
      open = part and open or open - 1
      io.stderr:write(part or '')
    end)
  end
  repeat
    vim.wait(1000, function()
      return #queue > 0 or code ~= nil and open == 0
    end, 5)
    while each and #queue > 0 do
      rest = rest .. table.remove(queue, 1)
      for line in rest:gmatch('[^\n]*\n') do
        if each(line) == false then
          handle:kill()
          return code or 0, table.concat(complaints)
        end
      end
      rest = rest:match('[^\n]*$')
    end
  until code ~= nil and open == 0
  if each and rest ~= '' then
    each(rest)
  end
  return code, table.concat(complaints)
end

local function run(command)
  local ok, out = pcall(function()
    return vim.system(command, { text = true }):wait()
  end)
  return ok and out or { stdout = '', stderr = '' }
end

---@param say { bold: (fun(text: string): string), dim: (fun(text: string): string), terminal: boolean }
local function columns(say)
  local size = say.terminal and io.popen('{ stty size </dev/tty; } 2>/dev/null')
  local width = size and size:read('*a'):match('%d+ (%d+)')
  if size then
    size:close()
  end
  return tonumber(width) or math.huge
end

-- long lines go on in the next row, a little further in
local function wrap(text, indent, width)
  local rows, row = {}, indent
  for word in text:gmatch('%S+') do
    if row:find('%S') and vim.api.nvim_strwidth(row .. word) >= width then
      rows[#rows + 1], row = row, indent .. '  '
    end
    row = row .. (row:find('%S') and ' ' or '') .. word
  end
  rows[#rows + 1] = row
  return table.concat(rows, '\n')
end

local function no_kubectl()
  io.stderr:write("kubectl isn't there, or not in your $PATH\n")
  os.exit(127)
end

-- kubectl get pods, with a note behind every line that has something to explain
local function noted(args, say)
  local width = columns(say)
  local code, complaints = stream({ 'kubectl', unpack(args) }, function(line)
    local text, ending = line:match('^(.-)(\r?\n?)$')
    local words = note((text:gsub('\27%[[%d;:]*m', ' ')))
    if words then
      local size = vim.api.nvim_strwidth(text)
      -- long lines go on in the next row, so their note gets one of its own
      local long = size + vim.api.nvim_strwidth(words) + 2 > width and size > width / 2
      text = text .. (long and '\n' .. say.dim(wrap(words, text:match('^%s*') .. '  ', width)) or '  ' .. say.dim(words))
    end
    local ok = io.stdout:write(text, ending)
    io.stdout:flush()
    return ok ~= nil
  end)
  if not code then
    no_kubectl()
  end
  for line in (complaints or ''):gmatch('[^\r\n]+') do
    local words = note(line)
    if words then
      io.stderr:write(say.dim('  ' .. words), '\n')
    end
  end
  os.exit(code)
end

-- how messages get shorter. they often say the same several times, and the end is what counts
local function clip(message, max)
  local start = math.floor(max / 4)
  return #message > max and message:sub(1, start):gsub('%S*$', '') .. '… ' .. message:sub(#message - (max - start)):gsub('^%S*%s', '') or message
end

-- the last lines of a log, without the ones that only say where in the code it was
local function ending(log, count)
  local all, best = {}, {}
  for line in log:gmatch('[^\r\n]*%S[^\r\n]*') do
    line = line:gsub('\27%[[%d;:]*m', ''):gsub('\t', '  '):gsub('%s+$', '')
    all[#all + 1] = line
    if not (line:find('^%s+at ') or line:find('^%s*[%]})]+[,;]?$') or line:find('^%s*%.%.%. %d+ more') or line:find('%.go:%d+ %+0x') or line:find('^%s*[%w_./*()-]+%(.*%)$')
      or line:find('^goroutine %d') or line:find('^exit status %d') or line:find('^Node%.js v%d')) then
      best[#best + 1] = line
    end
  end
  best = best[1] and best or all
  return { unpack(best, math.max(#best - count + 1, 1)) }
end

-- whether a program writes that somebody stopped it, which says nothing about why
local function says_goodbye(line)
  line = line:lower()
  for _, word in ipairs({ 'sigterm', 'sigquit', 'signal', 'shut', 'stopping', 'stopped', 'terminat', 'graceful', 'exit' }) do
    if line:find(word, 1, true) then
      return true
    end
  end
end

-- the names kubectl has for the kinds of things that get looked at, and for those that make pods
local kinds = {}
for kind, names in pairs({
  Pod = 'pod pods po', Deployment = 'deployment deployments deploy', ReplicaSet = 'replicaset replicasets rs', StatefulSet = 'statefulset statefulsets sts', DaemonSet = 'daemonset daemonsets ds', Job = 'job jobs',
  CronJob = 'cronjob cronjobs cj', Service = 'service services svc', Ingress = 'ingress ingresses ing', PersistentVolumeClaim = 'persistentvolumeclaim persistentvolumeclaims pvc',
  HorizontalPodAutoscaler = 'horizontalpodautoscaler horizontalpodautoscalers hpa', Node = 'node nodes no',
}) do
  for name in names:gmatch('%S+') do
    kinds[name] = kind
  end
end

local plurals = {
  { 'Pod', 'pod' }, { 'Deployment', 'deployment' }, { 'StatefulSet', 'statefulset' }, { 'DaemonSet', 'daemonset' }, { 'Job', 'job' }, { 'Service', 'service' }, { 'Ingress', 'ingress', 'ingresses' },
  { 'PersistentVolumeClaim', 'claim' }, { 'HorizontalPodAutoscaler', 'autoscaler' }, { 'Node', 'node' },
}

-- what kubectl get says about some kinds of things. some clusters don't know all of them
---@param kinds string[]
---@param flags string[]
local function get(kinds, flags)
  local out = run(vim.list_extend({ 'kubectl', 'get', table.concat(kinds, ','), '-o', 'json' }, flags))
  if not out.code then
    no_kubectl()
  end
  local unknown = out.stderr:match('resource type "([^"]+)"')
  local fewer = unknown and vim.tbl_filter(function(kind)
    return kind ~= unknown and kind:match('^[^.]+') ~= unknown
  end, kinds)
  if fewer and #fewer < #kinds and #fewer > 0 then
    return get(fewer, flags)
  end
  local ok, list = pcall(vim.json.decode, out.stdout)
  return ok and type(list) == 'table' and list.items or nil, out
end

-- what's wrong in a namespace or in the whole cluster
local function wrong(args, say)
  local words, flags = split(args)
  local everywhere, rest, i = false, {}, 1
  local space ---@type string?
  local chosen ---@type string?
  while i <= #flags do
    local flag = flags[i]
    if flag == '-A' or flag:find('^%-%-all%-namespaces') then
      everywhere = true
    elseif flag == '-n' or flag == '--namespace' then
      i = i + 1
      space = flags[i]
    elseif flag:find('^%-n.') or flag:find('^%-%-namespace=') then
      space = flag:gsub('^%-n=?', ''):gsub('^%-%-namespace=', '')
    elseif flag == '-l' or flag == '--selector' then
      i = i + 1
      chosen = flags[i]
    elseif flag:find('^%-l.') or flag:find('^%-%-selector=') then
      chosen = flag:gsub('^%-l=?', ''):gsub('^%-%-selector=', '')
    else
      rest[#rest + 1] = flag
    end
    i = i + 1
  end

  local which = { 'pods', 'persistentvolumeclaims', 'services', 'deployments.apps', 'statefulsets.apps', 'daemonsets.apps', 'jobs.batch', 'horizontalpodautoscalers.autoscaling', 'ingresses.networking.k8s.io' }
  local others = vim.list_extend({ 'events', 'nodes' }, everywhere and { 'namespaces', 'apiservices.apiregistration.k8s.io' } or {})
  local where = vim.list_extend(everywhere and { '-A' } or space and { '-n', space } or {}, rest)
  local items, out = get(chosen and which or vim.list_extend(which, others), vim.list_extend(chosen and { '-l', chosen } or {}, where))
  if not items then
    io.stderr:write(out.stderr)
    local about = note((out.stderr:gsub('\n.*', '')))
    io.stderr:write(about and say.dim('  ' .. about) .. '\n' or '')
    os.exit(out.code ~= 0 and out.code or 1)
  elseif chosen then -- events and nodes don't have the labels of what they are about
    vim.list_extend(items, (get({ 'events' }, where)) or {})
  end

  -- wrong api-0, wrong pod api-0, wrong pod/api-0 or wrong pods
  local first, second = (words[1] or ''):match('^(.-)/(.+)$')
  local kind = kinds[(first or words[1] or ''):lower():match('^[^.]*')]
  local name = second or words[kind and 2 or #words]
  local found, looked = cluster(items, os.time(), (kind or name) and { kind = kind, name = name } or nil)
  local wide, logs = columns(say), 0
  local width = math.min(wide, 160)
  for n, problem in ipairs(found) do
    local name = (everywhere and problem.space and problem.space .. '/' or '') .. problem.name
    io.stdout:write(n > 1 and '\n' or '', problem.what, ' ', say.bold(name), '  ', say.bad(problem.status), '\n')
    for _, line in ipairs(problem.says) do
      io.stdout:write(wrap(line, '  ', wide), '\n')
    end
    if problem.message then
      io.stdout:write(say.dim(wrap(clip(problem.message, width * 2 - 10), '  ', wide)), '\n')
    end
    if problem.log and logs < 10 then
      logs = logs + 1
      local command = vim.list_extend({ 'kubectl', 'logs', problem.log.pod, '--tail=50', '-n', problem.space }, rest)
      if problem.log.container then
        vim.list_extend(command, { '-c', problem.log.container })
      end
      command[#command + 1] = problem.log.before and '--previous' or nil
      local log = run(command).stdout or ''
      local last = ending(log:find('^unable to retrieve container logs') and '' or log, 4)
      for _, line in ipairs(problem.log.stopped and { unpack(last) } or {}) do
        last = says_goodbye(line) and {} or last
      end
      for j, line in ipairs(last) do
        local about = note(line)
        io.stdout:write(j == 1 and '  the end of its log:\n' or '', '    ', say.dim(util.clip(line, math.max(width - 6, 60))), '\n', about and wrap(about, '      ', wide) .. '\n' or '')
      end
    end
    if problem.next then
      io.stdout:write('  ', say.dim(('kubectl %s%s'):format(problem.next, (everywhere or space) and problem.space and ' -n ' .. problem.space or '')), '\n')
    end
    io.stdout:flush()
  end

  local counts = {}
  for _, kind in ipairs(plurals) do
    local count = looked[kind[1]]
    counts[#counts + 1] = count and ('%d %s'):format(count, count == 1 and kind[2] or kind[3] or kind[2] .. 's') or nil
  end
  local all = table.concat(counts, ', ')
  if not (kind or name) then
    looked.Node = nil -- these are always there
  end
  local empty = not next(looked)
  local place = everywhere and 'the cluster' or space and 'the namespace ' .. space or 'this namespace'
  if empty and space and run({ 'kubectl', 'get', 'namespace', space, unpack(rest) }).stderr:find('NotFound', 1, true) then
    io.stdout:write(#found > 0 and '\n' or '', ("there's no namespace with the name %s\n"):format(space))
    os.exit(1)
  elseif empty then
    local more = (name and ' with the name ' .. name or kind and ' of this kind' or '') .. (chosen and ' with these labels' or '')
    io.stdout:write(#found > 0 and '\n' or '', ("there's nothing%s in %s\n"):format(more, place))
  elseif #found == 0 then
    io.stdout:write(('nothing i know of is wrong %s%s '):format(name and 'with ' .. name .. ' ' or '', 'in ' .. place), say.dim('(' .. all .. ')'), '\n')
  elseif say.terminal then
    io.stdout:write('\n', say.dim('looked at ' .. all), '\n')
  end
  local hidden = {}
  for what in out.stderr:gmatch('cannot list resource "([^"]+)"') do
    hidden[#hidden + 1] = what
  end
  io.stdout:flush()
  io.stderr:write(hidden[1] and say.dim("you may not look at these here, so they aren't checked: " .. table.concat(hidden, ', ')) .. '\n' or '')
  os.exit((#found > 0 or empty and name) and 1 or 0)
end

-- the same completion as kubectl's own, because everything goes there anyway
function M.complete(args)
  return stream({ 'kubectl', '__complete', unpack(args) }) or no_kubectl()
end

local usage = [[
kubectl whatis wrong              looks for everything that's wrong, and says why. -A for all namespaces
kubectl whatis wrong deploy web   the same for one thing and what belongs to it
kubectl whatis get pods           what kubectl get pods prints, with a note behind each problem.
                                  the same for describe, logs, events, top and all others
kubectl whatis CrashLoopBackOff   explains one word, number or message
]]

---@param args string[]
---@param explain fun(text: string, file: { path: string, ft: string })
---@param say { bold: (fun(text: string): string), dim: (fun(text: string): string), terminal: boolean }
function M.main(args, explain, say)
  whatis.setup({ inline = {
    'capabilities', 'cron', 'dns answer', 'duration', 'error code', 'error name', 'exit code', 'http status', 'kubernetes', 'mode', 'signal', 'size', 'support', 'unix time', 'version', 'windows',
  } })
  local words = split(args)
  local first = words[1]
  if first == 'wrong' then
    for i, word in ipairs(args) do
      if word == 'wrong' then
        table.remove(args, i)
        break
      end
    end
    wrong(args, say)
  elseif prints[first] then
    noted(args, say)
  elseif needs[first] then
    os.exit(stream({ 'kubectl', unpack(args) }) or no_kubectl())
  elseif first and not (args[1] == '-h' or args[1] == '--help' or first == 'help') then
    local text = table.concat(args, ' ')
    explain(text:find('^%d+m$') and 'cpu: ' .. text or text, here) -- alone, 250m could be a size too
  else
    io.stdout:write(usage)
  end
end

return M
