-- finds everything that's wrong in what kubectl get -o json returned
local data = require('whatis.kubernetes')
local time = require('whatis.time')
local util = require('whatis.util')
local whatis = require('whatis')

---@class whatis.Problem
---@field what string like pod
---@field name string
---@field space? string its namespace
---@field status string
---@field says string[] what it means
---@field message? string what kubernetes says about it
---@field log? { pod: string, container?: string, stopped?: boolean, before?: boolean } where the program's own words are, whether kubernetes stopped it, and whether it runs again since then
---@field next? string the arguments for kubectl that show more
---@field pods? table[] all pods with this problem

-- what the names mean, without the hints
local terms = {}
for _, list in ipairs({ data.trouble, data.status, data.volumes }) do
  for name, text in list:gmatch('%??(%S+) ([^\n]+)') do
    terms[name] = terms[name] or text:match('^(.-) | ') or text
  end
end

local function note(line)
  return whatis.notes(line, { path = '', ft = 'kubectl' })
end

-- null in json isn't nil, so these also say whether there's something
local function object(value)
  return type(value) == 'table' and value or {}
end
local function text(value)
  return type(value) == 'string' and value ~= '' and value or nil
end

local function seconds(stamp)
  local y, m, d, h, min, s = tostring(stamp):match('^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)')
  return y and time.utc(tonumber(y), tonumber(m), tonumber(d), tonumber(h), tonumber(min), tonumber(s))
end

local function condition(item, kind)
  for _, one in ipairs(object(object(item.status).conditions)) do
    if one.type == kind then
      return one
    end
  end
  return {}
end

local function owner(item)
  return object(object(item.metadata.ownerReferences)[1])
end

local function labels(item)
  return object(item.metadata.labels)
end

-- the pods of all versions of a deployment have its name in front of a hash
local function deployment(pod)
  local hash, name = labels(pod)['pod-template-hash'], owner(pod).name
  return hash and owner(pod).kind == 'ReplicaSet' and name:sub(-#hash - 1) == '-' .. hash and name:sub(1, -#hash - 2) or nil
end

local function fits(selector, given)
  for key, value in pairs(selector) do
    if given[key] ~= value then
      return false
    end
  end
  return true
end

-- the services an ingress sends people to
local function backends(ingress)
  local spec = object(ingress.spec)
  local list = { object(spec.defaultBackend).service }
  for _, rule in ipairs(object(spec.rules)) do
    for _, path in ipairs(object(object(rule.http).paths)) do
      list[#list + 1] = object(object(path.backend).service)
    end
  end
  return list
end

-- the service that a helper of k3s makes reachable from outside
local function made_for(item)
  local name = labels(item)['svccontroller.k3s.cattle.io/svcname']
  return name and ('%s/%s'):format(labels(item)['svccontroller.k3s.cattle.io/svcnamespace'], name) or nil
end

local function uses(pod, claim)
  for _, volume in ipairs(object(object(pod.spec).volumes)) do
    local name = object(volume.persistentVolumeClaim).claimName or volume.ephemeral and pod.metadata.name .. '-' .. volume.name
    if name == claim.metadata.name and claim.metadata.namespace == pod.metadata.namespace then
      return true
    end
  end
end

-- the ports of the node that a pod takes for itself
local function host_ports(pod)
  local ports = {}
  for _, group in ipairs({ 'initContainers', 'containers' }) do
    for _, container in ipairs(object(object(pod.spec)[group])) do
      for _, port in ipairs(object(container.ports)) do
        if (tonumber(port.hostPort) or 0) > 0 then
          ports[('%d%s'):format(port.hostPort, port.protocol or 'TCP')] = port.hostPort
        end
      end
    end
  end
  return ports
end

-- whether one name is probably a mistake for the other, like cart and carts
local function near(a, b)
  if #a < 3 or #b < 3 then
    return false
  elseif vim.startswith(a, b) or vim.startswith(b, a) then
    return true
  end
  local row = {}
  for j = 0, #b do
    row[j] = j
  end
  for i = 1, #a do -- how many letters have to change
    local before = row[0]
    row[0] = i
    for j = 1, #b do
      local cost = before + (a:byte(i) == b:byte(j) and 0 or 1)
      before, row[j] = row[j], math.min(cost, row[j] + 1, row[j - 1] + 1)
    end
  end
  return row[#b] <= (#b > 5 and 2 or 1)
end

local function because(family, message)
  for _, one in ipairs(data.why[family]) do
    if message:find(one[1]) then
      return one[2]
    end
  end
end

---@param items table[]
---@param now integer
---@param want? { kind?: string, name?: string } only this, and what belongs to it
---@return whatis.Problem[]
---@return table<string, integer> looked how many of each kind there are
return function(items, now, want)
  local by = setmetatable({}, { __index = function() return {} end })
  local looked, events = {}, {}
  for _, item in ipairs(items) do
    local kind = item.kind
    if kind == 'Event' then
      local about = object(item.involvedObject)
      local at = seconds(object(item.series).lastObservedTime) or seconds(item.lastTimestamp) or seconds(item.eventTime) or seconds(item.metadata.creationTimestamp) or 0
      local key = ('%s/%s/%s'):format(about.kind, text(about.namespace) or '', about.name)
      events[key] = events[key] or {}
      table.insert(events[key], { at = at, bad = item.type == 'Warning', about = about, reason = text(item.reason) or '', message = text(item.message) or '' })
      now = math.max(now, at) -- the clock of the cluster can be ahead of this one
    else
      looked[kind] = (looked[kind] or 0) + 1
      by[kind] = rawget(by, kind) or {}
      table.insert(by[kind], item)
    end
  end
  for _, list in pairs(events) do
    table.sort(list, function(a, b)
      return a.at > b.at
    end)
  end

  local chosen = {} ---@type table<table, boolean>
  local asked ---@type fun(kind: string?, name: string?): boolean
  if want then
    local function each(kind, test)
      for _, item in ipairs(by[kind]) do
        chosen[item] = chosen[item] or test(item) or nil
      end
    end
    -- the pods of a deployment and the jobs of a cronjob have its name too
    local function pick(test)
      asked = function(kind, name)
        return name ~= nil and (not want.kind or kind == want.kind) and test(name)
      end
      for kind in vim.spairs(looked) do
        each(kind, function(item)
          local from = owner(item)
          return asked(kind, item.metadata.name) or asked(from.kind, from.name) or kind == 'Pod' and asked('Deployment', deployment(item))
        end)
      end
    end
    pick(function(name)
      return not want.name or name == want.name
    end)
    if want.name and not next(chosen) then
      pick(function(name)
        return name:find(want.name, 1, true) ~= nil
      end)
    end
    if want.name then
      -- what an ingress sends to, the pods of services and jobs, and then what those pods need
      for _, ingress in ipairs(by.Ingress) do
        for _, backend in ipairs(chosen[ingress] and backends(ingress) or {}) do
          each('Service', function(service)
            return service.metadata.namespace == ingress.metadata.namespace and service.metadata.name == backend.name
          end)
        end
      end
      local function leads(service, pod)
        local selector, meta = object(object(service.spec).selector), service.metadata
        return next(selector) ~= nil and meta.namespace == pod.metadata.namespace and fits(selector, labels(pod)) or made_for(pod) == ('%s/%s'):format(meta.namespace, meta.name)
      end
      local ids = {}
      for item in pairs(chosen) do
        ids[item.metadata.uid or ''] = true
      end
      each('Pod', function(pod)
        local yes = ids[owner(pod).uid or false]
        for _, service in ipairs(yes and {} or by.Service) do
          yes = yes or chosen[service] and leads(service, pod)
        end
        return yes
      end)
      for _, pod in ipairs(vim.tbl_filter(function(pod) return chosen[pod] end, by.Pod)) do
        each('PersistentVolumeClaim', function(claim)
          return uses(pod, claim)
        end)
        each('Node', function(node)
          return node.metadata.name == object(pod.spec).nodeName
        end)
        each('Service', function(service)
          return leads(service, pod)
        end)
      end
    end
    for kind in pairs(looked) do
      local count = 0
      for _, item in ipairs(by[kind]) do
        count = count + (chosen[item] and 1 or 0)
      end
      looked[kind] = count > 0 and count or nil
    end
  end

  -- the newest thing that happened to something in the last hour. events don't last longer
  ---@param want string|table<string, boolean> its reason, or a pattern in its message
  local function event(item, want, pattern)
    for _, one in ipairs(events[('%s/%s/%s'):format(item.kind, text(item.metadata.namespace) or '', item.metadata.name)] or {}) do
      if now - one.at < 4000 and (want == 'Warning' and one.bad or one.reason == want) and (not pattern or one.message:find(pattern)) then
        return one
      end
    end
  end
  -- what it means, and the message itself if that has more to say
  local function meaning(one)
    if not one then
      return
    end
    local short = note(('  Warning  %s  1s  kubelet  %s'):format(one.reason, one.message))
    return short or one.message, short and one.message or nil
  end

  -- why a claim still has no volume
  local function stuck(claim)
    if object(claim.status).phase == 'Pending' then
      return meaning(event(claim, 'Warning') or event(claim, 'FailedBinding'))
    end
  end

  -- a pod that keeps failing goes back and forth between these
  local same = { ErrImagePull = 'ImagePullBackOff', Error = 'CrashLoopBackOff', Completed = 'CrashLoopBackOff', OOMKilled = 'CrashLoopBackOff', Running = 'CrashLoopBackOff' }
  local found, groups = {}, {}
  local lost = {} -- nodes that don't answer
  ---@param more? { message?: string, log?: table, next?: string }
  local function add(what, item, status, says, more)
    local meta = item.metadata
    -- the pods of a deployment mostly have the same problem
    local key = what == 'pod' and owner(item).uid and owner(item).uid .. (same[status] or status) or ('%s %s %s/%s'):format(what, status, text(meta.namespace) or '', meta.name)
    local group = groups[key]
    if not group then
      group = { pods = {} }
      groups[key], found[#found + 1] = group, group
    end
    table.insert(group.pods, item)
    local old = what == 'pod' and lost[object(item.spec).nodeName or '']
    local rank = (chosen[item] and 2 or 0) + (old and 0 or 1) -- what a node said before it stopped answering counts less
    if not group.name or rank > group.rank then
      group.message, group.log, group.next, group.old, group.rank = nil, nil, nil, old, rank
      for name, value in pairs(vim.tbl_extend('force', { what = what, name = meta.name, space = text(meta.namespace), status = status, says = says }, more or {})) do
        group[name] = value
      end
    end
  end

  for _, node in ipairs(by.Node) do
    local name = node.metadata.name
    local ready, more = condition(node, 'Ready'), { next = 'describe node ' .. name }
    if ready.status and ready.status ~= 'True' then
      lost[name] = true
      local since, pods = seconds(ready.lastTransitionTime), 0
      for _, pod in ipairs(by.Pod) do
        pods = pods + (object(pod.spec).nodeName == name and 1 or 0)
      end
      local on = pods > 0 and ', with ' .. time.plural(pods, 'pod') .. ' on it' or ''
      local age = now - (seconds(node.metadata.creationTimestamp) or 0)
      local new = age < 120 and ready.reason ~= 'NodeStatusUnknown' and ("it only joined the cluster %s, so give it a moment"):format(time.relative(now - age, now))
      add('node', node, 'NotReady', { terms[ready.reason] or terms.NodeNotReady, new or since and ('it has been like this for %s%s'):format(time.span(now - since), on) }, { message = text(ready.message), next = more.next })
    end
    for kind, term in vim.spairs({ DiskPressure = 'NodeHasDiskPressure', MemoryPressure = 'NodeHasInsufficientMemory', PIDPressure = 'NodeHasInsufficientPID' }) do
      if condition(node, kind).status == 'True' then
        add('node', node, kind, { terms[term] }, more)
      end
    end
    if object(node.spec).unschedulable == true then
      add('node', node, 'SchedulingDisabled', { terms.SchedulingDisabled }, { next = 'uncordon ' .. name })
    end
  end

  -- a job tries again and again, so its pods only count while nobody knows how it went.
  -- and if a later job of the same cronjob went well, nobody cares about the one before
  local jobs, newest = {}, {}
  for _, job in ipairs(by.Job) do
    local failed, done = condition(job, 'Failed'), condition(job, 'Complete')
    local over = failed.status == 'True' and failed or done.status == 'True' and done or nil
    local at = over and seconds(over.lastTransitionTime) or 0
    jobs[job.metadata.uid or job.metadata.name] = { job = job, over = over, failed = over == failed, at = at }
    local cronjob = owner(job).uid
    if over and cronjob then
      newest[cronjob] = math.max(newest[cronjob] or 0, at)
    end
  end

  local sets = {}
  for _, set in ipairs(by.StatefulSet) do
    sets[set.metadata.uid or set.metadata.name] = set
  end

  -- a probe that asks another port than the ones the container names is mostly a mistake
  local function odd_port(pod, name, probe)
    for _, container in ipairs(object(object(pod.spec).containers)) do
      local asks = object(container[probe .. 'Probe'])
      local port = object(asks.httpGet).port or object(asks.tcpSocket).port or object(asks.grpc).port
      local has = {}
      for _, one in ipairs(object(container.ports)) do
        has[#has + 1] = one.containerPort ~= port and ('%d'):format(one.containerPort) or nil
      end
      if container.name == name and type(port) == 'number' and has[1] and #has == #object(container.ports) then
        return ('the probe asks port %d, but the container only names %s'):format(port, table.concat(has, ', '))
      end
    end
  end

  -- who has the port of the node that this pod wants too
  local function taken(pod)
    local wants = host_ports(pod)
    for _, other in ipairs(by.Pod) do
      local phase = object(other.status).phase
      if other ~= pod and text(object(other.spec).nodeName) and phase ~= 'Succeeded' and phase ~= 'Failed' then
        for key, port in pairs(host_ports(other)) do
          if wants[key] then
            local same = deployment(pod) and deployment(other) == deployment(pod) and other.metadata.namespace == pod.metadata.namespace
            local name = (other.metadata.namespace == pod.metadata.namespace and '' or other.metadata.namespace .. '/') .. other.metadata.name
            local node = by.Node[2] and other.spec.nodeName or 'the node'
            return same and owner(other).uid == owner(pod).uid and ('each node can only have one pod of this deployment, because they all want port %d of it'):format(port)
              or same and ('port %d of %s still belongs to the older %s. with strategy.type: Recreate, that one ends first'):format(port, node, name)
              or ('port %d of %s belongs to %s'):format(port, node, name)
          end
        end
      end
    end
  end

  -- how a container ended, and when
  local function ended(pod, name, state)
    local code, reason = state.exitCode, text(state.reason)
    local at = seconds(state.finishedAt)
    local ago = at and at > 0 and time.relative(at, now) or nil
    local killed = event(pod, 'Killing', '[Cc]ontainer ' .. vim.pesc(name) .. ' failed %l+ probe')
    if killed and reason ~= 'OOMKilled' then
      local probe = killed.message:match('failed (%l+) probe')
      local unhealthy = event(pod, 'Unhealthy', '^' .. probe:gsub('^%l', string.upper) .. ' probe')
      local why = unhealthy and because('probe', unhealthy.message)
      local odd = odd_port(pod, name, probe)
      return ('kubernetes ended it itself, because its %s probe failed%s%s'):format(probe, why and ': ' .. why or '', odd and '. ' .. odd or ''), ago, unhealthy and unhealthy.message, true
    end
    local words = code and note(('      Exit Code:    %d'):format(code))
    if reason == 'OOMKilled' or reason and terms[reason] and reason ~= 'Error' and reason ~= 'Completed' then
      words = terms[reason]
    elseif code == 0 then
      local kind, probed = owner(pod).kind, false
      for _, container in ipairs(object(object(pod.spec).containers)) do
        probed = probed or container.name == name and (object(container.livenessProbe).periodSeconds or object(container.startupProbe).periodSeconds) ~= nil
      end
      kind = kind == 'ReplicaSet' and 'deployment' or kind and kind:lower() or 'pod with restartPolicy: Always'
      words = probed and "it ended without an error, maybe because a probe failed and kubernetes stopped it. kubectl describe pod shows that for an hour"
        or ("it ended without an error, but a %s is for programs that keep running. work that ends belongs into a job"):format(kind)
    end
    return code and ('exit code %d%s'):format(code, words and ': ' .. words or ''), ago
  end

  ---@return string? status
  ---@return string[]? says
  ---@return table? more
  local function look(pod)
    local status, spec, meta = object(pod.status), object(pod.spec), pod.metadata
    local job = jobs[owner(pod).uid or '']
    local age = now - (seconds(meta.creationTimestamp) or now)
    local gone = seconds(meta.deletionTimestamp)

    if gone then
      if now - gone < 60 or lost[spec.nodeName or ''] then
        return
      end
      local holds = text(object(meta.finalizers)[1])
      return 'Terminating', { ('it should have been gone %s ago, but %s'):format(time.span(now - gone), holds and ('the finalizer %s holds it'):format(holds) or "a container doesn't stop, or the node doesn't answer") }
    elseif status.phase == 'Succeeded' then
      return
    elseif text(status.reason) == 'Evicted' then
      local message = text(status.message)
      return 'Evicted', { message and note('  Warning  Evicted  1s  kubelet  ' .. message) or terms.Evicted }, { message = message }
    end

    -- the first container that has a problem, or that others wait for
    local always = {} -- init containers that keep running next to the others
    for _, one in ipairs(object(spec.initContainers)) do
      always[one.name] = one.restartPolicy == 'Always'
    end
    local bad, busy, slow, done, running
    local ready, all, count = 0, 0, 0
    for _, group in ipairs({ 'initContainerStatuses', 'containerStatuses' }) do
      for _, container in ipairs(object(status[group])) do
        local init = group == 'initContainerStatuses'
        local state = object(container.state)
        local waits, over = object(state.waiting), object(state.terminated)
        local one = { name = container.name, image = container.image, init = init, waits = text(waits.reason), over = over.exitCode and over, message = text(waits.message), last = object(object(container.lastState).terminated), count = container.restartCount or 0, at = seconds(object(state.running).startedAt) }
        count = count + 1
        if one.waits and one.waits ~= 'ContainerCreating' and one.waits ~= 'PodInitializing' or one.over and (one.over.exitCode ~= 0 or not init and spec.restartPolicy == 'Always') then
          bad = bad or one
        elseif init and one.at and not always[one.name] then
          busy = busy or one
        elseif not init then
          all, ready = all + 1, ready + (container.ready == true and 1 or 0)
          done = done or one.over and one
          running = running or one.at and one
          if one.at and container.ready ~= true then
            slow = slow or one
          end
        end
      end
    end
    local one = bad or busy or slow or done and running or nil
    local which = one and count > 1 and (one.init and 'init container ' or 'container ') .. one.name .. ': ' or ''
    local function log(name, stopped, before)
      return not lost[spec.nodeName or ''] and { pod = meta.name, container = count > 1 and name or nil, stopped = stopped, before = before } or nil
    end

    if job and job.over then -- the job says how it went
      job.pod = job.pod or bad and bad.over and { log = log(bad.name), says = ended(pod, bad.name, bad.over) }
    elseif bad and bad.waits then
      local reason, message = bad.waits, bad.message
      local shown = (bad.init and 'Init:' or '') .. reason
      if reason == 'CrashLoopBackOff' then
        local why, ago, more, stopped = ended(pod, bad.name, bad.last)
        return shown, { ('%sit keeps ending, %s so far%s'):format(which, time.plural(bad.count, 'time'), ago and ', the last time ' .. ago or ''), why }, { log = log(bad.name, stopped), message = more }
      elseif reason == 'ImagePullBackOff' or reason == 'ErrImagePull' then
        local pull = event(pod, 'Failed', 'Failed to pull image')
        local why = because('pull', (message or '') .. (pull and pull.message or ''))
        return shown, { ("%sthe image %s can't be pulled%s"):format(which, bad.image or '', why and ': ' .. why or '') }, { message = not why and (pull and pull.message or message) or nil }
      elseif message and (reason == 'RunContainerError' or reason == 'CreateContainerError') then
        local why = because('start', message)
        return shown, { which .. "it couldn't start" .. (why and ': ' .. why or '') }, { message = message }
      end
      return shown, { which .. (terms[reason] or message or 'nobody says why') }, { message = message }
    elseif bad then
      local why, ago, more, stopped = ended(pod, bad.name, bad.over)
      local before = bad.count > 0 and ', and ' .. time.plural(bad.count, 'time') .. ' before that' or ''
      return (bad.init and 'Init:' or '') .. (text(bad.over.reason) or 'Error'), { ('%sit ended%s%s'):format(which, ago and ' ' .. ago or '', before), why }, { log = log(bad.name, stopped), message = more }
    elseif status.phase == 'Failed' then
      local reason, message = text(status.reason) or 'Failed', text(status.message)
      return reason, { terms[reason] or message or terms.Failed }, { message = message }
    elseif busy and now - busy.at > 120 then
      return 'Init', { ('%sit has been running for %s, and the others only start when it has ended'):format(which, time.span(now - busy.at)) }, { log = log(busy.name) }
    elseif done and running and owner(pod).kind == 'Job' and now - (seconds(done.over.finishedAt) or now) > 300 then
      return 'NotReady', { ("container %s is done, but container %s still runs, so the job doesn't end"):format(done.name, running.name), 'helpers like this can be an init container with restartPolicy: Always, and then they stop with the others' }
    elseif status.phase == 'Pending' and not busy then
      local scheduled = condition(pod, 'PodScheduled')
      if scheduled.status == 'False' then
        local message, reason = text(scheduled.message), text(scheduled.reason)
        for _, claim in ipairs(message and message:find('unbound immediate PersistentVolumeClaims', 1, true) and by.PersistentVolumeClaim or {}) do
          if uses(pod, claim) and stuck(claim) then
            return -- the claim says why
          end
        end
        local says = { message and note(message) or terms[reason or ''] or message or terms.Unschedulable }
        says[2] = message and message:find('free ports', 1, true) and taken(pod) or nil
        local grows = event(pod, 'TriggeredScaleUp') or event(pod, 'NotTriggerScaleUp')
        says[#says + 1] = grows and terms[grows.reason] or nil
        says[#says + 1] = made_for(pod) and ('k3s makes it for the service %s, which has no address until it runs'):format(made_for(pod)) or nil
        return reason == 'SchedulingGated' and reason or 'Pending', says, { message = message and message:gsub('%.? preemption: .*', '') }
      end
      local short, message = meaning(event(pod, 'Warning'))
      if not short and not scheduled.status and not text(spec.nodeName) then -- the scheduler didn't say anything
        for _, claim in ipairs(by.PersistentVolumeClaim) do
          if uses(pod, claim) and object(claim.status).phase == 'Pending' then
            if stuck(claim) or age < 120 then
              return
            end
            return 'Pending', { ('it waits for the volume of its claim %s, for %s already'):format(claim.metadata.name, time.span(age)) }, { next = 'describe pvc ' .. claim.metadata.name }
          end
        end
        local name = text(spec.schedulerName)
        if age > 60 then
          return 'Pending', { name and name ~= 'default-scheduler' and ("it wants the scheduler %s, and that one hasn't taken it, so it isn't there or it's busy"):format(name) or "no scheduler has taken it yet, so kube-scheduler is off or busy" }
        end
        return
      end
      if short and age > 30 or age > 120 then
        return 'ContainerCreating', { short or ('it waits for its images, volumes or network, for %s already'):format(time.span(age)) }, { message = message }
      end
    elseif slow and now - slow.at > 30 then
      local short, message = meaning(event(pod, 'Unhealthy'))
      return ('%d/%d ready'):format(ready, all), { which .. (short or ("it started %s, but isn't ready, so services send nothing to it"):format(time.relative(slow.at, now))), odd_port(pod, slow.name, 'readiness') }, { message = message, log = log(slow.name) }
    elseif not slow and all == ready and condition(pod, 'Ready').reason == 'ReadinessGatesNotReady' and age > 120 then
      return 'not ready', { 'its containers are ready, but something outside of the pod has to agree too (readinessGates), and that is still missing' }, { message = text(condition(pod, 'Ready').message) }
    end

    -- it runs again, but why did it end?
    for _, container in ipairs(object(status.containerStatuses)) do
      local last = object(object(container.lastState).terminated)
      local at = seconds(last.finishedAt)
      if at and now - at < 3600 and (last.exitCode ~= 0 or last.reason == 'OOMKilled' or (container.restartCount or 0) > 2 or event(pod, 'Killing', 'failed %l+ probe')) then
        local why, ago, more, stopped = ended(pod, container.name, last)
        return 'Running', { ('%sit runs, but it was restarted %s, and %s so far'):format(count > 1 and 'container ' .. container.name .. ': ' or '', ago, time.plural(container.restartCount or 1, 'time')), why },
          { log = log(container.name, stopped, true), message = more }
      end
    end
  end

  for _, pod in ipairs(by.Pod) do
    local status, says, more = look(pod)
    if status then
      add('pod', pod, status, says, vim.tbl_extend('keep', more or {}, { next = 'describe pod ' .. pod.metadata.name }))
    end
  end

  for _, job in ipairs(by.Job) do
    local one = jobs[job.metadata.uid or job.metadata.name]
    if one.failed and one.at >= (newest[owner(job).uid or ''] or 0) then
      local reason, tries = terms[one.over.reason], tonumber(object(job.spec).backoffLimit)
      if one.over.reason == 'BackoffLimitExceeded' and tries then
        reason = tries == 0 and 'its pod failed, and backoffLimit: 0 means that it only gets one try'
          or ('its pods failed more often than backoffLimit allows, which is %s here'):format(time.plural(tries, 'time'))
      end
      add('job', job, 'Failed', { ('it gave up %s%s'):format(time.relative(one.at, now), reason and ': ' .. reason or ''), one.pod and one.pod.says or nil },
        { message = not reason and text(one.over.message) or nil, log = one.pod and one.pod.log, next = 'describe job ' .. job.metadata.name })
    end
  end

  for _, claim in ipairs(by.PersistentVolumeClaim) do
    local phase, more = object(claim.status).phase, { next = 'describe pvc ' .. claim.metadata.name }
    if phase == 'Lost' then
      add('claim', claim, 'Lost', { terms.ClaimLost }, more)
    elseif phase == 'Pending' then
      local short, message = stuck(claim)
      if short then
        local waiting = vim.tbl_filter(function(pod)
          return object(pod.status).phase == 'Pending' and uses(pod, claim)
        end, by.Pod)
        local who = waiting[2] and time.plural(#waiting, 'pod') .. ' wait for it' or waiting[1] and ('the pod %s waits for it'):format(waiting[1].metadata.name) or nil
        add('claim', claim, 'Pending', { short, who }, { message = message, next = more.next })
      end
    end
  end

  -- pods that nobody lets them make
  for _, kind in ipairs({ 'Deployment', 'StatefulSet', 'DaemonSet', 'Job' }) do
    for _, item in ipairs(by[kind]) do
      local failure = condition(item, 'ReplicaFailure')
      local one = failure.status == 'True' and { reason = 'FailedCreate', message = text(failure.message) or '' } or event(item, 'FailedCreate')
      if one then
        one.message = one.message:find('^Error creating: ') and one.message or 'Error creating: ' .. one.message
        local short, message = meaning(one)
        add(kind:lower(), item, 'FailedCreate', { short }, { message = message, next = ('describe %s %s'):format(kind:lower(), item.metadata.name) })
      end
    end
  end

  for _, scaler in ipairs(by.HorizontalPodAutoscaler) do
    for _, kind in ipairs({ 'AbleToScale', 'ScalingActive' }) do
      local one = condition(scaler, kind)
      if one.status == 'False' and one.reason ~= 'ScalingDisabled' then
        local message = text(one.message)
        local why = message and because('metrics', message)
        add('autoscaler', scaler, one.reason or kind, { why and "it can't see how much the pods use: " .. why or terms[one.reason] or message }, { message = message, next = 'describe hpa ' .. scaler.metadata.name })
        break
      end
    end
  end

  -- who gives out addresses for services depends on the cluster
  local function address(service)
    local meta, class = service.metadata, text(object(service.spec).loadBalancerClass)
    if class then
      return ('it wants one from the load balancer class %s, and nothing with that name gives it one'):format(class)
    end
    for _, node in ipairs(by.Node) do
      if (text(object(object(node.status).nodeInfo).kubeletVersion) or ''):find('+k3s', 1, true) then
        local seen, helper = false, false
        for _, pod in ipairs(by.Pod) do
          seen = seen or pod.metadata.namespace == 'kube-system'
        end
        for _, set in ipairs(by.DaemonSet) do
          helper = helper or made_for(set) == ('%s/%s'):format(meta.namespace, meta.name)
        end
        if seen and not helper then
          return "k3s's own load balancer (servicelb) seems to be off, and nothing else gives it one"
        end
        return ("in k3s, a pod with the name svclb-%s-… in kube-system gives it one. kubectl whatis wrong -A says why that doesn't work"):format(meta.name)
      elseif labels(node)['minikube.k8s.io/name'] then
        return 'in minikube it only gets one while minikube tunnel runs'
      elseif labels(node)['microk8s.io/cluster'] then
        return 'in microk8s the metallb addon gives them out'
      elseif (text(object(node.spec).providerID) or ''):find('^kind://') then
        return 'kind gives out none by itself. cloud-provider-kind does'
      end
    end
    if event(service, 'EnsuringLoadBalancer') then
      return "the cloud has started on it, but isn't done"
    end
    return "it looks like nothing here gives them out. clouds have a controller for that, and elsewhere something like metallb does it"
  end

  -- services that lead nowhere
  local services = {}
  for _, service in ipairs(by.Service) do
    local spec, meta = object(service.spec), service.metadata
    local selector = object(spec.selector)
    services[('%s/%s'):format(meta.namespace, meta.name)] = service
    if spec.type == 'LoadBalancer' and not object(object(object(service.status).loadBalancer).ingress)[1] and not object(spec.externalIPs)[1]
      and now - (seconds(meta.creationTimestamp) or now) > 120 then
      local warned = event(service, 'Warning')
      local told = warned and now - warned.at < 1200 -- newer ones get reported below
      for _, problem in ipairs(found) do -- and maybe the pod of k3s said it already
        told = told or problem.what == 'pod' and made_for(problem.pods[1]) == ('%s/%s'):format(meta.namespace, meta.name)
      end
      if not told then
        local short, message = meaning(warned)
        add('service', service, '<pending>', { 'it still has no address: ' .. (short or address(service)) }, { message = message, next = 'describe service ' .. meta.name })
      end
    end
    if next(selector) and (by.Pod[1] or by.Deployment[1]) then
      local pods, known = {}, false
      for _, pod in ipairs(by.Pod) do
        if pod.metadata.namespace == meta.namespace and object(pod.status).phase ~= 'Succeeded' and fits(selector, labels(pod)) then
          pods[#pods + 1] = pod
        end
      end
      for _, kind in ipairs({ 'Deployment', 'StatefulSet', 'DaemonSet' }) do -- one that's scaled to 0 is fine
        for _, item in ipairs(pods[1] and {} or by[kind]) do
          known = known or item.metadata.namespace == meta.namespace and fits(selector, object(object(object(object(item.spec).template).metadata).labels))
        end
      end
      if not pods[1] and not known then
        local words, close = {}, {}
        for key, value in vim.spairs(selector) do
          words[#words + 1] = key .. '=' .. value
        end
        for _, pod in ipairs(by.Pod) do -- pods where all labels but one fit
          local off, wanted = {}, pod.metadata.namespace == meta.namespace and selector or {}
          for key, value in pairs(wanted) do
            off[#off + 1] = labels(pod)[key] ~= value and key or nil
          end
          local has = #off == 1 and text(labels(pod)[off[1]])
          if has and (#words > 1 or near(has, selector[off[1]])) then
            has = off[1] .. '=' .. has
            close[has] = (close[has] or 0) + 1
          end
        end
        local best
        for label, count in vim.spairs(close) do
          best = (not best or count > close[best]) and label or best
        end
        add('service', service, 'no pods', {
          ('no pod has the labels it looks for (%s), so nobody answers'):format(table.concat(words, ',')),
          best and ('%s %s'):format(time.plural(close[best], 'pod'), (close[best] == 1 and 'has ' or 'have ') .. best) or nil,
        }, { next = 'get pods --show-labels' })
      end

      -- a port that no container has. they don't have to name their numbers, so for those all ports of the service have to be strange
      local names, numbers, right, wrong = {}, {}, false, nil
      local answers = spec.publishNotReadyAddresses == true or not pods[1]
      for _, pod in ipairs(pods) do
        answers = answers or condition(pod, 'Ready').status == 'True'
        for _, group in ipairs({ 'containers', 'initContainers' }) do
          for _, container in ipairs(object(object(pod.spec)[group])) do
            for _, port in ipairs(object(container.ports)) do
              names[port.name or ''], numbers[port.containerPort or 0] = true, true
            end
          end
        end
      end
      for _, port in ipairs(object(spec.ports)) do
        local target = text(port.targetPort) or tonumber(port.targetPort) or port.port
        if type(target) == 'string' and not names[target] then
          wrong = ("it sends to a port with the name %s, but no container of its pods has one with that name"):format(target)
          break
        elseif names[target] or numbers[target] then
          right = true
        else
          wrong = wrong or target
        end
      end
      if pods[1] and (type(wrong) == 'string' or wrong and not right and next(numbers)) then
        local has = {}
        for number in vim.spairs(numbers) do
          has[#has + 1] = ('%d'):format(number)
        end
        wrong = type(wrong) == 'string' and wrong or ('it sends to port %d, but the containers of its pods only name %s'):format(wrong, table.concat(has, ', '))
        add('service', service, 'wrong port', { wrong }, { next = 'describe service ' .. meta.name })
      end

      if not answers then
        for _, problem in ipairs(found) do
          for _, pod in ipairs(problem.what == 'pod' and pods or {}) do
            if vim.list_contains(problem.pods, pod) then
              problem.down = problem.down or {}
              table.insert(problem.down, meta.name)
              break
            end
          end
        end
      end
    end
  end

  -- ingresses that send people to services which aren't there
  for _, ingress in ipairs(by.Service[1] and by.Ingress or {}) do
    local space = ingress.metadata.namespace
    for _, backend in ipairs(backends(ingress)) do
      local port = object(backend.port)
      local service = services[('%s/%s'):format(space, backend.name)]
      local known = port.name == 'use-annotation' or not backend.name -- aws has made-up services for redirects
      for _, one in ipairs(service and object(object(service.spec).ports) or {}) do
        known = known or one.port == port.number or one.name == port.name and one.name ~= nil
      end
      if not known then
        local other
        for _, one in ipairs(not service and by.Service or {}) do
          other = other or one.metadata.namespace == space and near(one.metadata.name, backend.name) and one.metadata.name or nil
        end
        local says = not service and ("it sends to the service %s, which isn't there%s"):format(backend.name, other and ". but there's one with the name " .. other or '') or ("it sends to port %s of the service %s, which has no such port"):format(tostring(port.number or port.name), backend.name)
        add('ingress', ingress, service and 'wrong port' or 'no service', { says }, { next = 'describe ingress ' .. ingress.metadata.name })
        break
      end
    end
  end

  -- parts of the api that don't answer also keep namespaces from going away
  for _, api in ipairs(by.APIService) do
    local one = condition(api, 'Available')
    if one.status == 'False' and now - (seconds(one.lastTransitionTime) or 0) > 60 then -- it may only be starting
      add('apiservice', api, one.reason or 'not available', { terms[one.reason] or "this part of the api doesn't answer" }, { message = text(one.message), next = 'describe apiservice ' .. api.metadata.name })
    end
  end
  for _, space in ipairs(by.Namespace) do
    local gone = seconds(space.metadata.deletionTimestamp)
    if gone and now - gone > 60 then
      local why
      for _, kind in ipairs({ 'NamespaceDeletionDiscoveryFailure', 'NamespaceDeletionContentFailure', 'NamespaceFinalizersRemaining', 'NamespaceContentRemaining' }) do
        why = why or condition(space, kind).status == 'True' and text(condition(space, kind).message) or nil
      end
      add('namespace', space, 'Terminating', { ("it was deleted %s, but something in it can't go"):format(time.relative(gone, now)) }, { message = why, next = 'describe namespace ' .. space.metadata.name })
    end
  end

  -- warnings about anything else, like load balancers and certificates
  for _, list in vim.spairs(events) do
    local kind, one = text(list[1].about.kind) or '', nil
    for _, other in ipairs(list) do
      if other.bad or other.reason:find('^Ensured') or other.reason:find('^Success') or other.reason == 'Issued' then
        one = other
        break
      end
    end
    if one and one.bad and now - one.at < 1200 and not ('Pod Node PersistentVolumeClaim Deployment ReplicaSet StatefulSet DaemonSet Job HorizontalPodAutoscaler Namespace'):find(kind, 1, true) then
      local name, space = one.about.name, text(one.about.namespace)
      if kind ~= 'Service' or services[('%s/%s'):format(space, name)] then
        local short, message = meaning(one)
        local item = services[('%s/%s'):format(space, name)]
        found[#found + 1] = { what = kind:lower(), name = name, space = space, status = one.reason, says = { short }, message = message, next = ('describe %s %s'):format(kind:lower(), name), pods = { kind == 'Service' and item or nil } }
      end
    end
  end

  found = not want and found or vim.tbl_filter(function(problem)
    for _, item in ipairs(problem.pods) do
      if chosen[item] then -- a node that gets no new pods doesn't matter for those that are there
        return problem.status ~= 'SchedulingDisabled' or asked('Node', problem.name)
      end
    end
    return not problem.pods[1] and asked(problem.what:gsub('^%l', string.upper), problem.name)
  end, found)

  -- how bad it is: how many pods have it, and whether anybody still answers
  for _, problem in ipairs(found) do
    local pod = problem.what == 'pod' and problem.pods[1]
    if pod then
      local all, older, set = 0, 0, sets[owner(pod).uid or '']
      for _, other in ipairs(by.Pod) do
        if owner(pod).uid and owner(other).uid == owner(pod).uid then
          all = all + 1
        elseif deployment(pod) and deployment(other) == deployment(pod) and other.metadata.namespace == problem.space and condition(other, 'Ready').status == 'True' then
          older = older + 1
        end
      end
      local words = all > 1 and (#problem.pods < all and ('%d of %d pods %s like this'):format(#problem.pods, all, #problem.pods == 1 and 'is' or 'are') or all == 2 and 'both pods are like this' or ('all %d pods are like this'):format(all)) or nil
      if older > 0 then
        words = (words and words .. ', and ' or '') .. time.plural(older, 'pod') .. ' of another version still ' .. (older == 1 and 'answers' or 'answer')
      elseif problem.down then
        words = (words and words .. ', so ' or '') .. ('nobody answers at the service%s %s'):format(#problem.down > 1 and 's' or '', table.concat(problem.down, ', '))
      end
      problem.says[#problem.says + 1] = words
      problem.says[#problem.says + 1] = problem.old and ("that's from before its node %s stopped answering"):format(pod.spec.nodeName) or nil

      -- a statefulset waits until its pod is fine before it changes it, even if the change would help
      local update = set and object(object(set.spec).updateStrategy)
      local number = tonumber(pod.metadata.name:match('%-(%d+)$'))
      local revision, wanted = labels(pod)['controller-revision-hash'], set and text(object(set.status).updateRevision)
      if update and number and revision and wanted and revision ~= wanted and update.type ~= 'OnDelete' and object(set.spec).podManagementPolicy ~= 'Parallel' and number >= (object(update.rollingUpdate).partition or 0) then
        problem.says[#problem.says + 1] = 'its statefulset has new settings, but waits until this pod is ready before it uses them. deleting the pod helps'
        problem.next = 'delete pod ' .. pod.metadata.name
      end
    end
    problem.message = problem.message and util.clip((problem.message:gsub('%s+', ' ')), 2000)
  end
  return found, looked
end
