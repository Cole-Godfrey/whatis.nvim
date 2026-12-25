-- addresses of databases and queues, like postgres://ada:secret@db:5432/shop, and the other ways to write the same
local urls = require('whatis.urls')
local util = require('whatis.util')

local ports = require('whatis.ports')

local rows, held -- of the answer that gets made right now

-- ${DB_PASSWORD:-secret} has letters in it that mean something else in an address, so it stays away while that gets read
local function hold(text)
  held = {}
  return (text:gsub('%$?%b{}', function(v)
    held[#held + 1] = v
    return ('\1%d\2'):format(#held)
  end))
end

local function free(text)
  return (text:gsub('\1(%d+)\2', function(n)
    return held[tonumber(n)]
  end))
end

local function add(label, text)
  rows[#rows + 1] = { label, free(text) }
end

-- ${DB_HOST}, $DB_HOST, %s and *** get filled in later
local function is_blank(text)
  return text == '' or text:find('[$\1]') ~= nil or text:find('^%%[%a(]') ~= nil or text:find('^[*x.]+$') ~= nil
end

local function a(name)
  return (name:find('^[aeiou]') and 'an ' or 'a ') .. name
end

local function plain(text)
  return (text:gsub('%%(%x%x)', function(h)
    return string.char(tonumber(h, 16))
  end))
end

-- p%40ss turns into p@ss (%40 is @)
local function decoded(text)
  local out, notes, seen = plain(text), {}, {}
  if out == text or not util.readable(free(out)) then
    return text
  end
  for h in text:gmatch('%%%x%x') do
    if not seen[h:upper()] then
      seen[h:upper()] = true
      notes[#notes + 1] = ('%s is %s'):format(h, plain(h) == ' ' and 'a space' or plain(h))
    end
  end
  return ('%s (%s)'):format(out, table.concat(notes, ', '))
end

local function about_host(host, count)
  local name = host:lower()
  for _, one in ipairs(urls.hosts) do
    local a, b = name:match(one[1])
    if a then
      return (one[2]:gsub('%%(%d)', { ['1'] = a, ['2'] = b }))
    end
  end
  if name:find('^[%a][%w_-]*$') and count == 1 then
    return 'a name without a dot, so it only works in a network like the one of docker compose'
  end
end

-- the settings behind the ?, and the ones with ; of java and .net
local function add_settings(list, family)
  local known = urls.settings[family] or {}
  for _, one in ipairs(list) do
    local key, value = one[1], one[2]
    local about = known[(key:lower():gsub('[-_ +]', ''))]
    local text
    if value ~= '' and not is_blank(value) then
      if type(about) == 'function' then
        text = about(plain(value), key)
      elseif about then
        text = about[value:lower()] or about[(value:lower():gsub('[-_ +]', ''))]
        text = text and value .. ': ' .. text
      end
    end
    add(key, text or decoded(value))
  end
end

local signs = { ['user'] = 'user', ['username'] = 'user', ['userid'] = 'user', ['uid'] = 'user', ['password'] = 'password', ['pwd'] = 'password' }

-- a=1&b=2 as a list, and without the ones that belong to the user and the database
local function settings(text, separator)
  local list, special = {}, {}
  for part in text:gsub('&amp;', '&'):gmatch('[^' .. separator .. ']+') do
    local key, value = part:match('^%s*([^=]-)%s*=%s*(.-)%s*$')
    if key and key ~= '' then
      local raw = key:lower():gsub('[-_ +]', '')
      local name = signs[raw] or raw
      if name == 'user' or name == 'password' or name == 'database' or name == 'databasename' or name == 'initialcatalog' or name == 'dbname' or name == 'db' then
        special[(name == 'user' or name == 'password') and name or 'database'] = value
      else
        list[#list + 1] = { key, value }
      end
      special[raw] = special[raw] or value
    end
  end
  return list, special
end

-- ada:p@ss@db works in some programs and not in others
local odd = {
  ['@'] = 'psql and others end it at the first @, so that has to be written as %40',
  ['/'] = 'it ends at the /, so that has to be written as %2F',
  ['?'] = 'many programs end it at the ?, so that has to be written as %3F',
  ['#'] = 'many programs end it at the #, so that has to be written as %23',
  ['%'] = 'a % in it has to be written as %25',
}

-- the part before the @, where the hosts start, and a letter that should have been written another way
local function split(rest)
  local authority = rest:match('^[^/?#]*')
  local at = authority:match('^.*()@')
  if at then
    local info = authority:sub(1, at - 1)
    local left = info:gsub('%%%x%x', '')
    local bad = info:find('@', 1, true) and '@' or (left:find('%%$') or left:find('%%[^%a(]') or left:find('%%%a%w')) and '%' or nil
    return info, rest:sub(at + 1), bad
  end
  local before, sign, after = rest:match('^([^/?#@]+:[^/?#@]*)([/?#])[^@%s]*()@')
  if before and not before:find(':%d*$') and not is_blank(before) then
    return rest:sub(1, after - 1), rest:sub(after + 1), sign
  end
  return nil, rest
end

local function add_user(user, password, bad, name, hosts)
  if user and user ~= '' then
    -- the image for docker lets guest in from everywhere, so a short name says nothing
    local far = name == 'rabbitmq' and user == 'guest' and #hosts > 0 and hosts[1]:find('%.') and not hosts[1]:find('^127%.') and not hosts[1]:find('%.svc%f[^%w]')
    add('user', decoded(user) .. (far and ". rabbitmq only lets guest in from the same machine, unless somebody changed that" or ''))
    if not password and (name == 'redis' or name == 'valkey') then
      add('password', ('none. if %s is the password, it needs a : in front of it'):format(user))
    end
  elseif password and (name == 'redis' or name == 'valkey') then
    add('user', 'none, so it takes the one called default')
  end
  if password and password ~= '' then
    add('password', decoded(password) .. (bad and '. ' .. odd[bad] or ''))
  end
end

local function add_hosts(hosts, scheme, name, usual, srv)
  if srv then
    local host = hosts[1]:gsub(':%d*$', '')
    add('servers', ('it asks the dns for them, under _mongodb._tcp.%s%s'):format(host, host:find('%.mongodb%.net$') and ', which is mongodb atlas' or ''))
    return
  end
  if #hosts == 0 and name == 'postgres' then
    add('server', 'none given, so it takes the socket on this machine')
  end
  for _, one in ipairs(hosts) do
    local host, port = one:match('^(%[[^%]]*%]):?(.*)$')
    if not host then
      host, port = one:match('^([^:]*):?(.*)$')
    end
    local socket = plain(one):find('^/')
    if socket then
      host, port = plain(one), nil
    end
    local about = socket and (one:find('^/cloudsql/') and "the socket of google's cloud sql" or 'a socket on this machine') or about_host(host, #hosts)
    if host ~= '' then
      add('server', host .. (about and ', ' .. about or ''))
    end
    if socket then
      port = nil
    elseif host:find('pooler%.supabase%.com$') then
      port = port ~= '' and port or tostring(usual)
      add('port', port .. (port == '6543' and ". the pool only lends a connection for one transaction, so prepared statements don't work" or port == '5432' and ', where the pool keeps one connection for you' or ''))
    elseif port == '' and usual > 0 and host ~= '' and not is_blank(host) then
      add('port', ('%d, because none is given'):format(usual))
    elseif port ~= '' then
      local number = tonumber(port)
      local about_port = number and (number == usual and 'the usual one' or ports[number] or usual > 0 and ('%s usually has %d'):format(name, usual))
      add('port', port .. (about_port and ', ' .. about_port or ''))
    end
  end
  if #hosts > 1 then
    add('order', name == 'postgres' and 'it tries them one after the other' or 'it finds out by itself which one it needs')
  end
end

-- what the part after the host means
local databases = {
  postgres = function(path, special)
    local name = path ~= '' and path or special.database
    return name and decoded(name) or 'none given, so it takes the one that has the name of the user'
  end,
  mysql = function(path, special)
    local name = path ~= '' and path or special.database
    return name and decoded(name) or 'none given, so queries have to say which one'
  end,
  redis = function(path, special)
    local number = path ~= '' and path or special.db
    return not number and '0, because none is given' or number:find('^%d+$') and number .. ', by number. there are 16, unless somebody changed that' or decoded(number)
  end,
  mongodb = function(path, special, user, srv)
    if path == '' then
      return nil
    end
    local signs_in = user and not special.authsource and (srv and ". it also looks for the user there, unless the dns says something else" or ". it also looks for the user there. authSource=admin changes that")
    return decoded(path) .. (signs_in or '')
  end,
  amqp = function(path, _, _, _, slash)
    if path == '/' or path:lower() == '%2f' then
      return '/, the one that is there from the start (vhost)', 'virtual host'
    elseif path == '' then
      return slash and 'one without a name. the usual one is called /, which is written as %2F here' or 'none given, so most programs take the usual one, /', 'virtual host'
    end
    return decoded(path) .. ' (vhost)', 'virtual host'
  end,
}
local function other(path, special)
  local name = path ~= '' and path or special.database
  return name and decoded(name) or nil
end

-- sqlserver://localhost/sqlexpress?database=shop
databases.sqlserver = function(path, special, _, _, _, scheme)
  if path ~= '' and scheme == 'sqlserver' then
    return decoded(path) .. ', but go takes this as the name of the instance and wants ?database=' .. path
  end
  return other(path, special)
end

local drivers = { psycopg2 = 1, psycopg = 1, asyncpg = 1, pg8000 = 1, pymysql = 1, mysqldb = 1, aiomysql = 1, asyncmy = 1, mysqlconnector = 1, pyodbc = 1, pymssql = 1, aioodbc = 1, aiosqlite = 1, pysqlite = 1, oracledb = 1, cx_oracle = 1 }

---@return whatis.Answer?
local function address(scheme, rest, java)
  local base, extra = scheme:lower():match('^([^+]+)%+?(.*)$')
  local about = urls.schemes[base]
  if not about or rest == '' then
    return
  end
  local name, srv = about.name, base == 'mongodb' and extra == 'srv'
  rows = {}
  local info, hosts_and_path, bad = split(rest)
  local semicolon = java and about.family == 'sqlserver'
  local hosts_text, slash, path, query = hosts_and_path:match(semicolon and '^([^/;]*)(/?)([^;]*);?(.*)$' or '^([^/?]*)(/?)([^?]*)%??(.*)$')
  local hosts = {}
  for one in hosts_text:gmatch('[^,]+') do
    hosts[#hosts + 1] = one
  end
  if #hosts == 0 and path == '' and query == '' or #hosts == 0 and srv then
    return
  end
  local list, special = settings(query, semicolon and ';' or '&')
  local user, password
  if info then
    user, password = info:match('^([^:]*):(.*)$')
    user = user or info
  else
    user, password = special.user, special.password
  end
  if special.host and #hosts == 0 then
    hosts[1] = plain(special.host)
    for i = #list, 1, -1 do
      if list[i][1]:lower() == 'host' then
        table.remove(list, i)
      end
    end
  end

  add_hosts(hosts, base, name, about.port, srv)
  if srv and hosts_text:find(':%d') then
    add('mistake', "with +srv the address can't have a port, because the dns says it")
  end
  add_user(user, password, bad, name, hosts)
  local database, label = (databases[about.family] or other)(path, special, user, srv, slash == '/', base)
  if database then
    add(label or 'database', database)
  end
  local trust = extra == 'ssc'
  if base:find('^redis+$') and base ~= 'redis' or base == 'valkeys' or base == 'amqps' or base == 'mqtts' or base == 'smtps' or extra == 's' or trust then
    add('encrypted', trust and "yes, but nobody checks who answers" or 'yes, the s at the end is for that')
  elseif srv and not query:lower():find('tls=false') and not query:lower():find('ssl=false') then
    add('encrypted', 'yes, +srv turns that on')
  end
  if drivers[extra] then
    add('driver', extra .. ', which is what python talks to the database with')
  end
  add_settings(list, about.family)

  local where = hosts[1] and (srv and hosts[1] or hosts[1]:gsub(':' .. about.port .. '$', ''))
  local called = path ~= '' and about.family ~= 'amqp' and about.family ~= 'redis' and plain(path) or special.database
  local short = name .. (called and ', the database ' .. called or '') .. (where and (called and ' on ' or ' on ') .. where or '') .. (user and user ~= '' and ', as ' .. plain(user) or '')
  return { title = 'address of ' .. (about.family == 'smtp' and 'a mail server' or a(name:gsub(' server$', '') .. ' server')), short = free(short), rows = rows, rank = 0 }
end

-- sqlite:///shop.db is in this folder for python and in the root of the disk for rust
local function sqlite(rest, driver)
  rows = {}
  local file, query = rest:match('^([^?]*)%??(.*)$')
  local title = 'address of an sqlite file'
  if (file == '' or file == '//' or file == '///') and not query:find('mode=') or file:find(':memory:', 1, true) or query:find('mode=memory', 1, true) then
    add('database', "only in memory, so it's gone when the program ends")
    title = 'address of an sqlite database'
  elseif file:find('^////') or file:find('^///%a:[/\\]') or file:find('^///') and is_blank(file:sub(4)) then
    add('file', plain(file:sub(4)))
  elseif file:find('^///') then
    add('file', ('%s in the folder where the program runs, in python. sqlx in rust takes /%s'):format(plain(file:sub(4)), plain(file:sub(4))))
  elseif file:find('^//') then
    add('file', ('%s in the folder where the program runs. python wants three slashes for that'):format(plain(file:sub(3))))
  elseif file ~= '' then
    add('file', plain(file) .. (file:find('^[/~]') and '' or ' in the folder where the program runs'))
  end
  if driver and drivers[driver] then
    add('driver', driver .. ', which is what python talks to the database with')
  end
  add_settings((settings(query, '&')), 'sqlite')
  return #rows > 0 and { title = title, short = 'sqlite, ' .. rows[1][2], rows = rows, rank = 0 } or nil
end

-- jdbc:h2:mem:test;DB_CLOSE_DELAY=-1
local function h2(rest)
  rows = {}
  local place, tail = rest:match('^([^;?]*)[;?]?(.*)$')
  local list, special = settings(tail:gsub('^///', ''), ';')
  if place:find('^mem:') then
    local name = place:sub(5):gsub('^///', '')
    local stays = special.dbclosedelay == '-1'
    add('database', (name == '' and 'without a name, so each connection gets its own' or name) .. ', only in memory. ' .. (stays and "it's gone when the program ends" or "it's gone once the last connection closes"))
  elseif place:find('^tcp:') or place:find('^ssl:') then
    add('server', place:sub(5):gsub('^//', ''))
  else
    local path = place:gsub('^file:', '')
    if path == '' then
      return
    end
    add('file', path .. '.mv.db')
  end
  if special.user then
    add('user', special.user)
  end
  if special.password then
    add('password', special.password)
  end
  add_settings(list, 'h2')
  return { title = 'address of an h2 database', short = 'h2, ' .. rows[1][2], rows = rows, rank = 0 }
end

-- jdbc:oracle:thin:@//db:1521/shop
local function oracle(rest)
  rows = {}
  local user, password, place = rest:match('^%a+:([^/@]*)/?([^@]*)@(.+)$')
  if not place or place:find('^%(') then
    return
  end
  local host, port, sign, name = place:gsub('^//', ''):match('^([^:/]+):?(%d*)([:/]?)(.*)$')
  if not host then
    return
  end
  add_hosts({ host .. (port ~= '' and ':' .. port or '') }, 'oracle', 'oracle', 1521)
  add_user(user, password ~= '' and password or nil, nil, 'oracle', {})
  if name ~= '' then
    add(sign == ':' and 'database' or 'service', name .. (sign == ':' and ', by its old name (sid). a / in front would make it the name of a service' or ''))
  end
  return { title = 'address of an oracle server', short = free(('oracle, %s on %s'):format(name, host)), rows = rows, rank = 0 }
end

-- Server=tcp:db.example.com,1433;Database=shop;Encrypt=True, and host=localhost user=ada dbname=shop
local servers = { server = true, datasource = true, host = true, address = true, addr = true, networkaddress = true }
local only_mssql = { 'trustservercertificate', 'multipleactiveresultsets', 'integratedsecurity', 'trustedconnection', 'initialcatalog', 'persistsecurityinfo', 'encrypt', 'applicationintent', 'multisubnetfailover', 'attachdbfilename' }

local function pairs_of(text, separator)
  local list, special = settings(text, separator)
  local server, port, rest = nil, special.port, {}
  local known = (special.user and 1 or 0) + (special.password and 1 or 0) + (special.database and 1 or 0)
  for _, one in ipairs(list) do
    local key = one[1]:lower():gsub('[-_ +]', '')
    if servers[key] and not server then
      server, known = one[2], known + 1
    elseif key ~= 'port' then
      rest[#rest + 1] = one
    end
  end
  return server, port, rest, special, known
end

---@return whatis.Answer?
local function dotnet(text)
  local server, port, list, special, known = pairs_of(text, ';')
  local lower = server and free(server):lower() or ''
  if lower:find('%.db$') or lower:find('%.db3$') or lower:find('%.sqlite3?$') or lower == ':memory:' then
    return sqlite(server)
  end
  local family, mssql = 'sqlserver', false
  for _, key in ipairs(only_mssql) do
    mssql = mssql or special[key] ~= nil
  end
  if lower == '' or known < 2 and not mssql then
    return
  end
  if mssql then
    family = 'sqlserver'
  elseif port == '3306' or special.allowuservariables or special.convertzerodatetime or not special.host and (special.uid or special.pwd or special.sslmode) then
    family = 'mysql'
  elseif special.host then
    family = 'postgres'
  end
  rows = {}
  local either = family == 'mysql' and not port and not special.sslmode -- both know Uid= and Pwd=
  local name = either and 'mysql or sql server' or family == 'sqlserver' and 'sql server' or family
  local usual = either and 0 or family == 'postgres' and 5432 or family == 'mysql' and 3306 or 1433
  if family == 'sqlserver' then
    local host, instance, number = server:gsub('^%a+:', ''):match('^([^\\,]*)\\?([^,]*),?%s*(%d*)$')
    host = host or server
    if lower:find('^%(localdb%)') then
      add('server', server .. ', a small sql server for development that only runs for you')
    else
      local here = host == '.' or host:lower() == '(local)'
      add_hosts({ (here and 'localhost' or host) .. (number and number ~= '' and ':' .. number or '') }, name, name, instance and instance ~= '' and 0 or usual)
      if instance and instance ~= '' then
        add('instance', instance .. ', one of several sql servers on that machine')
      end
    end
  else
    add_hosts({ server .. (port and port ~= '' and ':' .. port or '') }, name, name, usual)
  end
  add_user(special.user, special.password, nil, name, {})
  if special.database then
    add('database', special.database)
  end
  -- .net's driver for postgres has other rules for these two than psql, and they changed
  add_settings(list, family ~= 'postgres' and family or nil)
  local short = ('%s%s on %s'):format(name, special.database and ', the database ' .. special.database or '', server)
  return { title = ('address of %s server, for .net'):format(a((name:gsub(' server$', '')))), short = free(short), rows = rows, rank = 0 }
end

---@return whatis.Answer?
local function words(text)
  local server, port, list, special = pairs_of(text, '%s')
  if not special.dbname or not (server or special.hostaddr) then
    return
  end
  rows = {}
  add_hosts({ (server or special.hostaddr) .. (port and ':' .. port or '') }, 'postgres', 'postgres', 5432)
  add_user(special.user, special.password, nil, 'postgres', {})
  add('database', special.dbname)
  add_settings(list, 'postgres')
  return { title = 'address of a postgres server', short = free(('postgres, the database %s on %s'):format(special.dbname, server or special.hostaddr)), rows = rows, rank = 0 }
end

-- ada:secret@tcp(127.0.0.1:3306)/shop?parseTime=true, how go writes it for mysql
---@return whatis.Answer?
local function go(text)
  local info, how, place, path, query = text:match('^(.-)@(%a+)%(([^)]*)%)/([^?]*)%??(.*)$')
  if not info then
    return
  end
  rows = {}
  if how == 'unix' then
    add('server', place .. ', a socket on this machine')
  else
    add_hosts({ place }, 'mysql', 'mysql', 3306)
  end
  local user, password = info:match('^([^:]*):(.*)$')
  if (user or info) ~= '' then
    add('user', user or info)
  end
  if password and password ~= '' then
    add('password', password)
  end
  add('database', databases.mysql(path, {}))
  add_settings((settings(query, '&')), 'mysql')
  return { title = 'address of a mysql server, for go', short = free(('mysql, the database %s on %s'):format(path, place)), rows = rows, rank = 0 }
end

-- where an address ends that isn't in quotes. ${{ secrets.PASSWORD }} has spaces and belongs to it
local function finish(line, s, stop)
  line = line:sub(1, s - 1) .. line:sub(s):gsub('%$?%b{}', function(v)
    return ('_'):rep(#v)
  end)
  local e = (line:find(stop, s) or #line + 1) - 1
  if not line:find('^sqlite', s) then
    e = (line:sub(1, e):find('\\', s, true) or e + 1) - 1 -- the \ of \" or \n
  end
  while e > s and line:find('^[.,;:)%]}!]', e) do
    local last = line:sub(e, e)
    local open = last == ')' and '(' or last == ']' and '[' or last == '}' and '{'
    if open and select(2, line:sub(s, e):gsub('%' .. open, '')) >= select(2, line:sub(s, e):gsub('%' .. last, '')) then
      break
    end
    e = e - 1
  end
  return e
end

-- goes back from a sign in the middle, because a pattern that starts with [%w+]* takes forever on long lines
local function before(line, at, init, letters, most)
  local s = at
  while s > init and at - s < most and line:find('^' .. letters, s - 1) do
    s = s - 1
  end
  return s
end

local stop = '[%s"\'`<>|]'
local starts = util.patterns('%f[%w]jdbc:%w+:', '%f[%w]r2dbc:%w+:', '%f[%w]sqlite::memory:')
local function first(line, init)
  local s, e = starts(line, init)
  local at = line:find('://', init, true)
  if at and (not s or at < s) then
    local from = before(line, at, init, '[%w+]', 40)
    if from < at then
      return from, at + 2
    end
  end
  return s, e
end

local url = {
  name = 'database url',
  rank = 0,
  find = function(line, init)
    local s, e = first(line, init)
    if s and not line:find('^sqlite::memory:', s) then
      e = finish(line, s, stop)
    end
    return s, e
  end,
  explain = function(text)
    text = hold(text)
    if text:find('^sqlite::memory:') then
      return sqlite(':memory:')
    end
    local rest, java = text:match('^jdbc:(.+)$') or text:match('^r2dbc:(.+)$'), true
    if not rest then
      rest, java = text, false
    end
    local kind, more = rest:match('^(%w+):(.*)$')
    if java and kind == 'h2' then
      return h2(more)
    elseif java and kind == 'oracle' then
      return oracle(more)
    elseif java and kind == 'sqlite' then
      return sqlite(more)
    end
    local scheme, tail = rest:match('^([%w+]+)://(.*)$')
    if not scheme then
      return
    end
    local base, driver = scheme:lower():match('^([^+]+)%+?(.*)$')
    if base == 'sqlite' or base == 'sqlite3' then
      return sqlite('//' .. tail, driver)
    end
    return address(scheme, tail, java)
  end,
}

local pairs_start = util.patterns(
  '%f[%a][Ss]erver%s*=', '%f[%a][Dd]ata [Ss]ource%s*=', '%f[%a][Hh]ost=', '%f[%a][Uu]ser [Ii][Dd]=', '%f[%a][Uu]id=', '%f[%a]Database=', '%f[%a]Initial Catalog=', '%f[%a]user=', '%f[%a]dbname='
)

local line_of_pairs = {
  name = 'connection string',
  rank = 0,
  find = function(line, init)
    local s = pairs_start(line, init)
    local at = line:find('@tcp(', init, true) or line:find('@unix(', init, true)
    if at and (not s or at < s) then
      local from = before(line, at, init, '[^%s"\'`=]', 200)
      return from, (line:find('[%s"\'`<>]', at) or #line + 1) - 1
    end
    return s, s and (line:find('["\'`<>]', s) or #line + 1) - 1 or nil
  end,
  explain = function(text)
    text = hold(text)
    if text:find('@%a+%([^)]*%)/') then
      return go(text)
    elseif text:find('dbname=', 1, true) and not text:find(';', 1, true) then
      return words(text)
    end
    return dotnet(text)
  end,
}

return { url, line_of_pairs }
