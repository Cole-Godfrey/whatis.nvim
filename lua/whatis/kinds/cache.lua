local util = require('whatis.util')

-- cache-control directives, only after the header's name. words like private and public turn up in
-- code all the time, so on their own they say nothing about caching
-- https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Cache-Control
local function answer(short, note)
  return { title = 'http cache', short = short, rows = { { 'means', short }, note and { 'note', note } or nil } }
end

local directives = {
  ['no-cache'] = answer(
    'may be stored, but the browser has to ask the server before it uses it',
    'not the same as no-store, which does not allow storing a copy at all'
  ),
  ['no-store'] = answer(
    'no cache may store a copy, not even the browser itself',
    'unlike no-cache, nothing is kept to reuse later'
  ),
  ['private'] = answer(
    "only the user's own browser may cache this, shared caches like proxies or cdns must not",
    'keeps personal pages out of shared caches that serve many people'
  ),
  ['public'] = answer(
    'shared caches like proxies and cdns may store this, not only the browser',
    'also lets shared caches store answers to requests with an authorization header'
  ),
  ['must-revalidate'] = answer(
    'can be reused while fresh, but once expired it has to check with the server first',
    'a cache that cannot reach the server must not serve the old copy'
  ),
  ['immutable'] = answer(
    "it never changes, so the browser doesn't ask for it again",
    'applies while the response is still fresh, even when the page is reloaded'
  ),
  ['s-maxage'] = answer(
    'how long shared caches like proxies and cdns may keep this, in seconds',
    'overrides max-age for shared caches, browsers ignore it'
  ),
  ['stale-while-revalidate'] = answer(
    'serve the old copy for this many seconds after it expires while getting a new one',
    'the new copy is fetched in the background so nobody has to wait'
  ),
}

-- what comes between the header name and its value list. a quote at the end of the separator opens
-- a quoted value that ends at the closing quote, so nothing after the string gets read as a header
local separators = {
  '^["\']?%s*%]%s*=%s*["\']?', -- headers['Cache-Control'] = '...'
  '^["\']?%s*:%s*["\']?', -- Cache-Control: ... or "Cache-Control": "..."
  '^["\']?%s*,%s*["\']?', -- setHeader('Cache-Control', '...')
  '^%s+["\']', -- add_header Cache-Control "..."
}

local find, explain = util.all_at_once(function(ctx)
  local lower, found = ctx.lower, {}
  if not util.has(ctx, { 'cache-control' }) then
    return found
  end
  local init = 1
  while true do
    local s, e = lower:find('cache-control', init, true)
    if not s then
      return found
    end
    init = e + 1
    local rest = lower:sub(init)
    local sep
    for _, pattern in ipairs(separators) do
      sep = rest:match(pattern)
      if sep then
        break
      end
    end
    if sep then
      local vs = e + #sep + 1
      local ve
      local quote = sep:sub(-1)
      if quote == '"' or quote == "'" then
        local close = lower:find(quote, vs, true)
        ve = close and close - 1 or #lower
      else
        local unquoted = rest:sub(#sep + 1):match('^[%w%-=, \t]*') or ''
        ve = vs + #unquoted - 1
      end
      local segment = lower:sub(vs, ve)
      local pos = 1
      while pos <= #segment do
        local ws, we, word = segment:find('([%a][%w%-]*)', pos)
        if not ws then
          break
        end
        local words = directives[word]
        if words then
          found[#found + 1] = { s = vs + ws - 1, e = vs + we - 1, answer = words }
        end
        pos = we + 1
      end
    end
  end
end)

return {
  { name = 'cache-control', rank = 1, find = find, explain = explain },
}
