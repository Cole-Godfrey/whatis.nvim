-- what the parts of an address like postgres://ada:secret@db:5432/shop?sslmode=require mean
local M = {}

-- the word in front of ://, what it's for, the port when none is given, and the family its settings belong to
M.schemes = {}
for line in ([[
postgres 5432 postgres postgres
postgresql 5432 postgres postgres
pg 5432 postgres postgres
postgis 5432 postgres postgres
timescaledb 5432 postgres postgres
redshift 5439 redshift postgres
cockroachdb 26257 cockroachdb postgres
mysql 3306 mysql mysql
mysql2 3306 mysql mysql
mariadb 3306 mariadb mysql
redis 6379 redis redis
rediss 6379 redis redis
valkey 6379 valkey redis
valkeys 6379 valkey redis
mongodb 27017 mongodb mongodb
amqp 5672 rabbitmq amqp
amqps 5671 rabbitmq amqp
sqlserver 1433 sql server|sqlserver
mssql 1433 sql server|sqlserver
clickhouse 0 clickhouse clickhouse
oracle 1521 oracle oracle
nats 4222 nats nats
mqtt 1883 mqtt mqtt
mqtts 8883 mqtt mqtt
neo4j 7687 neo4j neo4j
bolt 7687 neo4j neo4j
smtp 0 smtp smtp
smtps 465 smtp smtp
]]):gmatch('[^\n]+') do
  local scheme, port, name, family = line:match('^(%S+) (%d+) (.-)[ |](%w+)$')
  M.schemes[scheme] = { name = name, port = tonumber(port), family = family }
end

local nobody = "encrypted, but nobody checks who answers"
local fits = 'encrypted, and the certificate has to fit the server'
local trusted = "encrypted, and somebody you trust has to have signed the certificate, but it may be the one of another server"

local yes = { ['true'] = true, ['1'] = true, yes = true, on = true, enabled = true, mandatory = true }
local no = { ['false'] = true, ['0'] = true, no = true, off = true, disabled = true, optional = true }

-- a text for yes and one for no
local function switch(on, off)
  return function(value)
    local v = value:lower()
    return yes[v] and on or no[v] and off or nil
  end
end

local function seconds(words)
  return function(value)
    local n = tonumber(value)
    return n and (n <= 0 and 'waits as long as it takes' or ('waits %s second%s %s'):format(value, n == 1 and '' or 's', words))
  end
end

local function milliseconds(words)
  return function(value)
    local n = tonumber(value)
    return n and (n <= 0 and 'waits as long as it takes' or ('waits %s %s'):format(n < 1000 and value .. ' ms' or ('%.14g'):format(n / 1000) .. (n == 1000 and ' second' or ' seconds'), words))
  end
end

local function most(words)
  return function(value)
    return value:find('^%d+$') and ('at most %s %s'):format(value, value == '1' and words:gsub('^connections', 'connection') or words)
  end
end

local function windows(value)
  local v = value:lower()
  return (yes[v] or v == 'sspi') and 'signs in as the windows user who runs the program' or no[v] and 'signs in with a name and a password' or nil
end

local function named(words)
  return function(value)
    return value .. ', ' .. words
  end
end

local function squeezed(words)
  return function(value)
    return words .. ' ' .. value:gsub(',', ', then in ')
  end
end

-- what a setting does, by family. the names are in lowercase and without - and _
M.settings = {
  postgres = {
    sslmode = {
      disable = 'nothing is encrypted', allow = 'only encrypted if the server wants that', prefer = "encrypted if the server can do it. otherwise it isn't, without a word about that",
      require = "always encrypted, but psql and most others don't check who answers. only verify-full does", ['verify-ca'] = trusted, ['verify-full'] = fits,
      ['no-verify'] = nobody,
    },
    ssl = switch(fits, 'not encrypted, unless sslmode says so'),
    sslrootcert = { system = 'checks the certificate with the ones that the operating system trusts' },
    channelbinding = { require = 'the server has to prove who it is when you sign in, so nobody can sit in between', prefer = 'the server proves who it is when you sign in, if it can', disable = "the server doesn't have to prove who it is when you sign in" },
    connecttimeout = seconds('for each server'),
    logintimeout = seconds('to connect'),
    sockettimeout = seconds('for an answer'),
    applicationname = named('the name that the list of connections shows (pg_stat_activity)'),
    targetsessionattrs = {
      any = 'takes any of the servers', ['read-write'] = 'takes the first server that lets it write', ['read-only'] = 'takes the first server that only lets it read', primary = 'takes the main server',
      standby = 'takes a copy, not the main server', ['prefer-standby'] = 'takes a copy if there is one',
    },
    targetservertype = { any = 'takes any of the servers', primary = 'takes the main server', master = 'takes the main server', secondary = 'takes a copy', prefersecondary = 'takes a copy if there is one', preferprimary = 'takes the main server if it answers' },
    pgbouncer = switch("no prepared statements, for a pgbouncer that can't do them", 'prepared statements work as usual'),
    connectionlimit = most('connections at once'),
    pooltimeout = seconds('for a free connection'),
    schema = function(v) return 'works in the schema ' .. v end,
    currentschema = squeezed('looks for tables in'),
    searchpath = squeezed('looks for tables in'),
    timezone = function(v) return 'times come in the time zone ' .. v end,
    rewritebatchedinserts = switch('turns many inserts into one, which is faster', 'sends each insert by itself'),
    stringtype = { unspecified = 'sends texts without a type, so the server works it out. uuid and json columns need that' },
    preparethreshold = { ['0'] = 'never prepares a statement on the server' },
    options = named('settings for this connection, written like flags of the server'),
    pool = most('connections for each process'),
    sslaccept = { strict = fits, acceptinvalidcerts = nobody },
  },
  mysql = {
    sslmode = {
      disabled = 'nothing is encrypted', disable = 'nothing is encrypted', preferred = "encrypted if the server can do it. otherwise it isn't, without a word about that", required = nobody, require = nobody,
      verifyca = trusted, verifyidentity = fits,
    },
    usessl = switch('encrypted if the server can do it', 'nothing is encrypted'),
    sslaccept = { strict = fits, acceptinvalidcerts = nobody },
    tls = function(v)
      return ({ ['true'] = fits, ['false'] = 'nothing is encrypted', ['skip-verify'] = nobody, preferred = "encrypted if the server can do it. otherwise it isn't, and nobody checks who answers" })[v:lower()]
    end,
    allowpublickeyretrieval = switch('asks the server for the key that hides the password. without encryption, somebody in between can send a wrong one', "doesn't ask the server for a key, so without encryption it often can't sign in"),
    servertimezone = function(v) return 'takes the times in the database as times in ' .. v end,
    connectiontimezone = function(v) return 'takes the times in the database as times in ' .. (v == 'LOCAL' and 'the time zone of this machine' or v == 'SERVER' and 'the time zone of the server' or v) end,
    rewritebatchedstatements = switch('turns many inserts into one, which is faster', 'sends each insert by itself'),
    createdatabaseifnotexist = switch("makes the database if it isn't there", "stops if the database isn't there"),
    zerodatetimebehavior = { converttonull = 'the date 0000-00-00 turns into null', round = 'the date 0000-00-00 turns into 0001-01-01', exception = 'the date 0000-00-00 is an error' },
    autoreconnect = switch('connects again when the connection breaks. mysql advises against it, because the program doesn\'t learn that it lost what it did before', "doesn't connect again by itself"),
    allowmultiqueries = switch('allows more than one query in a text, split by ;', 'one query at a time'),
    multistatements = switch('allows more than one query in a text, split by ;', 'one query at a time'),
    parsetime = switch('dates come back as time.Time in go', 'dates come back as text'),
    loc = function(v) return 'dates get the time zone ' .. (v == 'Local' and 'of this machine' or v:gsub('%%2[Ff]', '/')) end,
    charset = function(v)
      v = v:lower()
      return v:find('^utf8mb4') and 'every letter, emojis too' or (v == 'utf8' or v == 'utf8mb3') and 'letters with up to 3 bytes, so no emojis. utf8mb4 has them all' or nil
    end,
    interpolateparams = switch('puts the values into the query itself, which saves a round trip', nil),
    -- in seconds with a _, like in python, and in milliseconds without one, like in java
    connecttimeout = function(v, key) return (key:find('_', 1, true) and seconds or milliseconds)('to connect')(v) end,
    sockettimeout = milliseconds('for an answer'),
    timeout = function(v) return 'waits ' .. v .. ' to connect' end,
    readtimeout = function(v) return 'waits ' .. v .. ' for an answer' end,
    writetimeout = function(v) return 'waits ' .. v .. ' to send something' end,
    connectionlimit = most('connections at once'),
    pooltimeout = seconds('for a free connection'),
    pool = most('connections for each process'),
    reconnect = switch('connects again when the connection breaks', "doesn't connect again by itself"),
  },
  mongodb = {
    retrywrites = switch('tries a write one more time when the connection breaks', "doesn't try a write again"),
    retryreads = switch('tries a read one more time when the connection breaks', "doesn't try a read again"),
    w = function(v)
      return v == 'majority' and 'a write counts once most of the servers have it' or v == '0' and 'nobody checks if a write worked' or v:find('^%d+$') and ('a write counts once %s server%s it'):format(v, v == '1' and ' has' or 's have') or nil
    end,
    wtimeoutms = milliseconds('for the servers that need to have a write'),
    journal = switch("a write counts once it's on the disk, in the journal", nil),
    authsource = function(v) return v == '$external' and "somebody else knows the user, like a certificate or aws" or 'looks for the user in the database ' .. v end,
    authmechanism = { ['mongodb-x509'] = 'signs in with a certificate', ['mongodb-aws'] = 'signs in with aws', plain = 'signs in with ldap', gssapi = 'signs in with kerberos', ['mongodb-oidc'] = 'signs in with a token' },
    replicaset = named('the name of the group of servers that have the same data'),
    directconnection = switch("only talks to this server, even if it's one of a group", 'looks for the other servers of the group too'),
    loadbalanced = switch('there is a load balancer in front of the servers', nil),
    readpreference = {
      primary = 'reads from the main server', primarypreferred = "reads from the main server, or from a copy if it's gone", secondary = 'reads from the copies, which can be a bit behind',
      secondarypreferred = 'reads from the copies if there are any. they can be a bit behind', nearest = 'reads from the server that answers fastest, which can be a bit behind',
    },
    tls = switch(fits, 'nothing is encrypted'),
    ssl = switch(fits, 'nothing is encrypted'),
    tlsinsecure = switch(nobody, nil),
    tlsallowinvalidcertificates = switch(nobody, nil),
    appname = named('the name that the log of the server shows'),
    maxpoolsize = most('connections at once to each server'),
    serverselectiontimeoutms = milliseconds('for a server that it can use'),
    connecttimeoutms = milliseconds('to connect'),
    sockettimeoutms = milliseconds('for an answer'),
  },
  redis = {
    db = function(v) return v:find('^%d+$') and 'the database ' .. v or nil end,
    sslcertreqs = { none = nobody, certnone = nobody, required = fits, certrequired = fits },
    family = { ['0'] = 'takes ipv4 or ipv6, whatever the name has', ['4'] = 'only ipv4', ['6'] = 'only ipv6' },
  },
  amqp = {
    heartbeat = function(v) return v == '0' and "never asks if the other side is still there" or v:find('^%d+$') and ('gives up when nothing comes from the other side for %s seconds'):format(v) or nil end,
  },
  sqlserver = {
    encrypt = function(v)
      return v:lower() == 'strict' and 'encrypted from the first byte, and the certificate always has to fit the server' or yes[v:lower()] and 'encrypted' or no[v:lower()] and "not encrypted, unless the server wants that" or nil
    end,
    trustservercertificate = switch(nobody, 'the certificate has to fit the server'),
    integratedsecurity = windows,
    trustedconnection = windows,
    multipleactiveresultsets = switch('allows more than one query at once on a connection', 'one query at a time on each connection'),
    persistsecurityinfo = switch('the program can read the password from the open connection', "the program can't read the password from the open connection"),
    connecttimeout = seconds('to connect'),
    connectiontimeout = seconds('to connect'),
    timeout = seconds('to connect'),
    logintimeout = seconds('to connect'),
    commandtimeout = seconds('for an answer'),
    applicationintent = { readonly = 'only wants to read, so a copy may answer', readwrite = 'wants to write too' },
    multisubnetfailover = switch('finds the main server faster after it has moved', nil),
    pooling = switch('keeps connections open to use them again', 'opens a new connection each time'),
    maxpoolsize = most('connections at once'),
  },
  h2 = {
    dbclosedelay = function(v) return v == '-1' and 'stays there until the program ends, not only until the last connection closes' or v:find('^%d+$') and ('stays open for %s seconds after the last connection closes'):format(v) or nil end,
    dbcloseonexit = switch('closes when the program ends', "doesn't close by itself when the program ends"),
    mode = function(v) return not ({ strict = 1, legacy = 1, regular = 1 })[v:lower()] and 'acts like ' .. v:lower() .. ', as well as it can' or nil end,
    autoserver = switch('more than one program can open it at once', 'only one program can open it'),
    databasetolower = switch('names turn into small letters, like in postgres', nil),
    init = named('which runs on every new connection'),
    ifexists = switch("stops if the database isn't there", nil),
  },
  sqlite = {
    mode = { ro = 'only reads', rw = "reads and writes, but doesn't make the file", rwc = "makes the file if it isn't there", memory = 'only in memory' },
    cache = { shared = 'connections in the same program share what they have in memory', private = 'each connection has its own memory' },
  },
}

-- whose server it is, by the name of the host. the first one that fits
M.hosts = {
  { '^localhost$', 'this machine. in a container, that is the container itself' },
  { '^127%.', 'this machine. in a container, that is the container itself' },
  { '^%[::1%]$', 'this machine. in a container, that is the container itself' },
  { '^host%.docker%.internal$', 'the machine that docker runs on, seen from a container' },
  { '^host%.containers%.internal$', 'the machine that podman runs on, seen from a container' },
  { '^([%w-]+)%.([%w-]+)%.svc%f[^%w]', 'the service %1 in the namespace %2 of a kubernetes cluster' },
  { '%.cluster%-ro%-[%w]+%.([%w-]+)%.rds%.amazonaws%.com', 'the copies of a cluster on rds in %1, only for reading' },
  { '%.cluster%-[%w]+%.([%w-]+)%.rds%.amazonaws%.com', 'the main server of a cluster on rds in %1' },
  { '%.proxy%-[%w]+%.([%w-]+)%.rds%.amazonaws%.com', 'an rds proxy in %1' },
  { '%.([%w-]+)%.rds%.amazonaws%.com', 'rds in %1' },
  { '%.cache%.amazonaws%.com', 'elasticache on aws' },
  { '%.mongodb%.net$', 'mongodb atlas' },
  { '^[%w-]+%-pooler%..*neon%.tech$', "neon, through its pool of connections (pgbouncer)" },
  { 'neon%.tech$', 'neon, without its pool of connections' },
  { 'pooler%.supabase%.com$', "supabase's pool of connections" },
  { '^db%.%w+%.supabase%.co$', 'supabase, without its pool of connections' },
  { '%.database%.windows%.net$', 'azure sql' },
  { '%.database%.azure%.com$', 'azure' },
  { '%.redis%.cache%.windows%.net$', 'azure cache for redis' },
  { '%.upstash%.io$', 'upstash' },
  { '%.railway%.internal$', 'the private network of a project on railway' },
  { '%.internal$', 'a private network' },
  { '%.local$', 'a machine in the local network' },
}

return M
