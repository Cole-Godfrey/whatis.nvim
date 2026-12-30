-- run with: nvim -l tests/run.lua
vim.opt.rtp:prepend('.')

local time = require('whatis.time')
local cron = require('whatis.cron')
local scan = require('whatis.scan')
local kinds = require('whatis.kinds')

local passed, failed = 0, 0

local function check(name, got, want)
  if vim.deep_equal(got, want) then
    passed = passed + 1
  else
    failed = failed + 1
    io.stdout:write(('FAIL %s\n  got  %s\n  want %s\n'):format(name, vim.inspect(got), vim.inspect(want)))
  end
end

local now = time.utc(2026, 12, 22, 18)

local function hits(line, opts)
  local ctx = { line = line, lower = line:lower(), path = '', ft = '', lines = function() return {} end, now = now, utc = true }
  return scan(kinds, vim.tbl_extend('force', ctx, opts or {}))
end

local said = {} -- every line that got looked at

-- what the best answer for a piece of a line says
---@param text? string nil means nothing should be found, apart from plain numbers
---@param want? string either the short answer, or "label: value"
local function says(line, text, want, opts)
  said[#said + 1] = not line:find('\n') and line or nil
  local found
  for _, hit in ipairs(hits(line, opts)) do
    if hit.text == text or (not text and hit.rank < 3) then
      found = found or hit
    end
  end
  if not text then
    return check(line, found and { found.text, found.answer.title }, nil)
  end
  local got = found and found.answer.short
  local label = want and want:match('^(.-): ')
  for _, row in ipairs(found and label and found.answer.rows or {}) do
    if row[1] == label then
      got = label .. ': ' .. row[2]
    end
  end
  check(line .. ' -> ' .. text, got, want)
end

local asked = { asked = true }

-- constants
says('i = 0x5f3759df - ( i >> 1 );', '0x5f3759df', 'the fast inverse square root from quake iii')
says('h = 1597463007', '1597463007', 'the fast inverse square root from quake iii')
says('x ^= 0x9E3779B97F4A7C15ULL;', '0x9E3779B97F4A7C15ULL', 'decimal: 11,400,714,819,323,198,485')
says("0x9e37'79b9", "0x9e37'79b9", '2^32 divided by the golden ratio, spreads hash values evenly')
says('0xdead_beefu32', '0xdead_beefu32', 'easy to spot in a memory dump, so it marks memory nobody should use')
says('exited with code -1073741819', '-1073741819', 'hex: 0xc0000005')
says('return -7046029254386353131L;', '-7046029254386353131L', 'unsigned: 0x9e3779b97f4a7c15')
says('x-559038737', '559038737', '0x21524111')
says('1000000007n', '1000000007n', 'a prime, the usual modulus in programming contests')
says('-2147483648', '-2147483648', 'the smallest signed 32-bit integer')
says('MAX = 0x7fffffff', '0x7fffffff', 'decimal: 2,147,483,647')
says('-65537', '65537', '0x10001')
says('x * 0xCCCCCCCDu >> 35', '0xCCCCCCCDu', 'compilers multiply by this instead of dividing by 10 (or 5, 20 and so on)')
says('imul rdx, 3435973837', '3435973837', 'compilers multiply by this instead of dividing by 10 (or 5, 20 and so on)')
says('x * -858993459', '-858993459', 'unsigned: 0xcccccccd')
says('K[1] = 0x71374491', '0x71374491', "means: number 2 in sha-256's table, taken from the cube root of 3")
says('0x428a2f98, 0x71374491', '0x428a2f98', "number 1 in sha-256's table, taken from the cube root of 2")
says('0x428a2f98, 0x71374491', '0x71374491', nil)
says('size = 5368709120', '5368709120', '5 GiB')
says('if (c == 0xFEFF)', '0xFEFF', 'the byte order mark, unicode text can start with it')
says('x & 0x33333333', '0x33333333', 'two bits on, two bits off, used to count the bits of a number')
says('color = 0x33333333', '0x33333333', 'dark gray')

-- decimals
says('float l = 0.2126 * r + 0.7152 * g + 0.0722 * b;', '0.7152', 'how much red, green and blue count for brightness in srgb and hd video (rec. 709)')
says('dot(c, vec3(.299, .587, .114))', '.114', 'how much red, green and blue count for brightness in jpeg and old tv (rec. 601)')
says('fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453)', '43758.5453', 'from the one-line random function that shaders copy from each other')
says('c <= 0.04045 ? c / 12.92 : x', '12.92', 'from the formula between srgb and linear light')
says('N = 6.02214076e23', '6.02214076e23', "avogadro's number, how many particles a mole has")
says('k = 1.38e-23', '1.38e-23', "boltzmann's constant, turns temperature into energy")
says('p = [676.5203681218851, -1259.1392167224028]', '1259.1392167224028', 'from the lanczos approximation of the gamma function')
says('x * 3.14159', '3.14159', 'pi')
says('x * 3.1415927f', '3.1415927f', 'pi')
says('x * 6.2831855f', '6.2831855f', '2 * pi, a full circle in radians')
says('x * 0.70710677f', '0.70710677f', '1 / sqrt(2), also the sine and cosine of 45 degrees')
says('x * 1.7976931348623157e+308', '1.7976931348623157e+308', 'the largest 64-bit float')
says('a = 299792458.0;', '299792458.0', 'the speed of light in meters per second')
says('x / 4294967296.0f', '4294967296.0f', '2^32, one more than an unsigned 32-bit integer can hold')
says('3.14', '3.14', 'pi', asked)
says('r = y + 1.793 * v; // yuv', '1.793', 'turns video colors (yuv) into red, green and blue')
says('distance = duration * 0.034 / 2;', '0.034', 'how far sound gets in a microsecond, in centimeters, or half of that for an echo')
says('dir * 0.7071', '0.7071', '1 / sqrt(2). in games it keeps diagonal moves from being faster')
says('lbs = kg * 2.2', '2.2', 'a kilogram in pounds')
for _, line in ipairs({
  'cost: 12.92', 'price: 39.37', 'v = 0.034', 'took 1.852 ms', 'x = 14.7', 'v1.4142.0', 'weight: 2.2 kg', 'eps = 0.000001', 'x = 1.0000001', 'min(x, 0.9999999)', '1.7976931348623157e+309', '0.0 .0 0.5f',
  'x[::-1]', 'a[::2] + b[1::2]', 'np_floats[:, :, ::1] bx', 'has this form in 2D::', 'np.ones(1 * 4 * 8 * 9)', 'x = 2 * 3 * 4;',
  'chmod(1.0640)', 'return hi.x / 255.0;', 'status = 0.404', '20161209:0500,-0.86', '[node unique_id=1615142350]', '{"userId": 1615142350}',
  '123456789.123456789e+123456789', 'cdef Py_ssize_t [::1] histo', 'RandomState(3086985977)',
  '0.6666666666666666', 'x = 0.1666666667', 'createCanvas(100, 100, P2D)',
}) do
  says(line)
end
says('6.02e+23', '23', nil)
says('::1 localhost', '::1', 'loopback, this machine')
says('http://[::1]:3000', '::1', 'loopback, this machine')
says('listen [::1];', '::1', 'loopback, this machine')
says('"exp": 4102444799', '4102444799', '2099-12-31 23:59:59 UTC')
says("app.listen(80, '::')", '::', 'every address of this machine, when listening')
says('cron: * 4 * 8 *', '* 4 * 8 *', 'every minute from 04:00 to 04:59, in august')
says('retention: P7D', 'P7D', '7 days')
says('valid = 1767225600', '1767225600', '2026-01-01 00:00:00 UTC')

-- numbers
says('n = 86399', '86399', 'hex: 0x1517f')
says('x = 7 * 11 * 13', '7 * 11 * 13', '1,001')
says('size = 10 << 20', '10 << 20', '10 MiB')
says('limits: { fileSize: 5 * 1024 * 1024 }', '5 * 1024 * 1024', 'in bytes: 5,242,880')
says('client_max_body_size 10485760;', '10485760', '10 MiB')
says('resize(1024 * 768)', '1024 * 768', '786,432')
says('0x4c4f4721', '0x4c4f4721', 'as text: "LOG!", or "!GOL" in the other byte order')
says('0x3dcccccd', '0x3dcccccd', 'as a float: 0.1')
says('0xbf800000', '0xbf800000', 'as a float: -1.0')
says('0x3ff8000000000000', '0x3ff8000000000000', 'as a float: 1.5')
says('0b1010', '0b1010', '10')
says('0xffff_ffff_ffff_fffe', '0xffff_ffff_ffff_fffe', '18,446,744,073,709,551,614')
says('0..65535', '65535', 'hex: 0xffff')
says('id = 9007199254740993', '9007199254740993', 'javascript: turns it into 9007199254740992')
says('id = 1541815603606036480', '1541815603606036480', 'hex: 0x1565a11f6217a000', { now = 0 })
says('18446744073709551614', '18446744073709551614', 'hex: 0xfffffffffffffffe')
says('memory: 128Mi', '128Mi', '134,217,728 bytes')
says('~1.5 gb', '1.5 gb', 'is: 1,500,000,000 bytes, the same as 1.40 GiB')
says('took 1 KB', '1 KB', 'is: 1,000 bytes')
says('took 0.0 MB', '0.0 MB', 'is: 0 bytes')
for _, line in ipairs({ '3.7', 'v1.2.3', '100px', 'foo_12', '.5' }) do
  check(line .. ' is not a whole number', #hits(line), 0)
end

-- time
says('"iat": 1767225600', '1767225600', '2026-01-01 00:00:00 UTC')
says('1767225600123', '1767225600123', 'utc: thu 2026-01-01 00:00:00.123 UTC')
says('1767225600.5', '1767225600.5', 'utc: thu 2026-01-01 00:00:00.5 UTC')
says('ts_ns = 1767225600123456789', '1767225600123456789', 'utc: thu 2026-01-01 00:00:00.123456789 UTC')
says('call 0612345678', '0612345678', '0x247fa74e')
says('2026-12-22', '2026-12-22', 'day: tuesday, week 52')
says('2027-01-01', '2027-01-01', 'day: friday, week 53')
says('2026-02-30', '2026-02-30', "doesn't exist, february 2026 has 28 days")
says('2026-12-22T18:03:00+05:30', '2026-12-22T18:03:00+05:30', 'unix: 1797942780')
says('2026-12-22 18:03:00.25Z', '2026-12-22 18:03:00.25Z', 'utc: tue 2026-12-22 18:03:00.25 UTC')
says('Expires: Tue, 22 Dec 2026 18:03:00 GMT', 'Tue, 22 Dec 2026 18:03:00 GMT', 'unix: 1797962580')
says('- - [22/Dec/2026:18:03:00 -0800] "GET', '22/Dec/2026:18:03:00 -0800', 'unix: 1797991380')
says('X-Amz-Date: 20261222T180300Z', '20261222T180300Z', 'unix: 1797962580')
says('P1DT12H', 'P1DT12H', '1 day 12 hours')
says('PT0.5S', 'PT0.5S', '0.5 seconds')
says('P1Y2M', 'P1Y2M', '1 year 2 months')
says('renewBefore: 2160h', '2160h', '90 days')
says('0001-02-03 04:05:06', '0001-02-03 04:05:06', 'day: saturday')
says('size = 1073741824', '1073741824', '1 GiB')
for _, line in ipairs({ '2026-12-222', '2026-13-01', 'PDT', 'P2', 'PT', '12h', '%.200s', '1000000000', '1099511627776', 'x = -1633269601' }) do
  says(line)
end
check('60 days', time.span(60 * 86400), '2 months')
check('a year', time.span(365 * 86400), '1 year')
check('years', time.span(1000 * 86400), '2.7 years')
check('hours', time.span(3 * 3600 + 125), '3 hours 2 minutes')

says('Cache-Control: public, max-age=31536000', '31536000', '365 days')

-- cache-control directives: only after the header name, case-insensitive, in any position of the list
says('Cache-Control: no-cache', 'no-cache', 'may be stored, but the browser has to ask the server before it uses it')
says('add_header Cache-Control "public, immutable";', 'immutable', "it never changes, so the browser doesn't ask for it again")
says('private int x;', nil)
says('Cache-Control: no-store', 'no-store', 'no cache may store a copy, not even the browser itself')
says('Cache-Control: private, max-age=600', 'private', "only the user's own browser may cache this, shared caches like proxies or cdns must not")
says('Cache-Control: public, must-revalidate', 'public', 'shared caches like proxies and cdns may store this, not only the browser')
says('Cache-Control: must-revalidate, max-age=60', 'must-revalidate', 'can be reused while fresh, but once expired it has to check with the server first')
says('Cache-Control: s-maxage=600', 's-maxage', 'how long shared caches like proxies and cdns may keep this, in seconds')
says('Cache-Control: s-maxage=600', '600', '10 minutes')
says('Cache-Control: stale-while-revalidate=60', 'stale-while-revalidate', 'serve the old copy for this many seconds after it expires while getting a new one')
says('Cache-Control: stale-while-revalidate=60', '60', '1 minute')
says('Cache-Control: NO-CACHE', 'NO-CACHE', 'may be stored, but the browser has to ask the server before it uses it')
says('res.setHeader("Cache-Control", "no-store, private")', 'private', "only the user's own browser may cache this, shared caches like proxies or cdns must not")
says("headers['Cache-Control'] = 'public, no-cache'", 'no-cache', 'may be stored, but the browser has to ask the server before it uses it')
check('only the quoted cache-control value is read', vim.tbl_map(function(h)
  return h.text
end, vim.tbl_filter(function(h)
  return h.answer.title == 'http cache'
end, hits('Cache-Control: "no-cache" ; private class Public {}'))), { 'no-cache' })
says('Cache-Control: no-cache="Set-Cookie"', 'no-cache', 'may be stored, but the browser has to ask the server before it uses it')
says('public class User {}', nil)
says('you can set cache-control to public', nil)
says('cache-control header explains caching', nil)
says('"expires_in": 3599', '3599', '59 minutes 59 seconds')
says('ttl = 300', '300', '5 minutes')
says('sleep 300', '300', '5 minutes')
says('proxy_read_timeout 300;', '300', '5 minutes')
says('timeout: 3600', '3600', '1 hour')
says('timeout: 300_000', '300_000', '5 minutes')
says('timeout: 3600000', '3600000', 'unit: milliseconds')
says("res.cookie('a', b, { maxAge: 900000 })", '900000', '15 minutes')
says('maxAge: 2592000', '2592000', '30 days')
says('const DAY = 86400000', '86400000', '1 day')
says('setTimeout(() => poll(), 60000)', '60000', '1 minute')
says('}, 300000)', '300000', '5 minutes')
says('maxAge: 60 * 60 * 24 * 7', '60 * 60 * 24 * 7', 'seconds: 604,800')
says('staleTime: 5 * 60 * 1000', '5 * 60 * 1000', '5 minutes')
for _, line in ipairs({
  'duration: 300', 'interval: 1000', 'page: 3600', 'year: 1800', 'cache_size = 3600', 'retention_in_days = 90', 'id = 86400', 'minutes * 60 * 1000',
}) do
  says(line)
end

-- cron
local function runs(text, want, opts)
  says(text, text, want, vim.tbl_extend('force', { ft = 'crontab' }, opts or {}))
end
runs('* * * * *', 'every minute')
runs('*/15 9-17 * * 1-5', 'every 15 minutes from 09:00 to 17:45, monday to friday')
runs('0 9 * * mon', 'at 09:00 every monday')
runs('30 6 1,15 * *', 'at 06:30 on the 1st and 15th of every month')
runs('0 0 13 * 5', 'at 00:00 on the 13th, and also every friday')
runs('0 0 1 1 *', 'at 00:00 on january 1st')
runs('0 */2 * * *', 'every 2 hours')
runs('* */2 * * *', 'every minute, but only in every 2nd hour from midnight')
runs('0-10 * * * *', 'every hour from :00 to :10')
runs('0 0 * * 6,7', 'at 00:00, saturday and sunday')
runs('*/90 * * * *', "careful: */90 starts over every hour, so it's the same as 0")
runs('0 0 31 2 *', 'next: never, that date does not exist')
runs('@daily', 'at 00:00 every day')
runs('@reboot', 'once, each time the machine starts')
runs('0 0 12 * * ?', 'at 12:00 every day')
says("- cron: '0 12 * * 1'", '0 12 * * 1', 'next (utc): mon 2026-12-28 12:00, in 5 days', { path = '/x/.github/workflows/a.yml' })
says("- cron: '0 12 * * 1'", '0 12 * * 1', 'clock: the one of America/New_York', {
  path = '/x/.github/workflows/a.yml',
  lines = function()
    return { 'schedule:', "- cron: '0 12 * * 1'", '  timezone: "America/New_York"' }
  end,
})
says('rate or cron(0 12 ? * MON-FRI *)', 'cron(0 12 ? * MON-FRI *)', 'at 12:00, monday to friday')
says('int y = a * b * c;')
says('60 5 * * * cron')
-- a 29 february that's a sunday, with 2100 in between
local leap = cron.next(assert(cron.parse('0 0 29 2 */7')), time.days(2089, 1, 1), 0, 1)
check('leap days', { time.date(leap[1].days) }, { 2128, 2, 29 })
says("cron.schedule('*/5 * * * *', job)", '*/5 * * * *', 'every 5 minutes')
-- days and weekdays together. most need one of them to fit, and some need both
local either, both = 'at 09:00 on the 1st to 7th, and also every monday', 'at 09:00 every monday, but only on day 1 to 7 of the month'
says('0 9 1-7 * 1', '0 9 1-7 * 1', either, asked)
says('0 9 1-7 * 1', '0 9 1-7 * 1', 'careful: it runs when either the day or the weekday fits. for only the first monday, write */31,1-7', asked)
says('0 9 1-7,15-21 * 1', '0 9 1-7,15-21 * 1', 'careful: it runs when either the day or the weekday fits. for only the first and third monday, write */31,1-7,15-21', asked)
says('0 9 8-14 * 1-5', '0 9 8-14 * 1-5', 'careful: it runs when either the day or the weekday fits. for only monday to friday of these days, the job has to look at the date itself', asked)
says('0 9 */31,1-7 * 1', '0 9 */31,1-7 * 1', both, asked)
says('schedule: "0 9 */100,1-7 * 1"', '0 9 */100,1-7 * 1', either, { path = '/x/job.yaml', lines = function() return { 'kind: CronJob' } end })
says('@Scheduled(cron = "0 0 9 1-7 * 1")', '0 0 9 1-7 * 1', both, { path = '/x/Jobs.java' })
says("cron('0 9 1-7 * 1')", '0 9 1-7 * 1', both, { path = '/x/Jenkinsfile' })
says('"schedule": ["0 9 1-7 * 1"]', '0 9 1-7 * 1', both, { path = '/x/renovate.json' })
says("cron.schedule('0 9 1-7 * 1', job)", '0 9 1-7 * 1', both, { path = '/x/a.js', lines = function() return { "import cron from 'node-cron'" } end })
says("CronTrigger.from_crontab('0 9 * * 0')", '0 9 * * 0', 'at 09:00 every monday')
says('"0 5 * * * *".to_owned()', '0 5 * * * *', 'every hour at :05')
says('{"cron": "0 0 * * 0"}', '0 0 * * 0', 'at 00:00 every sunday')
for text, want in pairs({
  ['Mon..Fri 09:00'] = 'at 09:00, monday to friday',
  ['*-*-* 04:00:00'] = 'at 04:00 every day',
  ['*-*-01 00:00:00'] = 'at 00:00 on the 1st of every month',
  ['Mon *-*-1..7 04:00'] = 'at 04:00 every monday, but only on day 1 to 7 of the month',
  ['*:0/15'] = 'every 15 minutes',
  ['*:*:0/10'] = 'every 10 seconds',
  ['Sat,Sun 20:00'] = 'at 20:00, saturday and sunday',
  ['*-*-* 00/6:00:00'] = 'every 6 hours',
  weekly = 'at 00:00 every monday',
  quarterly = 'at 00:00 on the 1st, in january, april, july and october',
}) do
  says('OnCalendar=' .. text, text, want)
end
says('OnCalendar=*-*-* 03:30 Europe/Berlin', '*-*-* 03:30 Europe/Berlin', 'clock: the one of Europe/Berlin')
says('OnCalendar=*-*-* 03:30 UTC', '*-*-* 03:30 UTC', 'next (utc): wed 2026-12-23 03:30, in 9 hours 30 minutes')
says('systemd-run --on-calendar="Mon 09:00" x', 'Mon 09:00', 'at 09:00 every monday')
says('Mon..Fri 09:00', 'Mon..Fri 09:00', 'at 09:00, monday to friday', asked)
says('OnCalendar=nonsense', nil)

-- ids
says('017F22E2-79B0-7CC3-98C4-DC0C0C07398F', '017F22E2-79B0-7CC3-98C4-DC0C0C07398F', '2022-02-22 19:22:22 UTC')
says('C232AB00-9414-11EC-B3C8-9F6BDECED846', 'C232AB00-9414-11EC-B3C8-9F6BDECED846', '2022-02-22 19:22:22 UTC')
says('1EC9414C-232A-6B00-B3C8-9F6BDECED846', '1EC9414C-232A-6B00-B3C8-9F6BDECED846', '2022-02-22 19:22:22 UTC')
says('f47ac10b-58cc-4372-a567-0e02b2c3d479', 'f47ac10b-58cc-4372-a567-0e02b2c3d479', 'version: 4, random')
says('01ARZ3NDEKTSV4RRFFQ69G5FAV', '01ARZ3NDEKTSV4RRFFQ69G5FAV', 'utc: sat 2016-07-30 23:54:10.259 UTC')
says('7ZZZZZZZZZZZZZZZZZZZZZZZZZ')
says('507f1f77bcf86cd799439011', '507f1f77bcf86cd799439011', '2012-10-17 21:13:27 UTC')
says('discord 175928847299117063', '175928847299117063', 'discord: 2016-04-30 11:18:25 UTC, 10.6 years ago')
says('x.com/a/status/1541815603606036480', '1541815603606036480', 'x (twitter): 2022-06-28 16:07:40 UTC, 4.5 years ago')
check('19 digits could be an id, a time or a number', #hits('1541815603606036480'), 3)
local jwt = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIiwibmFtZSI6IkpvaG4gRG9lIiwiaWF0IjoxNTE2MjM5MDIyfQ'
  .. '.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c'
says('Bearer ' .. jwt, jwt, 'issued: 2018-01-18 01:30:22 UTC, 8.9 years ago')

-- network
says('10.0.3.7/22', '10.0.3.7/22', 'network: 10.0.0.0/22')
says('10.0.0.0/22', '10.0.0.0/22', '10.0.0.0 to 10.0.3.255')
says('0.0.0.0/0', '0.0.0.0/0', 'kind: every ipv4 address there is')
says('255.255.252.0', '255.255.252.0', '/22')
says('169.254.169.254', '169.254.169.254', 'link-local, where cloud machines ask for their metadata')
says('fe80::1', 'fe80::1', 'link-local, only works inside one network')
says('fd00::/8', 'fd00::/8', 'kind: private (unique local)')
says('2001:db8:abcd:12::/56', '2001:db8:abcd:12::/56', 'networks: 256 of size /64')
says('::ffff:10.0.0.1', '::ffff:10.0.0.1', 'ipv4: 10.0.0.1, private')
says('listen [::]:80', '::', 'every address of this machine, when listening')
says('tcp://localhost:5432/x', '5432', 'postgres')
says('DB_PORT=6379', '6379', 'redis and valkey')
says('"GET / HTTP/1.1" 499 0', '499', 'the client hung up before the answer (nginx)')
says('ports: "5432:5432"', '5432', 'postgres')
for _, line in ipairs({ '1.2.3.4.5', '256.1.1.1', '10.0.0.0/33', 'a::b', 'std::cout', '12:30:45', '5432 rows', '22:15:30', 'main.py:80' }) do
  says(line)
end
says('link/ether 02:42:ac:11:00:02', '02:42:ac:11:00:02', 'ip: 172.17.0.2')
says('b8-27-eb-12-34-56', 'b8-27-eb-12-34-56', 'a raspberry pi')
says('ff:ff:ff:ff:ff:ff', 'ff:ff:ff:ff:ff:ff', 'everyone on the local network (broadcast)')
says('01:00:5e:00:00:fb', '01:00:5e:00:00:fb', 'every device that can be found like name.local (mdns)')
says('md5 aa:bb:cc:dd:ee:ff:00:11:22:33:44:55:66:77:88:99', nil)
says('MAC=ff:ff:ff:ff:ff:ff:52:54:00:12:34:56:08:00 SRC=10.0.2.2', 'ff:ff:ff:ff:ff:ff:52:54:00:12:34:56:08:00', 'from: 52:54:00:12:34:56, a virtual machine in qemu or kvm')
says('nameserver 127.0.0.53', '127.0.0.53', "loopback, systemd's dns")
says('HTTP 529', '529', 'overloaded, try again later')

-- files
says('open(path, O_CREAT, 0644)', '0644', 'rw-r--r--')
says('chmod 4755 bin', '4755', 'setuid: runs as its owner')
says('chmod 4755 bin', '4755', 'rwsr-xr-x')
says('chmod 1666 x', '1666', 'rw-rw-rwT')
says('chmod 750 bin', '750', 'others: nothing')
says('drwxrwxrwt  9 root', 'drwxrwxrwt', '1777')
says('umask 022', '022', 'files 644, folders 755')
says('mode: 33188,', '33188', 'type: file')
says('chmod 077 x', '077', 'owner: nothing')
says('RUN chmod +x /entrypoint.sh', '+x', 'means: everyone can run it too')
says('chmod -R u=rwX,go-w /srv', 'u=rwX,go-w', "go-w: the group and others can't write anymore")
says('chmod g+s dir', 'g+s', 'means: runs as its group. new files in a folder get that group')
says('os.system("chmod -x " + path)', '-x', 'means: nobody can run it anymore')
says('-rw-r--r-- 1 root root', '-rw-r--r--', 'owner: read, write')
says('os.umask(0o022)', '0o022', 'files 644, folders 755')
says('st_mode & 0o700 & ~umask', '0o700', 'rwx------')
says('index 0000000..e69de29 100644', '100644', 'a normal file')
says('"^18.2.0"', '^18.2.0', '>=18.2.0 <19.0.0')
says('"^0.2.3"', '^0.2.3', '>=0.2.3 <0.3.0')
says('"^0.0.3"', '^0.0.3', '>=0.0.3 <0.0.4')
says('"~1.2"', '~1.2', '>=1.2.0 <1.3.0')
says('gem "rails", "~> 7.1"', '~> 7.1', '>=7.1.0 <8.0.0')
says('"~1.2"', '~1.2', '>=1.2.0 <2.0.0', { path = '/x/composer.json' })
says('requests ~= 2.4', '~= 2.4', '>=2.4.0 <3.0.0')
for _, line in ipairs({ 'x^2', '~200 users', '0001', 'the 755 model', 'if x ~= 0 then', '{x:^20}', 'mode = buf[100:108]', 'date +0600' }) do
  says(line)
end
says('00000000: 8950 4e47 0d0a 1a0a 0000 000d 4948 4452  .PNG........IHDR', '8950 4e47 0d0a 1a0a 0000 000d 4948 4452', 'a png image')
says('00000000  cf fa ed fe 0c 00 00 01  00 00 00 00 02 00 00 00', 'cf fa ed fe 0c 00 00 01', 'a 64-bit mac program')
says('1f 8b 08', '1f 8b 08', 'a gzip file', asked)
says('dead beef', nil)

says('defaultMode: 420', '420', 'rw-r--r--')
says('"mode": 493,', '493', 'same as: 0755, rwxr-xr-x')
says('install -Dm755 whatis "$pkgdir/usr/bin/whatis"', '755', 'rwxr-xr-x')
says('mode: 404', nil)
-- text
says('q=a%20b%26c', 'q=a%20b%26c', 'q=a b&c')
says('password: cGFzc3dvcmQxMjM=', 'cGFzc3dvcmQxMjM=', 'password123')
says('data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ', 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ', 'a png image')
says([[\033[1;38;5;208m]], [[\033[1;38;5;208m]], 'bold, text in color 208 (#ff8700)')
says([[\e[1;31;44m]], [[\e[1;31;44m]], 'bold, red text, blue background')
says([[\e[97;101m]], [[\e[97;101m]], 'bright white text, bright red background')
says([[\e[4:3m]], [[\e[4:3m]], 'curly underline')
says([[\e[4:3;58:2::255:0:0m]], [[\e[4:3;58:2::255:0:0m]], 'curly underline, underline in #ff0000')
says([[\e[38:2::255:135:0m]], [[\e[38:2::255:135:0m]], 'text in #ff8700')
says([[\e[m]], [[\e[m]], 'back to normal')
says([[\x1b[2K]], [[\x1b[2K]], 'clear the line')
says([[printf '\033]0;%s\007']], [[\033]0;%s\007]], 'set the title of the window')
says([[\e]8;;https://example.com\e\\link\e]8;;\e\\]], [[\e]8;;https://example.com\e\\]], 'to: https://example.com')
says([[\e]8;;https://example.com\e\\link\e]8;;\e\\]], [[\e]8;;\e\\]], 'a link ends here')
says([[\x1b]52;c;aGVsbG8=\x07]], [[\x1b]52;c;aGVsbG8=\x07]], 'text: hello')
says([[\e]11;?\a]], [[\e]11;?\a]], 'ask which color the background has')
says([[\033[5 q]], [[\033[5 q]], 'make the cursor a blinking bar')
says([[\e[>1u]], [[\e[>1u]], 'turn on more exact keys (kitty)')
says([[\e(0qqq\e(B]], [[\e(0]], 'write letters as lines for boxes from here on')
says([[\e[1;24r]], [[\e[1;24r]], 'only scroll rows 1 to 24')
says([=[bindkey '^[[1;5C' forward-word]=], '^[[1;5C', 'ctrl + right arrow')
says([=[bindkey "^[[3~" delete-char]=], '^[[3~', 'delete')
says([["\e[A": history-search-backward]], [[\e[A]], 'up arrow')
says([[\e[A]], [[\e[A]], 'move up 1')
says([[if (key === '\u001b[Z') {]], [[\u001b[Z]], 'shift + tab')
says([[C:\e7\x]])
says('^[[31mERROR^[[0m', '^[[31m', 'red text')
says('ESC[1;31mERROR ESC[0m', 'ESC[1;31m', 'bold, red text')
says('^[]0;vim^G', '^[]0;vim^G', 'title: vim')
says('^[[1;5C', '^[[1;5C', 'ctrl + right arrow', asked)
says([[printf '\0337']], [[\0337]], 'remember where the cursor is and how text looks')
says([[printf '\033]9;4;%d;%d\007']], [[\033]9;4;%d;%d\007]], 'show how far something is')
for _, line in ipairs({
  [["\357\273\277"]], [[b'\n\027com.google.iam']], [["d\\e\\"]], '^[A-Z]+$', '^[[A-Z]', '^[78]', '^[]0-9]', '^[OP]', 'syn match key /^[a-z]/',
}) do
  says(line)
end
says([[/\Q$x\E(0|1)/]])
says("bindkey '^[[:space:]]' key")
says([[\e[?25l]], [[\e[?25l]], 'hide the cursor')
says([[\e[H]], [[\e[H]], 'go to the top left')
says([[\e[10;20H]], [[\e[10;20H]], 'go to row 10, column 20')
says([[\e[L]], [[\e[L]], 'insert 1 line')
says([[\e[3M]], [[\e[3M]], 'delete 3 lines')
says([[\027[1m]], [[\027[1m]], 'bold')
says([[\u200b]], [[\u200b]], 'zero width space')
says([[\x00]], [[\x00]], 'null')
says('a\194\160b', '\194\160', 'no-break space')
says([[\ud83d\ude00]], [[\ud83d\ude00]], 'code: U+1F600, 128512')
says([[\xe2\x82\xac]], [[\xe2\x82\xac]], '€')
says([[\x48\x69]], [[\x48\x69]], 'Hi')
says('sha256:e3b0c442', 'e3b0c442', 'sha-256 of nothing, so whatever got hashed was empty')
says('exit status 137', '137', 'stopped by signal 9: sigkill, often because memory ran out')
for _, line in ipairs({ '%5d %20s %2f', 'size=%5d', '+-%s%3d', 'i%20', '%APPDATA%', 'encryptedClientHello', 'some_long_identifier_name2', 'EXAMPLE' }) do
  says(line)
end

says('kill -s SIGTERM', 'SIGTERM', 'number: 15, or 143 as an exit code')
says('trap reload SIGUSR1', 'SIGUSR1', 'on macs: 30, or 158')
says('a&nbsp;b', '&nbsp;', 'no-break space')
says('%20', '%20', 'text: space', asked)
says('é', 'é', 'code: U+00E9, 233', asked)
for _, line in ipairs({ 'SIGFOO', '&foo;', 'a && b;', '100Mb', '5m', 'é', '10 k', '2pi', '2 pi / 3' }) do
  says(line)
end

-- date formats
says([[new SimpleDateFormat("yyyy-MM-dd HH:mm:ss")]], 'yyyy-MM-dd HH:mm:ss', 'like 2026-12-22 18:00:00', { ft = 'java' })
says([[f.dateFormat = "EEE, d MMM yyyy h:mm a"]], 'EEE, d MMM yyyy h:mm a', 'like Tue, 22 Dec 2026 6:00 PM', { ft = 'swift' })
says([[ofPattern("yyyy-MM-dd'T'HH:mm'Z'")]], "yyyy-MM-dd'T'HH:mm'Z'", "'Z': only the letter Z, so the time has to be in utc", { ft = 'kotlin' })
says([[moment(x).format('MMMM Do YYYY')]], 'MMMM Do YYYY', 'like December 22nd 2026', { ft = 'javascript' })
says([[format(new Date(), 'yyyy-MM-dd')]], 'yyyy-MM-dd', 'like 2026-12-22', { ft = 'typescript' })
says([[$"[{DateTime.Now:HH:mm:ss.fff}] {level}"]], 'HH:mm:ss.fff', 'like 18:00:00.123', { ft = 'cs' })
says([[d.ToString("yyyy-MM-ddTHH:mm:ssK")]], 'yyyy-MM-ddTHH:mm:ssK', 'like 2026-12-22T18:00:00Z', { ft = 'cs' })
says([[now.strftime("%Y-%m-%dT%H:%M:%SZ")]], '%Y-%m-%dT%H:%M:%SZ', 'like 2026-12-22T18:00:00Z', { ft = 'python' })
says([[f"report-{now:%Y-%m-%d}.csv"]], '%Y-%m-%d', 'like 2026-12-22', { ft = 'python' })
says([[os.date('!%H:%M')]], '!%H:%M', '!: in utc', { ft = 'lua' })
says([[tar czf backup-$(date +%Y%m%d-%H%M%S).tar.gz .]], '%Y%m%d-%H%M%S', 'like 20261222-180000', { ft = 'sh' })
says([[echo "$(date +%F\ %T) done"]], '%F\\ %T', 'like 2026-12-22 18:00:00', { ft = 'sh' })
says('now.format("%H:%M:%S.%f")', '%H:%M:%S.%f', 'like 18:00:00.123456789', { ft = 'rust' })
says('now.format("%H:%M:%S%.3f")', '%H:%M:%S%.3f', 'like 18:00:00.123', { ft = 'rust' })
says('now.strftime("%H:%M:%S.%f")', '%H:%M:%S.%f', 'like 18:00:00.123456', { ft = 'python' })
says([[echo "$(date '+%F %T') done"]], '%F %T', '%F: the same as %Y-%m-%d', { ft = 'sh' })
says([[git log --date=format:'%Y-%m-%d' --pretty=format:'%H %an %ad']], '%Y-%m-%d', 'like 2026-12-22', { ft = 'sh' })
says([[Local::now().format("%H:%M:%S%.3f")]], '%H:%M:%S%.3f', 'like 18:00:00.123', { ft = 'rust' })
says([[DATE_FORMAT(created, '%Y-%m-%d %H:%i')]], '%Y-%m-%d %H:%i', 'like 2026-12-22 18:00', { ft = 'sql' })
says([[to_char(created_at, 'Mon DD, HH24:MI')]], 'Mon DD, HH24:MI', 'like Dec 22, 18:00', { ft = 'sql' })
says([[$s = date('D, d M Y H:i', $t);]], 'D, d M Y H:i', 'like Tue, 22 Dec 2026 18:00', { ft = 'php' })
says([[{{ x|date:"d/m/Y" }}]], 'd/m/Y', 'like 22/12/2026', { ft = 'htmldjango' })
says([[{{ page.date | date: "%b %-d, %Y" }}]], '%b %-d, %Y', 'like Dec 22, 2026', { ft = 'html' })
says([[t.Format("2006-01-02 15:04")]], '2006-01-02 15:04', 'like 2026-12-22 18:00', { ft = 'go' })
says([[<pattern>%d{HH:mm:ss.SSS} [%thread] %msg%n</pattern>]], 'HH:mm:ss.SSS', 'like 18:00:00.123', { ft = 'xml' })
says('dateTimePattern: dd/MMM/yyyy:HH:mm:ss Z', 'dd/MMM/yyyy:HH:mm:ss Z', 'like 22/Dec/2026:18:00:00 +0000', { ft = 'yaml' })
says('YYYY-MM-DD', 'YYYY-MM-DD', 'like 2026-12-22', asked)
says('%Y-%m-%d', '%Y-%m-%d', 'like 2026-12-22', asked)
says('2006-01-02 15:04', '2006-01-02 15:04', 'like 2026-12-22 18:00', asked)
for _, case in ipairs({
  { [[print("%d %s: %5.2f" % (a, b, c))]], 'python' }, { [[String m = "the days and months, e.g. dd";]], 'java' },
  { [[assertEquals("Sam", "MM", "mama", "dd-mama");]], 'java' }, { [[el.classList.add('dd-menu', 'mm-open')]], 'javascript' }, { [[y = 'm/s']], 'javascript' },
  { [[x = `w-[200px]`, u = 'wss://' + host]], 'typescript' }, { [[$x->format('json')]], 'php' }, { [[n.ToString("d2") + n.ToString("X8")]], 'cs' },
  { [[SimpleDateFormat("MMM d, $timePattern", locale)]], 'kotlin' }, { [[vim.o.statusline = '%f %m%r%h%w %y %H']], 'lua' }, { [[fmt.Printf("%T %d %s %x", a, b)]], 'go' },
}) do
  local dates = vim.tbl_filter(function(hit)
    return hit.answer.title:find('^date') ~= nil
  end, hits(case[1], { ft = case[2] }))
  check('no date in ' .. case[1], dates, {})
end
local dates = require('whatis.dates')
local new_year = {
  { 'YYYY-MM-dd', 'java', '2026-12-26', '2027-12-27', '2027-01-01' }, { 'yyyy-MM-dd', 'java', '2026-12-26', '2026-12-27', '2027-01-01' },
  { 'GGGG-[W]WW-E', 'moment', '2026-W52-6', '2026-W52-7', '2026-W53-5' }, { '%G-W%V-%u', 'strftime', '2026-W52-6', '2026-W52-7', '2026-W53-5' },
  { 'o-\\WW', 'php', '2026-W52', '2026-W52', '2026-W53' }, { '%y/%j %U %W', 'strftime', '26/360 51 51', '26/361 52 51', '27/001 00 00' },
}
for _, case in ipairs(new_year) do
  for n, day in ipairs({ time.utc(2026, 12, 26), time.utc(2026, 12, 27), time.utc(2027, 1, 1) }) do
    check(case[1] .. ' on day ' .. n, dates.write(case[1], case[2], day, true), case[2 + n])
  end
end
check('weeks in mysql', dates.write('%X %V, %x %v, %U %u', 'mysql', time.utc(1999, 1, 1), true), '1998 52, 1998 53, 00 00')
local function mistake(family, text, want)
  local got = dates.careful(text, family)
  check(text .. ' (' .. family .. ')', got and got:match('^(.-)%.? ') .. ' > ' .. got:match('(%S+)$'), want)
end
for _, case in ipairs({
  { 'java', 'YYYY-MM-dd', 'YYYY > yyyy' }, { 'java', 'yyyy-mm-dd', 'mm > MM' }, { 'java', 'yyyy-MM-dd HH:MM', 'MM > mm' }, { 'java', 'yyyy-MM-DD', 'DD > dd' },
  { 'java', 'HH:mm:ss.sss', 'sss > SSS' }, { 'java', "YYYY-'W'ww" }, { 'java', 'yyyy-MM-dd HH:mm:ss.SSS' }, { 'java', 'hh:mm a' }, { 'java', 'yyyyMMddHHmmss' },
  { 'moment', 'YYYY-MM-dd', 'dd > DD' }, { 'moment', 'HH:mm:ss.sss', 'sss > SSS' }, { 'moment', 'dd, MMM D' }, { 'dotnet', 'yyyy-mm-dd', 'mm > MM' },
  { 'dotnet', 'HH:mm:ss.fff' }, { 'php', 'Y-m-d H:m:s', 'm > i' }, { 'php', 'Y-m-d\\TH:i:sP' }, { 'sql', 'YYYY-MM-DD HH24:MM', 'MM > MI' },
  { 'strftime', '%Y-%M-%d', '%M > %m' }, { 'strftime', '%H:%m', '%m > %M' }, { 'strftime', '%G-%m-%d', '%G > %Y' }, { 'strftime', '%G-W%V' },
  { 'go', '2006-01-02 15:04:05' }, { 'mysql', '%Y-%m-%d %H:%i:%s' },
}) do
  mistake(case[1], case[2], case[3])
end

-- regular expressions
says([[re.match(r'^(\d{3})-(\d{4})$', s)]], [[^(\d{3})-(\d{4})$]], 'like 123-4567')
says([[Pattern.compile("^\\w+@\\w+\\.com$")]], [[^\\w+@\\w+\\.com$]], 'like abc@def.com', { ft = 'java' })
says([[if (/^#[0-9a-f]{6}$/i.test(color)) {]], '/^#[0-9a-f]{6}$/i', 'like #3f9a1c', { ft = 'javascript' })
says([[if (/^#[0-9a-f]{6}$/i.test(color)) {]], '/^#[0-9a-f]{6}$/i', 'i: upper and lower case are the same', { ft = 'javascript' })
says([[line =~ /^v(\d+)/]], [[/^v(\d+)/]], 'like v123', { ft = 'ruby' })
says([[preg_match('/^\d+$/m', $s)]], [[^\d+$]], 'like 123', { ft = 'php' })
says([=[if [[ $v =~ ^[0-9]+\.[0-9]+$ ]]; then]=], [[^[0-9]+\.[0-9]+$]], 'like 123.456', { ft = 'sh' })
says([[location ~* \.(gif|jpe?g|png)$ {]], [[\.(gif|jpe?g|png)$]], 'like .gif')
says([[grep -E '(foo|bar)+' x]], '(foo|bar)+', 'like foo', { ft = 'sh' })
says([[grep 'a+\|b' x]], [[a+\|b]], 'like a+', { ft = 'sh' })
says([[sed 's/^v//' x]], 's/^v//', 'becomes: nothing, so it gets removed', { ft = 'sh' })
says([[sed -E 's/([a-z]+)[0-9]/\1/g' x]], [[s/([a-z]+)[0-9]/\1/g]], 'like abc1', { ft = 'sh' })
says([[auto r = R"(\d+-\d+)";]], [[\d+-\d+]], 'like 123-456', { ft = 'cpp' })
says([[name:match('^%s*(%w+)')]], '^%s*(%w+)', 'like abc', { ft = 'lua' })
says([[^(?:\+1)?\d{3}$]], [[^(?:\+1)?\d{3}$]], 'like +1123', asked)
says([[^((25[0-5]|(2[0-4]|1\d|[1-9]|)\d)\.?\b){4}$]], [[^((25[0-5]|(2[0-4]|1\d|[1-9]|)\d)\.?\b){4}$]], 'like 251.252.253.254', asked)
says("sed 's/[^,]*,//'", 's/[^,]*,//', 'like abc,', asked)
says('s/a+/b/g', 's/a+/b/g', 'becomes: b', asked)
says([["id":"(\d+)","name"]], [["id":"(\d+)","name"]], 'like "id":"123","name"', asked)
says('"pattern": "^[A-z]+$"', '^[A-z]+$', 'careful: A-z also has [ \\ ] ^ _ and `, A-Za-z only has letters')
says([[re.search("^www.example.com$", s)]], '^www.example.com$', 'careful: the . before com fits any character, \\. is only a dot')
says([[re.search(r"^(\w+)+$", s)]], [[^(\w+)+$]], 'careful: (\\w+)+ repeats something that repeats. a long text that almost fits can take forever')
says([[regexp.MustCompile(`^(\w+)+$`)]], [[^(\w+)+$]], 'like abc', { ft = 'go' })
for _, case in ipairs({
  { [["C:\dir\write\*.txt"]] }, { [[grep "^$name=" x]], 'sh' }, { [[x = a / b * (c + d) / 2]], 'javascript' }, { '// see /^a+b/ and so on', 'c' },
  { [[s:find('(x)', 1, true)]], 'lua' }, { [[ls src/**/*.(js|ts)]], 'sh' },
  { [[print("%d (%s)")]] },
}) do
  says(case[1], nil, nil, { ft = case[2] })
end
for _, line in ipairs({ [[echo "$(basename "$x")" | tr -d '[:space:]']], [[sort -k 2 (see man)]] }) do
  check(line, vim.tbl_filter(function(hit) return hit.answer.title == 'regex' end, hits(line, { ft = 'sh' })), {})
end
local regex = require('whatis.regex')
local function reads(text, want, sort)
  local tree = regex.read(text, sort)
  check(text, tree and vim.tbl_map(function(r) return r[1] .. ': ' .. r[2] end, regex.rows(tree)), want)
end
reads([[^(?<name>[\w.-]+)@(\w+\.)+com$]], {
  '^: the start', '(?<name>[\\w.-]+): 1 or more of: letters, digits, - . _ (group "name")', '@: "@"',
  '(\\w+\\.)+: 1 or more times: 1 or more letters, digits or "_", then "." (group 2)', 'com: "com"', '$: the end',
})
reads([[\.(gif|jpe?g|png)$]], { '\\.: "."', '(gif|jpe?g|png): "gif", "jpg", "jpeg" or "png" (group 1)', '$: the end' })
reads([=[[^"\\]*?\s]=], { [=[[^"\\]*?: 0 or more characters except: " \, as few as possible]=], '\\s: a whitespace character' })
reads([[(?=.*\d)(?!.*pass).{8,}]], {
  '(?=.*\\d): only if there is a digit further on', '(?!.*pass): only if there isn\'t "pass" further on', '.{8,}: 8 or more characters',
})
reads([[(["']).*?\1]], { [[(["']): '"' or "'" (group 1)]], '.*?: anything, as little as possible', '\\1: the same as group 1' })
reads('%f[%w]%d+%b()', { '%f[%w]: where letters or digits start', '%d+: 1 or more digits', '%b(): from "(" to the ")" that closes it' }, 'lua')
reads([[\(a\|b\)\{2\}c+]], { '\\(a\\|b\\)\\{2\\}: 2 times: "a" or "b" (group 1)', 'c+: "c+"' }, 'basic')
for _, text in ipairs({ '(', ')', 'a**', '[a', '*.js', '(?', '[z-a]', 'a{3,1}', '\\' }) do
  reads(text, nil)
end
-- every example has to fit, and the same pattern has to read the same each time
for text, want in pairs({
  [ [[\d{4}-\d{2}]] ] = '1234-56', [ [[^(?=.*[A-Z])(?=.*\d).{8,}$]] ] = 'Abcdef1!', [ [[(a|b)\1]] ] = 'aa', [ [[\p{Lu}\w+]] ] = 'Abcd',
  [ [=[[^\w\s]+]=] ] = '!', [ [[x{3}|y]] ] = 'xxx', [ [[(?<!a)b]] ] = 'b', [ [=[[\u4e00-\u9fa5]]=] ] = '中', [ [=[[^\x00-\x7f]]=] ] = 'é',
}) do
  check('example for ' .. text, regex.example(regex.read(text)), want)
end
local same = {}
for _ = 1, 300 do
  for _, text in ipairs({ [[\d]], [[\s+]], [[\w]], '[a-z]', '[^/]+' }) do
    same[regex.words(regex.read(text))] = true
  end
end
check('classes', #vim.tbl_keys(same), 5)

-- shell and make
local bash = { ft = 'sh' }
for _, case in ipairs({
  { 'name=${1##*/}', '${1##*/}', 'like: /home/ada/cat.jpg turns into cat.jpg' },
  { 'dir=${file%/*}', '${file%/*}', 'the folder of the path in $file' },
  { 'ext=${file##*.}', '${file##*.}', 'the ending of $file, like gz' },
  { 'echo "${tag#v}"', '${tag#v}', '$tag without v at the start' },
  { 'x=${s//\\//-}', '${s//\\//-}', '$s with every / turned into -' },
  { 'x=${s#"${s%%[![:space:]]*}"}', '${s#"${s%%[![:space:]]*}"}', '$s without the spaces at the start' },
  { 'x=${s%"${s#?}"}', '${s%"${s#?}"}', 'the first character of $s' },
  { 'port=${PORT:-8080}', '${PORT:-8080}', "$PORT, or 8080 if it's empty or was never set" },
  { 'port=${PORT-8080}', '${PORT-8080}', '$PORT, or 8080 if it was never set' },
  { 'x=${x: -3}', '${x: -3}', 'the last 3 characters of $x' },
  { 'x=${!name}', '${!name}', 'the value of the variable that $name names' },
  { 'echo ${#list[@]}', '${#list[@]}', 'how many things are in list' },
  { 'echo ${word^^}', '${word^^}', '$word in uppercase' },
  { 'run "$@"', '$@', 'all arguments' },
  { '[ $# -eq 0 ]', '$#', 'how many arguments there are' },
  { 'wait $!', '$!', 'the process id of the last command that was started in the background' },
  { 'make > log 2>&1', '> log 2>&1', 'the output and the errors go into log' },
  { 'make 2>&1 > log', '2>&1 > log', 'errors go to where the output went before, and only the output goes into log' },
  { 'x >/dev/null 2>&1', '>/dev/null 2>&1', 'throws the output and the errors away' },
  { 'echo no >&2', '>&2', 'the output goes to where errors go, so it stays out of pipes and files' },
  { 'cat <<EOF', '<<EOF', 'the lines up to EOF are the input' },
  { 'set -euo pipefail', 'set -euo pipefail', 'stops at the first error, also inside a pipe, and at variables that were never set' },
  { '[ -z "$x" ]', '-z', '$x is empty' },
  { '[[ $a -lt 3 ]]', '-lt', '$a is less than 3' },
  { '[ ! -d "$dir" ]', '-d', '$dir is a folder' },
  { 'cp a.txt{,.bak}', 'a.txt{,.bak}', 'turns into a.txt a.txt.bak' },
  { 'for i in {1..3}; do', '{1..3}', 'turns into 1 2 3' },
  { [[awk '!seen[$0]++' x]], '!seen[$0]++', 'only the first of lines that are the same' },
  { [[awk '{ print $NF }' x]], '$NF', 'the last column of the line' },
}) do
  says(case[1], case[2], case[3], bash)
end
local makefile = { ft = 'make' }
says('\tcc -o $@ $<', '$@', 'the name of what gets made, from the left side of the rule', makefile)
says('\tcc -o $@ $^', '$^', 'everything on the right side of the rule, each only once', makefile)
says('CC ?= gcc', '?=', "only sets it if it has no value yet, not even from outside", makefile)
says('\t@echo hi', '@', "make doesn't print this command", makefile)
says('\t-rm x', '-', 'make goes on if it fails', makefile)
says('OBJ = $(SRC:.c=.o)', '$(SRC:.c=.o)', 'SRC, with .c at the end of each name turned into .o', makefile)
for _, case in ipairs({
  { 'let x = zeros<Double>(2, 3)', 'swift' }, { '<key>a</key><string>b</string>', 'xml' }, { 'wanted => sub { 1 }', 'perl' }, { 'if (a < b) return', 'c' },
  { "echo '$x' > ", 'sh' }, { [=[[[ $v =~ ^[0-9]{1,3}$ ]]]=], 'sh', { '=~' } }, { 'a -> b', 'sh' }, { '\t-o file', 'make' }, { '`Is<Jpeg>()`', 'markdown' },
}) do
  local got = {}
  for _, hit in ipairs(hits(case[1], { ft = case[2] })) do
    got[#got + 1] = (hit.answer.title == 'shell' or hit.answer.title == 'make') and hit.text or nil
  end
  check('no shell: ' .. case[1], got, case[3] or {})
end

-- versions
says('minSdk = 24', '24', 'android 7.0')
says('minSdk = 24', '24', 'is: android 7.0 (nougat), from 2016')
says('if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {', 'TIRAMISU', 'android 13')
says('platforms;android-34', 'android-34', 'android 14')
says('api_level = 13', '13', 'android 3.2')
says('com.foo.Bar (class file version 61.0)', '61.0', 'java 17')
says('Unsupported major.minor version 52.0', '52.0', 'java 8')
says('was compiled against NODE_MODULE_VERSION 108', '108', 'node 18')
says('#if __cplusplus >= 201703L', '201703L', 'c++17')
says('#define _POSIX_C_SOURCE 200809L', '200809L', 'posix 2008')
says('#if _MSC_VER < 1900', '1900', 'visual studio 2015')
says('_MSC_VER == 1944', '1944', 'is: visual studio 2022, 17.14')
says('MSVCP140.dll was not found', 'MSVCP140.dll', 'comes with the "visual c++ redistributable" for visual studio 2015 and later')
says('Microsoft Windows [Version 10.0.22631.4317]', '10.0.22631', 'windows 11 23h2')
says('#define _WIN32_WINNT 0x0601', '0x0601', 'windows 7')
says('Darwin Kernel Version 23.5.0: Wed May  1', '23.5.0', 'is: macos 14 (sonoma), or ios 17')
says("version `GLIBC_2.34' not found", 'GLIBC_2.34', 'ubuntu 22.04, debian 12, rhel 9 and later')
says("version `GLIBCXX_3.4.30' not found", 'GLIBCXX_3.4.30', 'gcc 12, ubuntu 22.04, debian 12, rhel 10 and later')
says('cp310-cp310-manylinux_2_28_x86_64', 'manylinux_2_28', 'every linux with glibc 2.28 or later')
says('torch==2.3.0+cu121', 'cu121', 'built for cuda 12.1')
says('#if PHP_VERSION_ID >= 80100', '80100', 'php 8.1.0')
says('#if PG_VERSION_NUM >= 150004', '150004', 'postgres 15.4')
says('server_version_num = 90624', '90624', 'postgres 9.6.24')
says('#if LINUX_VERSION_CODE >= 331008', '331008', 'linux 5.13.0')
says('#if PY_VERSION_HEX >= 0x030C0000', '0x030C0000', 'python 3.12.0')
says('OPENSSL_VERSION_NUMBER >= 0x1010117fL', '0x1010117fL', 'openssl 1.1.1w')
says('ecmaVersion: 12', '12', 'es2021')
says('SET COMPATIBILITY_LEVEL = 150;', '150', 'sql server 2019')
says('$release -ge 528040', '528040', '.net framework 4.8')
says('#version 300 es', '300', 'opengl es 3.0 and webgl 2')
says('numpy-2.1.0-cp312-cp312-manylinux_2_17_x86_64.whl', 'numpy-2.1.0-cp312-cp312-manylinux_2_17_x86_64.whl', 'python 3.12 only, on linux with glibc 2.17 or later, 64-bit intel and amd')
says('six-1.16.0-py2.py3-none-any.whl', 'six-1.16.0-py2.py3-none-any.whl', 'any python, on every system')
local chrome = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
says('"' .. chrome .. '"', chrome, 'chrome 131 on windows 10 or 11')
says('Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)', 'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)', 'a program, googlebot')
for _, line in ipairs({ 'android-8.1', 'level = 24', 'x-arm64', 'glibc', 'x = 201703', 'cuda_version >= (12, 1)', 'my.dll', 'ecmaVersion: 2020' }) do
  says(line)
end

-- versions that still get fixes, or not
says('FROM node:18-alpine', '18', 'node 18, no fixes since 2025-04-30')
says('FROM node:18-alpine', '18', 'fixes: ended on 2025-04-30, 20 months ago')
says('FROM golang:1.21.3-bullseye', '1.21.3', 'go 1.21, no fixes since 2024-08-13')
says('FROM golang:1.21.3-bullseye', 'bullseye', 'debian 11, no fixes since 2026-08-31')
says('image: docker.io/library/redis:7', '7', 'is: redis 7.4, the newest 7')
says('image: kindest/node:v1.27.3', 'v1.27.3', 'kubernetes 1.27, no fixes since 2024-07-16')
says('node-version: [16, 18, 20]', '18', 'node 18, no fixes since 2025-04-30')
says('python-version: ["3.8", "3.14"]', '3.14', 'is: python 3.14')
says('runs-on: ubuntu-20.04', '20.04', 'or: until 2030-04-23 for those who pay or sign up')
says('runs-on: windows-2019', '2019', 'fixes: until 2029-01-09, in 2 years')
says('"node": ">=18"', '>=18', 'node 18, no fixes since 2025-04-30')
says('"next": "13.4.1"', '13.4.1', 'next.js 13, no fixes since 2024-12-21')
says('Django>=4.2,<5', '>=4.2', 'django 4.2, no fixes since 2026-04-07')
says('go 1.21', '1.21', 'go 1.21, no fixes since 2024-08-13')
says('ruby "2.7.4"', '2.7.4', 'ruby 2.7, no fixes since 2023-03-31')
says('brew install python@3.9', '3.9', 'python 3.9, no fixes since 2025-10-31')
says('18.12.1', '18.12.1', 'node 18, no fixes since 2025-04-30', { path = '/x/.nvmrc' })
says('python 3.8.10', '3.8.10', 'python 3.8, no fixes since 2024-10-07', { path = '/x/.tool-versions' })
says('<TargetFrameworks>net6.0;net8.0</TargetFrameworks>', '8.0', '.net 8, no fixes since 2026-11-10')
says('File "/usr/lib/python3.8/abc.py"', '3.8', 'is: python 3.8')
says('Server: nginx/1.18.0', '1.18.0', 'is: nginx 1.18')
says('it needs python 3.8', 'python 3.8', 'released: 2019-10-14')
says('deb http://deb.debian.org/debian bookworm main', 'bookworm', 'is: debian 12 (bookworm)')
for _, line in ipairs({ 'image: node:latest', 'align-items:stretch', 'main.go:18:5: error', '"next": 12', '#!/usr/bin/env python3', 'subnet10.0', 'node: 3 of 5' }) do
  says(line)
end

-- error codes
says('ERROR:  23505: duplicate key value', '23505', "there's already a row with this value")
says("if (err.code === '23505') {", '23505', 'name: unique_violation')
says("RAISE EXCEPTION 'no' USING ERRCODE = '22023';", '22023', "a setting or an argument has a value that isn't allowed")
says('if (error.code !== "42P01") throw error;', '42P01', 'no table with that name, at least not in search_path')
says("ERROR 1045 (28000): Access denied for user 'root'@'localhost'", '1045', "wrong user or password, or the user can't log in from this host")
says('SQLSTATE[23000]: Integrity constraint violation: 1062 Duplicate entry', '1062', 'name: ER_DUP_ENTRY')
says('SQLSTATE[HY000] [2002] Connection refused', '2002', 'name: CR_CONNECTION_ERROR')
says('Msg 2627, Level 14, State 1, Line 1', '2627', "there's already a row with this value")
says('Error: 18456, Severity: 14, State: 8.', '8', 'wrong password')
says('ORA-00942: table or view does not exist', 'ORA-00942', 'no table or view with that name, or this user is not allowed to see it')
says('ORA-20001: too many things', 'ORA-20001', 'raised by the application itself, the text says why')
says('MongoServerError: E11000 duplicate key', 'E11000', "there's already a document with this value")
says("if (e.code === 'P2002') {", 'P2002', "there's already a row with this value")
says('(code 2067 SQLITE_CONSTRAINT_UNIQUE)', 'SQLITE_CONSTRAINT_UNIQUE', 'number: 2067')
says('connect ECONNREFUSED', 'ECONNREFUSED', 'number: 111 on linux, 61 on macs')
says('return -EINVAL;', 'EINVAL', 'number: 22')
says('OSError: [Errno 98] Address already in use', '98', 'on linux: EADDRINUSE, another program uses the port already')
says("PermissionError: [Errno 13] Permission denied: '/etc/shadow'", '13', 'name: EACCES')
says('Input/output error (os error 5)', '5', 'on windows: ERROR_ACCESS_DENIED, no permission, or another program uses the file')
says('Access is denied. (os error 5)', '5', 'name: ERROR_ACCESS_DENIED')
says('[   12.345678] usb 1-1: device descriptor read/64, error -71', '-71', "the device and the driver don't understand each other, often a bad cable or port")
says('System error 1067 has occurred.', '1067', 'the service crashed')
says('HRESULT: 0x80070020', '0x80070020', 'another program uses the file')
says('WebSocket closed with code: 1006', '1006', 'the connection broke without a goodbye, often a proxy with a timeout or a server that crashed')
says('rpc error: code = Unavailable desc = connection refused', 'Unavailable', 'number: 14')
says('grpc-status: 7', '7', 'name: PERMISSION_DENIED')
says('grpc.StatusCode.DEADLINE_EXCEEDED', 'DEADLINE_EXCEEDED', 'took longer than the caller wanted to wait')
says('Main process exited, code=exited, status=203/EXEC', '203/EXEC', "the program in ExecStart= can't be run: wrong path, not executable, or no #! line")
says('SSL alert number 48', '48', 'name: unknown_ca')
says('Error Domain=NSURLErrorDomain Code=-1009 "offline"', '-1009', 'no internet')
says('SSL error code 1, net_error -202', '-202', 'name: ERR_CERT_AUTHORITY_INVALID')
says('net::ERR_CONNECTION_REFUSED', 'ERR_CONNECTION_REFUSED', 'number: -102')
says('curl: (7) Failed to connect', '7', "couldn't connect, nothing listens there or something blocks it")
says('dsn=5.7.26, status=bounced', '5.7.26', 'the mail has no spf or dkim that fits the domain, or dmarc says no')
says('NVRM: Xid (PCI:0000:3b:00): 79, pid=1234', '79', 'the gpu is gone from the bus, because of power, heat, the slot or a defect')
says('npm ERR! code ERESOLVE', 'ERESOLVE', "two packages need versions of a third one that don't go together")
says('1062', '1062', "there's already a row with this value", asked)
says('-34018', '-34018', 'an entitlement is missing, often because the app is signed wrong', asked)
says('The operation couldn’t be completed. (OSStatus error -10814.)', '-10814', 'no app for that')
says('an unexpected error occurred (error code -36)', '-36', 'name: ioErr')
says('-43', '-43', "the file doesn't exist", asked)
says('-22', '-22', 'name: EINVAL', asked)
says('-22', '-22', nil)
says('Error Domain=NSCocoaErrorDomain Code=260 "x"', '260', 'name: NSFileReadNoSuchFileError')
says('Error Domain=NSCocoaErrorDomain Code=3840 "x"', '3840', "the json or plist isn't valid, often it's html or empty")
says('(Cocoa error 134100.)', '134100', 'the model has changed since the database was made, so it needs a migration')
says('Error Domain=NSPOSIXErrorDomain Code=61 "x"', '61', 'name: ECONNREFUSED')
says('(kCFStreamErrorDomainSSL, -9802)', '-9802', 'the other side stopped the encrypted connection')
says('IOServiceOpen returned 0xe00002c5', '0xe00002c5', 'signed: -536870203')
says('ret = -536870203', '-536870203', 'hex: 0xe00002c5')
says('Failed to verify code signature of x.app : 0xe8008015', '0xe8008015', 'no provisioning profile on the device fits this app')
says('case errSecItemNotFound:', 'errSecItemNotFound', 'number: -25300')
says('if (kr == kIOReturnExclusiveAccess)', 'kIOReturnExclusiveAccess', 'another program has the device')
says('catch NSURLErrorTimedOut', 'NSURLErrorTimedOut', 'took too long')
says('Exception Type:  EXC_CRASH (SIGABRT)', 'EXC_CRASH (SIGABRT)', 'it stopped itself, like after a failed assert')
says('Exception Type:  EXC_CRASH (SIGKILL (Code Signature Invalid))', 'EXC_CRASH (SIGKILL (Code Signature Invalid)', "macos or ios ended the program, because its signature isn't valid")
says('Exception Type:  EXC_BREAKPOINT (SIGTRAP)', 'EXC_BREAKPOINT (SIGTRAP)', 'a check in the program failed. in swift often nil behind a ! or an index out of range')
says('KERN_INVALID_ADDRESS at 0x0000000000000010', 'KERN_INVALID_ADDRESS', 'the program used a pointer that is nil or null, so close to zero there is never any memory')
says('KERN_INVALID_ADDRESS at 0x00000001dead0010', 'KERN_INVALID_ADDRESS', "there's no memory at that address")
says('bash: line 1: 85114 Bus error: 10           ./app', 'Bus error: 10', 'name: sigbus')
says('zsh: killed     ./app', 'killed', 'name: sigkill')
says('[1]    12345 segmentation fault (core dumped)  ./app', 'segmentation fault (core dumped)', 'name: sigsegv')
says('Segmentation fault', 'Segmentation fault', 'name: sigsegv', asked)
says('Namespace SIGNAL, Code 10 Bus error: 10', '10', 'name: sigbus')
says('Hardware Model:      iPhone17,1', 'iPhone17,1', 'iphone 16 pro')
says('mac15,7', 'mac15,7', 'macbook pro 16 inch, nov 2023', asked)
says('（com.apple.AuthenticationServices.AuthorizationError错误1000。）', '1000', 'name: ASAuthorizationErrorUnknown')
says('Error Domain=com.apple.LocalAuthentication Code=-6 "x"', '-6', 'no face id or touch id, or the app may not use it')
says('（NSURLErrorDomain错误-1200。）', '-1200', "the encrypted connection didn't work")
says('PKInstallErrorDomain Code=100 because of NSPOSIXErrorDomain Code=30', '30', 'name: EROFS')
says('Error Domain=NSOSStatusErrorDomain Code=560557684 "x"', '560557684', 'name: AVAudioSessionErrorCodeCannotInterruptOthers')
says('x509: OSStatus -26276', '-26276', "an error inside of macos' security code. in a sandbox often because the part that checks certificates (trustd) can't be reached")
says('catch URLError.timedOut {', 'URLError.timedOut', 'number: -1001')
says('Termination Reason: DYLD 1 Library missing', '1', 'a library is missing')
says('trap status SIGINFO', 'SIGINFO', 'on macs: 29, or 157')
says('Termination Reason: SIGNAL 6 Abort trap: 6', '6', 'name: sigabrt')
says('Termination Reason: Namespace JETSAM, Code 0x7', '0x7', 'the program used more memory than one program may use')
says('Namespace CODESIGNING, Code 2 Invalid Page', '2', "a part of the program doesn't fit its signature, often because the file was replaced while macos still knew the old one")
says('zsh: killed ./app', 'killed', 'name: sigkill')
says('com.apple.quarantine: 0083;5f8c1a3e;Google\\x20Chrome;BA32B1F6-6A0C-4E3C-9B0B-0C9F1C6B9C5D', '0083;5f8c1a3e;Google\\x20Chrome;BA32B1F6-6A0C-4E3C-9B0B-0C9F1C6B9C5D', 'with: Google Chrome')
says('xattr -d com.apple.quarantine x.app', 'com.apple.quarantine', 'the file was downloaded, so macos asks before opening it for the first time')
for _, line in ipairs({ '"zip_code": "23505"', 'P2002', 'version 5.7.1', 'EXAMPLE_ENOENT', 'STATE_ERRNO = 5', 'x = -3', 'port 1006', 'err_code = -3', 'the Xid (2): x', 'Unknown error: 10', 'the job was killed: 9 times', 'zsh: command not found: foo', 'draw(mac1,2)', 'com.apple.finder', 'x = 0xe0000fff', 'the keychain (keychain.go:57-58)', 'zsh: permission denied: ./x', 'PKInstallErrorDomain Code=100' }) do
  says(line)
end
says('if (e.code === 1006) connect()', '1006', 'the connection broke without a goodbye, often a proxy with a timeout or a server that crashed')
says('ws.close(1000)', '1000', 'closed normally')
says('if (e.getSQLState().equals("23505")) {', '23505', "there's already a row with this value")
says('catch (SqlException ex) when (ex.Number == 2627)', '2627', "there's already a row with this value")
says('if mysqlErr.Number == 1062 {', '1062', "there's already a row with this value")
says('if ($e->errorInfo[1] == 1062) {', '1062', "there's already a row with this value")
says('if err.raw_os_error() == Some(98) {', '98', 'another program uses the port already')
says('if (err as NSError).code == -1009 {', '-1009', 'no internet')
says('return HRESULT_FROM_WIN32(5);', '5', 'no permission, or another program uses the file')
says('if proc.returncode == -9:', '-9', 'stopped by signal 9: sigkill, often because memory ran out')
says('if (issue.number == 1205)', nil)

-- linter codes
says('# shellcheck disable=SC2086', 'SC2086', 'more: https://www.shellcheck.net/wiki/SC2086')
says('import os  # noqa: F401, E501', 'F401', 'nothing uses the import')
says('import os  # noqa: F401, E501', 'E501', 'more: https://docs.astral.sh/ruff/rules/E501')
says('  "E501",', 'E501', 'the line is too long', { path = '/x/pyproject.toml' })
says('select = ["E", "UP"]', 'UP', 'old ways to write something that newer versions of python do better (pyupgrade)', { path = '/x/ruff.toml' })
says('run(x, shell=True)  # nosec B602', 'B602', 'a command with shell=True, so text from others could run more commands')
says('# pylint: disable=R0913', 'R0913', 'too many arguments')
says('# pylint: disable=E1101', 'E1101', 'the object does not have that, or pylint can not see it')
says('# hadolint ignore=DL3008', 'DL3008', 'apt-get install without versions, so every build can get different ones')
says('<!-- markdownlint-disable MD033 -->', 'MD033', 'html in the text')
says('"MD013": false,', 'MD013', 'a line is too long, the limit is 80 letters unless the settings say more', { path = '/x/.markdownlint.json' })
check('no page for a code that only flake8 has', #hits('import os  # noqa: W606')[1].answer.rows, 1)
says('#pragma warning disable CS8618', 'CS8618', 'has no ?, but is still null after the constructor. required, a ? or a first value fix that')
says('#pragma warning(disable: 4996 4244)', '4244', 'the number may not fit into the smaller type')
says('error LNK2019: unresolved external symbol', 'LNK2019', 'something is used, but no file has it, often a .lib or a .cpp is missing')
says('error[E0382]: borrow of moved value', 'E0382', 'the value was moved away already, a reference or .clone() keeps it')
says('//nolint:staticcheck // SA1019', 'SA1019', 'uses something that is deprecated')
says('// @ts-expect-error TS2345', 'TS2345', 'the argument has the wrong type')
says('E501', 'E501', 'the line is too long', asked)
for _, line in ipairs({ 'E501', 'room B008', 'C4996', 'MD013', 'select = ["E"]', 'SC9999' }) do
  says(line)
end

-- codes that need the words around them
says('if (e.keyCode === 13) {', '13', 'enter')
says('if (event.which == 27) close()', '27', "today: e.key === 'Escape'")
says("new KeyboardEvent('keydown', { keyCode: 65 })", '65', 'a')
says('if event.keyCode == 53 {', '53', 'escape', { path = '/x/View.swift' })
says('adb shell input keyevent 26', '26', 'the power button')
says('keycode  36 (keysym 0xff0d, Return)', nil)
says('sig=0 arch=c000003e syscall=435 compat=0', '435', 'clone3, starts a process or thread')
says('sig=0 arch=c00000b7 syscall=221 compat=0', '221', 'execve, runs a program')
says('sig=0 arch=c000003e syscall=435 compat=0', 'c000003e', 'x86-64')
says('type=1326 audit(1.2:3): comm="a" code=0x50000', '50000', 'the call failed with an error')
says('audit: type=1400 audit(1.2:3): apparmor="DENIED"', '1400', 'selinux or apparmor said no, or would have')
says('libc.syscall(186)', '186', 'name: gettid')
says('CapEff:\t00000000a80425fb', '00000000a80425fb', 'what docker gives a container, unless told otherwise')
says('CapEff:\t000001fffffeffff', '000001fffffeffff', 'may: everything but sys_module')
says('CapPrm:\t0000003fffffffff', '0000003fffffffff', 'everything, like root')
says('capsh --decode=3000', '3000', 'net_admin, net_raw')
says('SigIgn:\t0000000000001000', '0000000000001000', 'sigpipe')
says('kill -9 $(pidof nvim)', '9', "sigkill, stop right now. a program can't catch or ignore it")
says('terminated by signal 11 (core dumped)', '11', 'name: sigsegv')
says('kill -10 1234', '10', 'on macs: sigbus')
says('#define THREAD_SIGNAL 1', nil)
says('<34>1 2003-10-11T22:14:15.003Z host su', '34', 'critical, from signing in')
says('<6>[    0.000000] Linux version 6.1', '6', 'info, from the kernel')
says('<1> what the first line does', nil)
says('{"level":30,"time":1531171074631,"msg":"hello"}', '30', 'info')
says('logger.setLevel(10)', '10', 'debug')
says('journalctl -p 3 -xb', '3', 'error, and what is worse')
says('ip_protocol = "-1"', '-1', 'all of them (aws)')
says('runAsUser: 65532', '65532', 'nonroot in distroless images')
says('USER 1000:1000', '1000', 'usually: the first person on most linux systems, and node, jenkins and elasticsearch in their docker images')
says('chown -R 33:33 /var/www', '33', 'www-data on debian and ubuntu')
says('if [ "$(id -u)" -ne 0 ]; then', '0', 'root, who may do everything')
says('auid=4294967295 uid=0', '4294967295', 'nobody signed in, like for services (it means -1)')
says('user 33 logged in', nil)
says('https://a.org/?uid=33', nil)
says('cpu: 250m', '250m', 'is: a quarter of a processor core')
says('cpu: 1500m', '1500m', 'as a limit: 150 ms of work in every 100 ms, on several cores')
says('SRC=1.2.3.4 DST=5.6.7.8 LEN=60 PROTO=47', '47', 'gre, a tunnel')
says('ethertype 0x88cc', '0x88cc', 'lldp, devices telling who they are')
says('Cipher Suite: 0x1301', '0x1301', 'TLS_AES_128_GCM_SHA256')
says('tls version 0x0303', '0x0303', 'tls 1.2')
says('Resource ID #0x7f0b0045', '0x7f0b0045', 'type: 0x0b')

-- kubernetes
says('web-5d8f7c9b6d-x7k2p   0/1   CrashLoopBackOff   5 (30s ago)   4m', 'CrashLoopBackOff', 'it keeps ending, so kubernetes waits longer before each new start, up to 5 minutes')
says('kube-system   coredns-7db6d8ff4d-2x9zl   1/1   Running   0   5d', 'Running', 'means: it runs')
says('api-0   1/2   Running   0   4m', 'Running', 'it runs, but only 1 of 2 containers is ready, so services send nothing to it')
says('api-1   0/2   Init:0/2   0   4m', 'Init:0/2', '0 of 2 init containers are done')
says('api-1   0/2   Init:Error   1 (5s ago)   4m', 'Init:Error', "init container: it ended with an exit code that isn't 0")
says('api-2   0/1   ExitCode:3   0   4m', 'ExitCode:3', 'it ended with exit code 3')
says('gpu-0   0/1   OutOfnvidia.com/gpu   0   4m', 'OutOfnvidia.com/gpu', 'the node had no room for the nvidia.com/gpu it asks for when it got there')
says('tests: 1/2 Completed 3 of them', nil)
says('backup-29402880-x7k2p   0/1   Completed   0   4m', 'backup-29402880-x7k2p', 'utc: wed 2025-11-26 16:00:00 UTC')
says('backup-29402880   Complete   1/1   5s   4m', 'backup-29402880', 'cronjob: backup')
says('backup-29402880.tar.gz', nil)
says('web-5d8f7c9b6d-x7k2p', 'web-5d8f7c9b6d-x7k2p', 'deployment: web')
says('data-db-0   Pending                                      fast   4m', 'Pending', "there's no volume for the claim yet")
says('pvc-1   8Gi   RWO   Retain   Released   shop/data   fast   4m', 'Released', "the claim is gone, but the volume can't be used again until somebody cleans it up")
says('pvc-1   8Gi   RWO   Retain   Released   shop/data   fast   4m', 'RWO', 'name: ReadWriteOnce')
says('shop   Terminating   5d', 'Terminating', 'everything in it gets deleted first')
says('node-2   NotReady   <none>   5d   v1.35.0', 'NotReady', "the node isn't healthy, or it stopped reporting. most pods leave it after 5 minutes")
says('web   LoadBalancer   10.96.0.12   <pending>   80:31234/TCP   4m', '<pending>', 'nothing has given it an address yet')
says('web   LoadBalancer   10.96.0.12   <pending>   80:31234/TCP   4m', '80:31234/TCP', 'means: port 80 of the service, and port 31234 on every node')
says('Endpoints:         <none>', '<none>', 'no pod that is ready has the labels the service looks for')
says('web   Deployment/web   cpu: <unknown>/50%   1   10   1   4m', '<unknown>/50%', "it can't see how much the pods use. metrics-server is missing, or they have no resources.requests")
says('      Exit Code:    255', '255', 'nobody saw how it ended, often because the node was restarted. or the program itself ended with -1')
says('0/3 nodes are available: 1 node(s) had untolerated taint {node.kubernetes.io/disk-pressure: }, 2 Insufficient cpu.',
  '0/3 nodes are available: 1 node(s) had untolerated taint {node.kubernetes.io/disk-pressure: }, 2 Insufficient cpu',
  "no node fits: a taint that the pod doesn't tolerate: the node is low on disk (1), not enough cpu left (2)")
says("0/3 nodes are available: 3 node(s) didn't match Pod's node affinity/selector.", "0/3 nodes are available: 3 node(s) didn't match Pod's node affinity/selector", 'no node fits: not the labels that nodeSelector or nodeAffinity asks for')
says("    message: '0/2 nodes are available: 1 Insufficient memory, 1 node(s) didn''t match Pod''s node affinity/selector.'", "0/2 nodes are available: 1 Insufficient memory, 1 node(s) didn''t match Pod''s node affinity/selector",
  'no node fits: not enough memory left (1), not the labels that nodeSelector or nodeAffinity asks for (1)')
says('error: no matches for kind "Ingress" in version "extensions/v1beta1"', 'extensions/v1beta1', 'gone since kubernetes 1.22. Ingress and NetworkPolicy are in networking.k8s.io/v1 now, and Deployment, DaemonSet and ReplicaSet in apps/v1')
says('  Warning  Failed  4s  kubelet  Failed to pull image "nginx:lates": rpc error: code = NotFound desc = failed to resolve reference: docker.io/library/nginx:lates: not found', 'Failed',
  "the image couldn't be pulled: the registry has no image with this name and tag")
says('  Warning  Unhealthy  4s  kubelet  Readiness probe failed: Get "http://10.244.0.9:8080/": dial tcp 10.244.0.9:8080: connect: connection refused', 'Unhealthy',
  'nothing listens on that port, or not yet. services send nothing to the pod while this fails')
says('  Warning  FailedMount  4s  kubelet  MountVolume.SetUp failed for volume "tls" : secret "shop-tls" not found', 'FailedMount',
  "a volume couldn't be mounted: there's no secret with this name in its namespace")
says('  Normal   Scheduled  4s  default-scheduler  Successfully assigned shop/web-0 to node-1', 'Scheduled', 'means: the pod has a node now')
says('pod/api-0    0/1     OOMKilled   2 (3m ago)   5m', 'OOMKilled', 'memory ran out, most of the time because the container hit its limit, so the kernel ended it')
says('persistentvolumeclaim/files   Pending                                      fast           <unset>                 6m20s', 'Pending', "there's no volume for the claim yet")
says('error: error loading config file "/etc/rancher/k3s/k3s.yaml": open /etc/rancher/k3s/k3s.yaml: permission denied', 'error loading config file "/etc/rancher/k3s/k3s.yaml": open /etc/rancher/k3s/k3s.yaml: permission denied',
  "you may not read this config. the one of k3s belongs to root, so there it takes sudo, or a copy in ~/.kube/config that's yours")
says('Unable to connect to the server: getting credentials: exec: executable aws not found', 'Unable to connect to the server', "kubectl can't reach the cluster: it needs this program to sign in, and it isn't in your $PATH", { ft = 'kubectl' })
says('Error: INSTALLATION FAILED: Kubernetes cluster unreachable: Get "http://localhost:8080/version": dial tcp [::1]:8080: connect: connection refused', 'Kubernetes cluster unreachable',
  "helm can't reach the cluster: it found no config, so it tried its own machine. it looks for one in $KUBECONFIG and in ~/.kube/config, but k3s has it in /etc/rancher/k3s/k3s.yaml")
says('error: context "prod" does not exist', 'context "prod" does not exist', 'your kubeconfig has no context with this name. kubectl config get-contexts lists them', { ft = 'kubectl' })
says('error: context "prod" does not exist', 'context "prod" does not exist', nil)
says('Error from server: error dialing backend: dial tcp 10.0.0.4:10250: i/o timeout', 'error dialing backend', "the api server can't reach kubelet on that node, and logs, exec and port-forward need that")
says('Error from server (InternalError): error when creating "x.yaml": Internal error occurred: failed calling webhook "webhook.cert-manager.io": Post "https://cert-manager-webhook.cert-manager.svc:443/mutate?timeout=10s": no endpoints available for service "cert-manager-webhook"',
  'failed calling webhook', 'a webhook has to agree to this first, and it could not be asked: no pod behind it is ready')
says('Error from server (Forbidden): error when creating "x.yaml": pods "web" is forbidden: exceeded quota: compute, requested: limits.cpu=2', 'is forbidden: exceeded quota', 'the namespace has used up its quota')
says('error: error parsing x.yaml: error converting YAML to JSON: yaml: line 5: mapping values are not allowed in this context', 'error converting YAML to JSON: yaml: ', 'the yaml has a mistake: often a line that is indented too far, or a text with : in it that needs quotes')
says('Error: UPGRADE FAILED: pre-upgrade hooks failed: 1 error occurred: * timed out waiting for the condition', 'pre-upgrade hooks failed',
  "a hook of the chart failed, which is mostly a job that runs before the rest: it took longer than --timeout allows, which is 5 minutes if it's not set")
says('Error: template: web/templates/deployment.yaml:12:20: executing "web/templates/deployment.yaml" at <.Values.image.tag>: nil pointer evaluating interface {}.tag', '.Values.image.tag>: nil pointer evaluating interface {}.tag',
  "the chart asks for a value inside of something that isn't set, so the name in front of the last dot is missing in the values")
says('Error from server: etcdserver: leader changed', 'etcdserver: leader changed', 'etcd just chose a new leader, so trying again helps. if it happens often, its disk or network is too slow')
says('Error: INSTALLATION FAILED: chart "grafanaa" matching  not found in grafana index. (try \'helm repo update\'): no chart name found', 'chart "grafanaa" matching  not found in', 'the repo has no chart with this name or version')
says('92s   Warning   ProvisioningFailed   persistentvolumeclaim/photos   NodePath only supports ReadWriteOnce and ReadWriteOncePod (1.22+) access modes', 'only supports ReadWriteOnce and ReadWriteOncePod (1.22+) access mode',
  "the volume couldn't be made: only one node at a time can use this kind of storage, so accessModes has to be ReadWriteOnce")
says('92s   Warning   ProvisioningFailed   persistentvolumeclaim/photos   failed to get target node: nodes "node-7" not found', 'ProvisioningFailed', "the volume couldn't be made: the node that was picked for the pod is gone")
says('failed to provision volume with StorageClass "fast": rpc error: code = InvalidArgument desc = Unsupported access mode: MULTI_NODE_MULTI_WRITER', 'failed to provision volume with StorageClass',
  "the volume couldn't be made: only one node at a time can use this kind of storage, so accessModes has to be ReadWriteOnce")
says('5s   Warning   ProvisioningFailed   persistentvolumeclaim/files   storageclass.storage.k8s.io "fast" not found', 'ProvisioningFailed', "the volume couldn't be made: there's no storageclass with this name. kubectl get storageclass shows the ones there are")
says('The connection to the server localhost:8080 was refused - did you specify the right host or port?', 'connection to the server localhost:8080 was refused', 'kubectl found no config, so it tried its own machine')
says('Failure Reason:   Unknown user name or bad password.', nil)
says('type: Recreate', 'Recreate', "means: stops all old pods before the new ones start, so there's a gap", { path = 'kube/web.yaml' })
says('imagePullPolicy: Always', 'Always', 'means: asks the registry before every start, and only gets what changed')
says('  node.kubernetes.io/unreachable:NoExecute', 'node.kubernetes.io/unreachable', 'the node stopped answering')
says('apiVersion: batch/v1beta1', 'batch/v1beta1', "gone since kubernetes 1.25. it's batch/v1 now")
says('requiredDuringSchedulingIgnoredDuringExecution:', 'requiredDuringSchedulingIgnoredDuringExecution', "means: has to be true when the pod gets its node, and doesn't matter anymore after that")

-- keys and hashes of passwords
says('owners = ["099720109477"]', '099720109477', "canonical, ubuntu's images")
says('arn:aws:iam::127311923021:root', '127311923021', 'amazon, load balancers in us-east-1 write their logs with it')
says('id = 123456789012', nil)
says('AWS_ACCESS_KEY_ID=ASIAQNZGKIQY56JQ7WML', 'ASIAQNZGKIQY56JQ7WML', 'account: 029608264753')
says('AKIAIOSFODNN7EXAMPLE', 'AKIAIOSFODNN7EXAMPLE', 'an access key that lasts until somebody deletes it')
local letters = ('abcdefghij'):rep(4)
says('token: ghp_' .. letters:sub(1, 36), 'ghp_' .. letters:sub(1, 36), 'github, a personal access token (classic)')
says('sk_' .. 'test_' .. letters, 'sk_' .. 'test_' .. letters, 'probably stripe, a secret key for tests')
says('sk_' .. 'live_' .. letters:sub(1, 24), 'sk_' .. 'live_' .. letters:sub(1, 24), 'stripe, a secret key for real money')
says('STRIPE_SECRET_KEY=sk_' .. 'test_' .. letters, 'sk_' .. 'test_' .. letters, 'stripe, a secret key for tests')
says('CLERK_SECRET_KEY=sk_' .. 'test_' .. letters, 'sk_' .. 'test_' .. letters, 'clerk, a secret key for development')
says('sk_' .. 'test_' .. ('0123456789abcdef'):rep(3):sub(1, 40), 'sk_' .. 'test_' .. ('0123456789abcdef'):rep(3):sub(1, 40), 'paystack, a secret key for tests')
says('pk_' .. 'test_Y2xlcmsuZXhhbXBsZS5jb20k', 'pk_' .. 'test_Y2xlcmsuZXhhbXBsZS5jb20k', 'server: clerk.example.com')
says('pk_' .. 'live_Y2xlcmsuZXhhbXBsZS5jb20k', 'pk_' .. 'live_Y2xlcmsuZXhhbXBsZS5jb20k', 'clerk, the public key for production. it may be in a web page')
says('ghp_short', nil)
says('$2b$12$EixZaYVK1fsbw1ZfbX3OXePaWxn96p36WQoeG6Lruj3vjPGga31lW', '$2b$12$EixZaYVK1fsbw1ZfbX3OXePaWxn96p36WQoeG6Lruj3vjPGga31lW', 'rounds: 2^12, so 4,096')
says('$argon2id$v=19$m=65536,t=3,p=4$c29tc2FsdA$RdescudvJCsgt3ub', '$argon2id$v=19$m=65536,t=3,p=4$c29tc2FsdA$RdescudvJCsgt3ub', 'memory: 64 MiB')
says('root:$y$j9T$F5Jx5fExrKuPp53xLKQ..1$X3DX6M94c7o.9agCG9G317:19000:0', '$y$j9T$F5Jx5fExrKuPp53xLKQ..1$X3DX6M94c7o.9agCG9G317', 'yescrypt, what most linux systems use now')
says('echo "$1$foo" $2 $6', nil)
local public = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl'
says(public .. ' me@home', public, 'ed25519')
says('-----BEGIN RSA PRIVATE KEY-----', '-----BEGIN RSA PRIVATE KEY-----', 'a private rsa key, the older way (pkcs #1)')

-- long ids that have a name
says('Project("{FAE04EC0-301F-11D3-BF4B-00C04F79EFBC}")', 'FAE04EC0-301F-11D3-BF4B-00C04F79EFBC', 'a type of project in visual studio: C#')
says('role = "b24988ac-6180-42a0-ab88-20f7382dd24c"', 'b24988ac-6180-42a0-ab88-20f7382dd24c', 'a role in azure: Contributor')
if pcall(require, 'whatis.graph') then -- not on the web page
  says('e1fe6dd8-ba31-4d61-89e7-88639da4683d', 'e1fe6dd8-ba31-4d61-89e7-88639da4683d', 'the permission User.Read in microsoft graph, for an app that acts for a user')
  says('7ab1d382-f21e-4acd-a863-ba3e13f7da61', '7ab1d382-f21e-4acd-a863-ba3e13f7da61', 'the permission Directory.Read.All in microsoft graph, for an app on its own')
end
says('0000180f-0000-1000-8000-00805f9b34fb', '0000180f-0000-1000-8000-00805f9b34fb', 'bluetooth: Battery Service')
says('258EAFA5-E914-47DA-95CA-C5AB0DC85B11', '258EAFA5-E914-47DA-95CA-C5AB0DC85B11', 'what both sides add to the key when a websocket starts')
says('icacls x /grant *S-1-5-32-544:(F)', 'S-1-5-32-544', 'the group administrators')
says('S-1-5-21-1004336348-1177238915-682003330-512', 'S-1-5-21-1004336348-1177238915-682003330-512', 'domain admins')
says('S-1-12-1-1943430372-1249052806-2496021943-3034400218', 'S-1-12-1-1943430372-1249052806-2496021943-3034400218', 'object id: 73d664e4-0886-4a73-b745-c694da45ddb4')
says('1.2.840.113549.1.1.11', '1.2.840.113549.1.1.11', 'sha256WithRSAEncryption')
says('snmpget host .1.3.6.1.2.1.2.2.1.10.3', '.1.3.6.1.2.1.2.2.1.10.3', 'and then: .3')
says('oid 2.5.4.3', '2.5.4.3', 'commonName, the name, often a domain')
says('version 1.2.3.4.5', nil)

-- the long lists are written by hand, so this looks for slips
local error_lists = vim.tbl_extend('error', {}, require('whatis.errors'))
error_lists = vim.tbl_extend('error', error_lists, error_lists.domains)
error_lists.domains = nil
for name, lists in pairs({ errors = error_lists, lints = require('whatis.lints') }) do
  local wrong = {}
  for list, entries in pairs(lists) do
    for code, entry in pairs(entries) do
      local words = type(entry) == 'table' and entry[3] or entry
      if type(words) ~= 'string' or words == '' or words:find('^%s') or words:find('%s$') or words:find('  ') or words:find('%a%.$') then
        wrong[#wrong + 1] = list .. ' ' .. tostring(code)
      end
    end
  end
  table.sort(wrong)
  check('words in ' .. name, wrong, {})
end

-- colors
says("bg = '#220022'", '#220022', 'very dark purple')
says('color: #FFF;', '#FFF', 'white')
says('Normal guifg=#ebdbb2', '#ebdbb2', 'rgb: 235, 219, 178')
says('color: #ff880080;', '#ff880080', 'opacity: 50%')
says('<item name="c">#80ff8800</item>', '#80ff8800', 'orange', { path = '/x/colors.xml' })
says('color: rgba(255 136 0 / 50%);', 'rgba(255 136 0 / 50%)', 'hex: #ff8800')
says('--border: oklch(0.637 0.237 25.331);', 'oklch(0.637 0.237 25.331)', 'hex: #fb2c36')
says('--border: oklch(63.7% 0.237 25.331 / 40%);', 'oklch(63.7% 0.237 25.331 / 40%)', 'opacity: 40%')
says('color: oklab(0.627955 0.224863 0.125846)', 'oklab(0.627955 0.224863 0.125846)', 'hsl: 0, 100%, 50%')
says('--background: 222.2 47.4% 11.2%;', '222.2 47.4% 11.2%', 'hex: #0f172a')
says('color: oklch(0.577 0.245 27.325)', 'oklch(0.577 0.245 27.325)', 'hex: #e7000b, as close as most screens get')
says('new THREE.Color(0xff8800)', '0xff8800', 'orange')
for name, want in pairs({
  ['ff0000'] = 'red', ['ffa500'] = 'orange', ['8b4513'] = 'brown', ['ffff00'] = 'yellow', ['808000'] = 'olive', ['00ff00'] = 'green',
  ['008080'] = 'teal', ['00ffff'] = 'cyan', ['0000ff'] = 'blue', ['000080'] = 'dark blue', ['800080'] = 'dark purple', ['ff00ff'] = 'magenta',
  ['ffc0cb'] = 'light pink', ['a6adc8'] = 'light bluish gray', ['808080'] = 'gray', ['000000'] = 'black', ['1e1e2e'] = 'very dark bluish gray', ['fdf6e3'] = 'yellowish white',
}) do
  says('#' .. name, '#' .. name, want, asked)
end
says("fill('#333')", '#333', 'dark gray')
says('  border: 1px solid #333', '#333', 'dark gray')
says('guifg=#000000', '#000000', 'black')
says('a { border: 1px solid #333; }', '#333', 'dark gray')
for _, line in ipairs({ 'headless server mode, includes the #532 fix', 'fix colors (`#6539 <https://x.com/pull/6539>`_)', 'Fixes: #123', 'new color map (#7938)', 'colors: a new map (#793)', 'issue #501; seek', 'fixes #1234', 'fixes #404040', '## #facade', 'local n = #bad + #facade', 'page#abc123', 'x.com/#fade1e', 'rgb(var(--x))', 'rgb(300, 0, 0)', '12 45% 55%' }) do
  says(line)
end

-- asked about directly
says('755', '755', 'rwxr-xr-x', asked)
says('404', '404', 'not found', asked)
says('5432', '5432', 'postgres', asked)
says('0022', '0022', 'files 644, folders 755', asked)

-- everything needs a title and rows, and long lines have to stay fast
for _, line in ipairs({
  ('1767225600 0x5f3759df '):rep(360), ('%20'):rep(2666), ('a/'):rep(4000), ('a:'):rep(4000), ('* '):rep(4000), ('node18-'):rep(1140),
  ('2551'):rep(2000), ('0xhttp'):rep(1333), ('\\e[0m '):rep(1333), ('1_'):rep(4000), ('0version'):rep(1000),
}) do
  local start = vim.uv.hrtime()
  hits(line)
  local ms = (vim.uv.hrtime() - start) / 1e6
  check(line:sub(1, 12) .. ' is fast', ms < 1000 or ms, true) -- it's about 50, but the machines that run this for github can be slow
end

-- the plugin itself
local whatis = require('whatis')
vim.cmd.source('plugin/whatis.lua')
check('the file for wezterm does nothing in neovim', { assert(loadfile('plugin/init.lua'))() }, {})

local function popup()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= '' then
      local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
      vim.api.nvim_win_close(win, true)
      return vim.tbl_map(vim.trim, lines)
    end
  end
end

vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'num = 12345, h = 0x5f3759df', 'P1D and P2D', 'nothing here' })
vim.api.nvim_win_set_cursor(0, { 1, 8 })
vim.cmd.Whatis()
check('the value under the cursor', popup(), { 'number', 'hex       0x3039', 'binary    0011 0000 0011 1001', 'as bytes  12.06 KiB' })
vim.api.nvim_win_set_cursor(0, { 1, 0 })
vim.cmd.Whatis()
check('or else the surest one after it', popup()[1], 'well-known number, 0x5f3759df')
vim.cmd('Whatis PT90M')
check('or what was typed', popup()[2], 'means    90 minutes')
vim.cmd('normal! 2Gv2l')
vim.cmd.normal({ vim.keycode('<Plug>(whatis)') })
check('or what is selected', popup()[2], 'means    1 day')
check('and visual mode ends', vim.fn.mode(), 'n')

vim.api.nvim_create_user_command('Keyword', function(cmd)
  vim.g.keyword = cmd.args
end, { nargs = 1 })
vim.bo.keywordprg = ':Keyword'
vim.api.nvim_win_set_cursor(0, { 1, 18 })
whatis.hover()
check('hover explains what it is sure of', popup()[1], 'well-known number')
vim.api.nvim_win_set_cursor(0, { 1, 8 })
whatis.hover()
check('and leaves plain numbers to K', { popup(), vim.g.keyword }, { [2] = '12345' })

whatis.setup({
  kinds = {
    number = false,
    ticket = {
      pattern = 'ABC%-%d+',
      explain = function(text)
        return 'https://example.com/' .. text
      end,
    },
  },
})
check('your own kinds', whatis.explain('ABC-12')[1].rows, { { 'means', 'https://example.com/ABC-12' } })
check('kinds turned off', whatis.explain('12345'), {})
whatis.setup({ kinds = {} })

check('at a position', { whatis.at(0, 0, 20) }, { 'well-known number\n  means    the fast inverse square root from quake iii\n  decimal  1,597,463,007', 17, 27 })
check('only if it is sure', { whatis.at(0, 0, 8) }, {})
vim.api.nvim_buf_set_lines(0, 0, 1, false, { ('x '):rep(5000) .. '0x5f3759df' })
check('and in long lines', { select(2, whatis.at(0, 0, 10005)) }, { 10000, 10010 })

if vim.lsp.enable then
  vim.lsp.enable('whatis')
  vim.api.nvim_buf_set_lines(0, 0, 1, false, { '😀 num = 12345, h = 0x5f3759df' })
  vim.bo.filetype = 'c'
  vim.wait(2000, function()
    local client = vim.lsp.get_clients({ bufnr = 0 })[1]
    return client ~= nil and client.initialized == true
  end)
  local function hover(character)
    local doc = { uri = (vim.uri and vim.uri.from_buf or vim.uri_from_bufnr)(0) }
    local replies = vim.lsp.buf_request_sync(0, 'textDocument/hover', { textDocument = doc, position = { line = 0, character = character } }, 2000)
    local _, reply = next(replies or {})
    return reply and reply.result
  end
  local found = hover(22) or {}
  check('as a language server', { vim.tbl_get(found, 'contents', 'value'), found.range }, {
    'well-known number\n  means    the fast inverse square root from quake iii\n  decimal  1,597,463,007',
    { start = { line = 0, character = 20 }, ['end'] = { line = 0, character = 30 } }, -- the emoji counts as 2
  })
  check('which stays quiet about plain numbers', hover(12), nil)

  -- a stand-in for noice.nvim, which gets loaded after the server and has its own hover
  local dir, docs, shown = vim.fn.tempname(), nil, nil
  vim.fn.mkdir(dir .. '/lua/noice/lsp', 'p')
  vim.fn.writefile({ 'return { hover = function() error("each server on its own") end }' }, dir .. '/lua/noice/lsp.lua')
  vim.fn.writefile({ 'return {}' }, dir .. '/lua/noice/lsp/hover.lua')
  vim.opt.rtp:append(dir)
  local core = vim.lsp.buf.hover
  vim.lsp.buf.hover = require('noice.lsp').hover
  require('noice.lsp.hover').on_hover = function(_, result)
    shown = result or 'nothing'
  end
  local other = vim.lsp.start({ name = 'other', cmd = function()
    return {
      request = function(method, _, callback)
        callback(nil, method == 'initialize' and { capabilities = { hoverProvider = true } } or docs, 1)
        return true, 1
      end,
      notify = function() return true end,
      is_closing = function() return false end,
      terminate = function() end,
    }
  end })
  local function noice(col, reply)
    docs, shown = reply, nil
    vim.api.nvim_win_set_cursor(0, { 1, col })
    vim.lsp.buf.hover()
    vim.wait(2000, function()
      return shown ~= nil
    end)
    return shown
  end
  check('noice.nvim gets all answers in one', noice(24, { contents = 'docs' }), { contents = { found.contents, '---', 'docs' } })
  check('without the empty ones', noice(24, { contents = { kind = 'markdown', value = '' } }), { contents = { found.contents } })
  check('and a plain one if there is only one', noice(12, { contents = 'docs' }), { contents = { 'docs' } })
  check('and none if nobody knows anything', noice(12), 'nothing')
  local client = assert(vim.lsp.get_client_by_id(other))
  check('no request is left open', vim.tbl_count(vim.lsp.get_clients({ name = 'whatis' })[1].requests), 0)
  client:stop(true)
  vim.lsp.buf.hover = core
  vim.opt.rtp:remove(dir)

  vim.cmd.edit('wrong.c')
  vim.bo.filetype = 'c'
  local function warnings()
    vim.wait(2000, function()
      return #vim.diagnostic.get(0) > 0
    end)
    return vim.tbl_map(function(d) return { d.lnum, d.col, d.end_col, d.severity, d.message } end, vim.diagnostic.get(0))
  end
  vim.api.nvim_buf_set_lines(0, 0, 1, false, { '', 'wait(3 * 60000); // ü: 1 minute', 'wait(3 * 60000); /* 1 minute */' })
  check('warnings for wrong comments', warnings(), {
    { 2, 20, 28, vim.diagnostic.severity.WARN, '3 * 60000 is 3 minutes, the comment says 1 minute' },
  })
  vim.api.nvim_win_set_cursor(0, { 3, 0 })
  vim.lsp.buf.code_action({ apply = true })
  local fixed = vim.wait(2000, function()
    return vim.fn.getline(3) == 'wait(3 * 60000); /* 3 minutes */'
  end)
  check('which can be fixed', fixed or vim.fn.getline(3), true)
  vim.wait(2000, function()
    return #vim.diagnostic.get(0) == 0
  end)
  check('which go away', vim.diagnostic.get(0), {})
  vim.cmd.bwipeout({ bang = true })

  -- a neovim config, where some lines do nothing
  local folder = vim.fn.tempname() .. '/nvim'
  vim.fn.mkdir(folder .. '/lua', 'p')
  vim.fn.writefile({ 'vim.o.hlsearch = false', "require('options')" }, folder .. '/init.lua')
  vim.fn.writefile({ 'vim.o.number = true', 'vim.o.hidden = true', 'vim.o.hlsearch = true', "vim.cmd('set wrap list')" }, folder .. '/lua/options.lua')
  vim.cmd.edit(folder .. '/lua/options.lua')
  vim.bo.filetype = 'lua'
  check('hints in a neovim config', warnings(), {
    { 1, 0, 19, vim.diagnostic.severity.HINT, 'neovim does this anyway' },
    { 3, 13, 17, vim.diagnostic.severity.HINT, 'neovim does this anyway' },
  })
  check('which are for code that does nothing', vim.diagnostic.get(0)[1]._tags, { unnecessary = true })
  vim.api.nvim_win_set_cursor(0, { 2, 0 })
  vim.lsp.buf.code_action({ apply = true, filter = function(action) return action.title:find('all 2') ~= nil end })
  vim.wait(2000, function()
    return vim.fn.line('$') == 3
  end)
  check('and can be deleted', vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'vim.o.number = true', 'vim.o.hlsearch = true', "vim.cmd('set list')" })
  for line, want in pairs({
    ['vim.cmd [[set formatoptions-=cro]] -- a comment'] = 'vim.cmd [[autocmd FileType * setlocal formatoptions-=c formatoptions-=r formatoptions-=o]] -- a comment',
    ["vim.opt.formatoptions:remove('r')"] = 'vim.api.nvim_create_autocmd("FileType", {\n  callback = function()\n    vim.opt_local.formatoptions:remove({ "r" })\n  end,\n})',
    ["vim.keymap.set('n', 'x', 'y', { noremap = false })"] = "vim.keymap.set('n', 'x', 'y', { remap = true })",
    ["vim.keymap.set('n', 'x', 'y', { noremap = false, remap = true })"] = "vim.keymap.set('n', 'x', 'y', { remap = true })",
    ["vim.keymap.set('n', 'x', 'y', { noremap = true })"] = "vim.keymap.set('n', 'x', 'y')",
    ["vim.keymap.set('n', 'x', 'y', { silent = true, noremap = true })"] = "vim.keymap.set('n', 'x', 'y', { silent = true })",
    ["vim.keymap.set('n', 'x', 'y', { noremap = true, silent = true })"] = "vim.keymap.set('n', 'x', 'y', { silent = true })",
  }) do
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { line })
    local changes = vim.b.changedtick
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.lsp.buf.code_action({ apply = true })
    vim.wait(2000, function()
      return vim.b.changedtick > changes
    end)
    check('or done right: ' .. line, table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), '\n'), want)
  end
  vim.cmd.bwipeout({ bang = true })
  vim.fn.delete(vim.fs.dirname(folder), 'rf')
end

vim.bo.filetype = ''
local function titles(line, col)
  return vim.iter(whatis.explain(line, col)):map(function(a) return a.title end):totable()
end
check('explain at a column', titles('h = 0x5f3759df, t = 1767225600', 4), { 'well-known number' })
check('and at its end', titles('h = 0x5f3759df, t = 1767225600', 29), { 'unix time in seconds' })
check('and next to it', titles('h = 0x5f3759df, t = 1767225600', 3), {})

-- without a word about time, a number that's years ahead can be anything, like the memory that ps lists
local far = os.time() + 8 * 365 * 86400 + 1
check('a number years ahead', whatis.notes('ada 412 ' .. far), nil)
check('and one with a name', whatis.notes('exp=' .. far) ~= nil, true)

for line, note in pairs({
  ['worker exited with exit code 137'] = 'stopped by signal 9: sigkill, often because memory ran out',
  ['Exited (137) 5 minutes ago'] = 'stopped by signal 9: sigkill, often because memory ran out',
  ['process.exit(127)'] = 'command not found',
  ['{"exitCode":143}'] = 'stopped by signal 15: sigterm, it was asked to stop',
  ['exit status of job 137'] = 'nothing',
  ['if (code == 137) {'] = 'nothing',
  ['10.0.3.7 connected to 93.184.215.14'] = 'nothing',
  ['nameserver 8.8.8.8'] = "public, google's dns",
}) do
  check('note for ' .. line, whatis.notes(line) or 'nothing', note)
end

check('a note', whatis.notes('timeout = 15 * 60 * 1000'), '15 minutes')
check('no note if a comment says the same', whatis.notes('timeout = 15 * 60 * 1000 // 15 Minutes'), nil)

for text, want in pairs({
  deadbeef = 'well-known number',
  ['de ad be ef'] = 'well-known number',
  ['be 12:30'] = 'number',
  ['ttl = 604800'] = 'duration',
  ['n = 12345'] = 'number',
  ['retry at 0x5f3759df or 12'] = 'well-known number',
  SIGUSR1 = 'signal',
}) do
  check(text, (whatis.explain(text)[1] or {}).title, want)
end
check('no value in the text', whatis.explain('hello world'), {})

-- what people type when they try it
for _, row in ipairs({
  { '42', 'the answer to life, the universe and everything' }, { '42', '0x2a', 2 }, { '1,000,000', '0xf4240' }, { '1.000.000', '0xf4240' }, { '1 000 000', '0xf4240' }, { '1,239', '0x4d7' },
  { '4242 4242 4242 4242', 'a visa card for tests, no bank gives it out' }, { '1e-9', '0.000000001' }, { '25e6', '25,000,000' }, { '1e10', '10,000,000,000' }, { '0x1.8p3', '12' }, { '0x1.fffffep+127', 'the largest 32-bit float' },
  { '0.1', '0.1000000000000000055511151231257827021181583404541015625' }, { '0.30000000000000004', 'what 0.1 + 0.2 gives with 64-bit floats, because neither of them can be stored exactly' }, { '-1', '0xffffffff' },
  { '2+2', '4' }, { '(2 + 3) * 4 - 6 / 4', '18.5' }, { '7 % 4', '3' }, { '/24', '256 addresses' }, { '1h30m', '1 hour 30 minutes' }, { '2 weeks', '14 days' }, { '500ms', '0.5' }, { 'MMXXVI', '2026' }, { '1920x1080', 'full hd (1080p)' }, { '1000x500', '500,000' },
  { '4K', '4,096 bytes, or 4,000 where it counts in 1000s' }, { 'PST', '-08:00, the us and canada, pacific coast in winter' }, { 'rebeccapurple', 'dark purple' }, { '\\n', 'a new line' }, { '.*', 'like …' }, { '?.', "goes on only if there is something, or else the result is undefined, null or nil. it's called optional chaining (javascript, c#, kotlin, swift)" },
  { 'MZ', "a windows program (.exe or .dll). it's named after mark zbikowski, who worked on ms-dos" }, { '#!/usr/bin/env python3', 'it gets run by python3, wherever that is installed' }, { 's/foo/bar/g', 'foo with bar' }, { '1.2.3-beta', 'it comes before 1.2.3 is done, so it counts as older' },
  { '978-0-13-110362-7', 'the number of a book' }, { 'HEAD~3', '3 commits back' }, { 'main...dev', 'the commits that only one of main and dev has' }, { '@{u}', 'the branch that this one follows, like origin/main' }, { 'ORIG_HEAD', 'where HEAD was before the last merge, rebase or reset. git reset --hard ORIG_HEAD goes back there' },
}) do
  check(row[1], (whatis.explain(row[1])[row[3] or 1] or {}).short, row[2])
end
for _, text in ipairs({ 'ed25519', 'MIXED', 'IIII', '555-1234-x' }) do
  check(text, whatis.explain(text), {})
end

for text, title in pairs({ ['8.8.8.8'] = 'ip address', ['137'] = 'exit code', ['1.2.3-beta.1+build5'] = 'version', ['$?'] = 'shell', ['2^10'] = 'number', ['UTC-5'] = 'time zone', ['EST5EDT'] = 'time zone', ['2026-W52'] = 'week' }) do
  check(text, (whatis.explain(text)[1] or {}).title, title)
end
check('2^64', whatis.explain('2^64')[1].short, '18,446,744,073,709,551,616')
check('2 ** 10', whatis.explain('2 ** 10')[1].short, '1,024')
check('0.1 + 0.2', whatis.explain('0.1 + 0.2')[1].rows[2][2], '0.30000000000000004, because floats only come close to most numbers')

-- calendar rules and schedules
says('RRULE:FREQ=MONTHLY;BYDAY=-1FR', 'FREQ=MONTHLY;BYDAY=-1FR', 'every month on the last friday')
says("rrulestr('FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;COUNT=10')", 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;COUNT=10', 'every 2 weeks on monday and wednesday, 10 times')
says('FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=9;BYMINUTE=0', 'FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR;BYHOUR=9;BYMINUTE=0', 'every week, monday to friday at 09:00')
says('RRULE:FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1', 'FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1', 'every month on the last workday')
says('RRULE:FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=25', 'FREQ=YEARLY;BYMONTH=12;BYMONTHDAY=25', 'every year on december 25')
says('RRULE:FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13', 'FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13', 'every month on friday, but only on day 13')
says('RRULE:FREQ=MONTHLY;BYMONTHDAY=31', 'FREQ=MONTHLY;BYMONTHDAY=31', 'careful: months without a day 31 are left out. -1 is always the last day')
says('RRULE:FREQ=DAILY;UNTIL=20271224T170000Z', 'FREQ=DAILY;UNTIL=20271224T170000Z', 'every day, until 2027-12-24 17:00 UTC')
says('ScheduleExpression: rate(5 minutes)', 'rate(5 minutes)', 'every 5 minutes')
says('ScheduleExpression: rate(1 hours)', 'rate(1 hours)', "careful: aws doesn't take this one, it has to be rate(1 hour)")
for _, line in ipairs({ 'FREQ=NEVER', 'FREQ=DAILY;INTERVAL=0', 'FREQ=DAILY;BYDAY=XX', 'rate(5 lines)', 'the freq= of it' }) do
  says(line, nil)
end

-- names that stand for something
says(';; opcode: QUERY, status: NXDOMAIN, id: 4711', 'NXDOMAIN', "this name doesn't exist")
says('status: REFUSED, flags: qr rd', 'REFUSED', 'number: 5')
says('"rcode": 2', '2', 'name: SERVFAIL')
says('DNS_PROBE_FINISHED_NO_INTERNET', 'DNS_PROBE_FINISHED_NO_INTERNET', "your dns servers don't answer, so you're probably offline")
says('license = "MIT OR Apache-2.0"', 'MIT OR Apache-2.0', 'you can pick one: MIT or Apache-2.0')
says('(MIT OR CC0-1.0)', 'MIT OR CC0-1.0', 'you can pick one: MIT or CC0-1.0')
says('"license": "MIT",', 'MIT', 'do what you want, but keep the license text and the name of the author')
says('license: apache-2.0', 'apache-2.0', 'do what you want, but keep the license and the notices, and mark the files you changed. you also get the patents of the authors')
says('// SPDX-License-Identifier: GPL-2.0-only WITH Linux-syscall-note', 'GPL-2.0-only WITH Linux-syscall-note', 'with: programs that only call the kernel can have any license')
says('"license": "UNLICENSED"', 'UNLICENSED', 'nobody else may use it')
says('License: GPL-3.0', 'GPL-3.0', "careful: an old name. it doesn't say if newer versions are fine too, so there's GPL-3.0-only and GPL-3.0-or-later now")
says('released under the GPLv3', 'GPLv3', 'in files: GPL-3.0-only or GPL-3.0-or-later')
says('{"alg":"RS256","typ":"JWT"}', 'RS256', 'the private key signs and the public one checks, with rsa and sha-256')
says('jwt.sign(data, secret, { algorithm: "HS256" })', 'HS256', 'the same secret signs and checks (hmac with sha-256), so whoever can check a token can also make one')
says('{ type: "public-key", alg: -7 }', '-7', 'name: ES256')
says('{ type: "public-key", alg: -257 }', '-257', 'name: RS256')
says('KexAlgorithms +diffie-hellman-group1-sha1', 'diffie-hellman-group1-sha1', 'agrees on a key with only 1,024 bits, which is too weak. off since openssh 7.0')
says('MACs hmac-sha2-256-etm@openssh.com,umac-128@openssh.com', 'hmac-sha2-256-etm@openssh.com', 'notices changes, with sha-256. it checks the encrypted data, which is safer')
says('MACs hmac-sha2-256-etm@openssh.com,umac-128@openssh.com', 'umac-128@openssh.com', "notices changes with 128 bits, and it's fast")
says('open(path, encoding="latin1")', 'latin1', 'same as: iso-8859-1')
says('chcp 65001 & type a.txt', '65001', 'name: utf-8')
says('codepage=850', '850', 'western europe in the console of windows')
says('Content-Type: text/html; charset=windows-1252', 'windows-1252', 'western europe in old windows programs, with one byte for each letter. iso-8859-1 plus €, curly quotes and dashes')
says('COLLATE utf8mb4_0900_ai_ci', 'utf8mb4_0900_ai_ci', 'a = A, e = é')
says('utf8mb4_ja_0900_as_cs_ks', 'utf8mb4_ja_0900_as_cs_ks', 'sorts by: the rules of unicode 9.0 with changes for japanese')
says('DEFAULT COLLATE latin1_swedish_ci', 'latin1_swedish_ci', 'sorts by: swedish rules')
says('COLLATE SQL_Latin1_General_CP1_CI_AS', 'SQL_Latin1_General_CP1_CI_AS', 'a = A, e ≠ é')
says('export TERM=xterm-kitty', 'xterm-kitty', [[kitty. other machines often don't know it, so use "kitten ssh" instead of ssh]])
says('TERM=dumb make', 'dumb', "a terminal that can't do anything, so programs only print plain text")
says('# a11y and i18n', 'a11y', 'accessibility, so people with disabilities can use it too')
for _, line in ipairs({ 'the vim and curl json files', 'MIT and Harvard', "os === 'linux'", 'Mozilla/5.0 (Macintosh)', 'xterm', 'he refused, REFUSED', 'ascii art', 'dumb luck', '{"a": 2}' }) do
  says(line, nil)
end

-- locales
says('"lang": "de-CH"', 'de-CH', 'german, switzerland')
says('"lang": "de-CH"', 'de-CH', 'numbers: 1’234’567.89')
says('LANG=pt_BR.UTF-8', 'pt_BR.UTF-8', 'dates: 24/12/2026')
says('Accept-Language: es-419, es;q=0.9', 'es-419', 'spanish, latin america')
says('locales/zh-Hant-TW.json', 'zh-Hant-TW', 'chinese, traditional chinese, taiwan')
says("n.toLocaleString('fr-FR')", 'fr-FR', "careful: the spaces in its numbers are narrow (U+202F), so they aren't equal to normal ones")
says("d.toLocaleDateString('th-TH')", 'th-TH', 'careful: the date above is december 24, 2026. dates get the year of the calendar used there')
says('learn.microsoft.com/en-us/windows', 'en-us', 'english, united states')
says('LC_ALL=C sort names.txt', 'LC_ALL=C', 'no language: english messages, B sorted before a, and 1234.5 without other signs')
says('ENV LANG=C.UTF-8', 'C.UTF-8', 'no language, but utf-8 letters')
says('{"country": "CH"}', 'CH', 'switzerland')
says('<html lang="jp">', 'jp', 'no language, japanese is ja')
says("module.Language = 'kr'", 'kr', 'kanuri, korean is ko')
says('<html lang="cs">', 'cs', 'czech')
for _, line in ipairs({ '<script setup lang="ts">', 'to-do list', 'is-it-worth-it', 'a no-no', 'as-in', 'var lang = mi.Text;', 'my_var = a_b', 'the country = us', 'de_dup', 'in-memory', 'Seq("-no-java-comments")' }) do
  says(line, nil)
end

-- time zones
says('setenv("TZ", "CET-1CEST,M3.5.0,M10.5.0/3", 1);', 'CET-1CEST,M3.5.0,M10.5.0/3', '+01:00, in summer +02:00')
says('setenv("TZ", "CET-1CEST,M3.5.0,M10.5.0/3", 1);', 'CET-1CEST,M3.5.0,M10.5.0/3', 'to: the last sunday in october at 03:00')
says('AEST-10AEDT,M10.1.0,M4.1.0/3', 'AEST-10AEDT,M10.1.0,M4.1.0/3', 'in summer: +11:00, called AEDT')
says('IST-1GMT0,M10.5.0,M3.5.0/1', 'IST-1GMT0,M10.5.0,M3.5.0/1', '+01:00, in winter +00:00')
says('<-02>2<-01>,M3.5.0/-1,M10.5.0/0', '<-02>2<-01>,M3.5.0/-1,M10.5.0/0', 'from: 23:00 on the day before the last sunday in march')
says('EET-2EEST,M3.4.4/50,M10.4.4/50', 'EET-2EEST,M3.4.4/50,M10.4.4/50', 'from: 02:00, 2 days after the fourth thursday in march')
says('export TZ=JST-9', 'JST-9', '+09:00')
says('TZ=UTC+8 date', 'UTC+8', 'careful: the sign is the other way around here. + means behind utc')
says('CRON_TZ=Australia/Sydney 0 9 * * 1', 'Australia/Sydney', '+10:00, in summer +11:00')
says('/usr/share/zoneinfo/America/Argentina/Buenos_Aires', 'America/Argentina/Buenos_Aires', '-03:00')
says('timezone: "US/Pacific"', 'US/Pacific', 'careful: an old name for America/Los_Angeles. debian 13 and ubuntu 24.04 only have it in the package tzdata-legacy')
says('TZ=Asia/Tel_Aviv', 'Asia/Tel_Aviv', 'newer name: Asia/Jerusalem')
says('TZ=Etc/GMT-5', 'Etc/GMT-5', 'careful: the sign is the wrong way around in these names, this is 5 hours ahead of utc')
for _, line in ipairs({ 'Asia/Pacific region', 'US/Canada', 'europe/berlin', 'd="M3.5.0,M10.5.0"', 'UTF-8', 'JST-9' }) do
  says(line, nil)
end
do
  local calendar = require('whatis.calendar')
  local berlin = calendar.zone('CET-1CEST,M3.5.0,M10.5.0/3')
  check('winter', calendar.clock(berlin, 1774745999).name, 'CET') -- 2026-03-29 00:59:59 utc
  check('summer', calendar.clock(berlin, 1774746000).name, 'CEST')
  check('still summer', calendar.clock(berlin, 1792889999).name, 'CEST') -- 2026-10-25 00:59:59 utc
  check('winter again', calendar.clock(berlin, 1792890000).name, 'CET')
end

-- weeks
says('week: 2026-W01', '2026-W01', '2025-12-29 to 2026-01-04')
says('2026-W53-7', '2026-W53-7', '2027-01-03')
says('2025-W53', nil)

-- who may send mail for a domain
says('@ IN TXT "v=spf1 include:_spf.google.com ip4:192.0.2.0/24 ~all"', 'v=spf1 include:_spf.google.com ip4:192.0.2.0/24 ~all', 'may send: google workspace (_spf.google.com)')
says('@ IN TXT "v=spf1 include:_spf.google.com ip4:192.0.2.0/24 ~all"', 'v=spf1 include:_spf.google.com ip4:192.0.2.0/24 ~all', 'everybody else looks suspicious')
says('"v=spf1 -all"', 'v=spf1 -all', 'nobody may send mail for this domain')
says('v=spf1 mx +all is bad', 'v=spf1 mx +all', 'everybody may send')
says('v=spf1 mx -all include:a.com', 'v=spf1 mx -all include:a.com', 'careful: what comes after all gets ignored')
says('v=spf1 a mx ptr include:a.a include:b.b include:c.c include:d.d include:e.e include:f.f include:g.g include:h.h -all', 'v=spf1 a mx ptr include:a.a include:b.b include:c.c include:d.d include:e.e include:f.f include:g.g include:h.h -all',
  'careful: it needs 11 dns lookups and only 10 are allowed, so the whole record counts as broken')
says('"v=DMARC1; p=reject; rua=mailto:a@b.c"', 'v=DMARC1; p=reject; rua=mailto:a@b.c', 'reports: once a day to a@b.c')
says('v=DMARC1; p=none', 'v=DMARC1; p=none', "careful: without rua= nobody gets a report either, so this doesn't do anything")
says('v=DKIM1; k=rsa; p=', 'v=DKIM1; k=rsa; p=', 'the key was taken back')
says('example.com. CAA 0 issue "letsencrypt.org"', '0 issue "letsencrypt.org"', 'only letsencrypt.org may make certificates for this domain')

-- addresses of databases and queues. the value, then the rows it should have
for _, one in ipairs({
  { 'postgres://ada:secret@db.example.com:5433/shop?sslmode=require', 'postgres, the database shop on db.example.com:5433, as ada', 'server: db.example.com', 'port: 5433, postgres when 5432 is taken, and yugabytedb', 'user: ada', 'password: secret',
    "sslmode: require: always encrypted, but psql and most others don't check who answers. only verify-full does" },
  { 'postgres://ada@db', nil, 'port: 5432, because none is given', 'database: none given, so it takes the one that has the name of the user' },
  { 'postgres://ada:p%40ss%23@db/shop', nil, 'password: p@ss# (%40 is @, %23 is #)' },
  { 'postgres://ada:p@ss@db/shop', nil, 'server: db, a name without a dot, so it only works in a network like the one of docker compose', 'password: p@ss. psql and others end it at the first @, so that has to be written as %40', 'database: shop' },
  { 'postgres://ada:p/ss@db:5432/shop', nil, 'password: p/ss. it ends at the /, so that has to be written as %2F', 'port: 5432, the usual one' },
  { 'postgres://ada:100%@db/shop', nil, 'password: 100%. a % in it has to be written as %25' },
  { 'postgres://db:5432/shop?user=ada@example.com', nil, 'user: ada@example.com', 'port: 5432, the usual one' },
  { 'postgres://${DB_USER:-ada}:${DB_PASS:?no password}@db:5432/shop', nil, 'user: ${DB_USER:-ada}', 'password: ${DB_PASS:?no password}', 'database: shop' },
  { 'postgres:///shop', nil, 'server: none given, so it takes the socket on this machine' },
  { 'postgres://ada:pw@/shop?host=/cloudsql/a:b:c', nil, "server: /cloudsql/a:b:c, the socket of google's cloud sql" },
  { 'postgres://db1,db2:5433/shop?target_session_attrs=read-write', nil, 'server: db2', 'order: it tries them one after the other', 'target_session_attrs: read-write: takes the first server that lets it write' },
  { 'postgres://ada:pw@aws-0-eu-central-1.pooler.supabase.com:6543/postgres?pgbouncer=true&connection_limit=1', nil, "port: 6543. the pool only lends a connection for one transaction, so prepared statements don't work", 'connection_limit: at most 1 connection at once' },
  { 'postgresql+asyncpg://ada:pw@shop.cluster-c7tj4example.eu-west-1.rds.amazonaws.com/shop', nil, 'server: shop.cluster-c7tj4example.eu-west-1.rds.amazonaws.com, the main server of a cluster on rds in eu-west-1', 'driver: asyncpg, which is what python talks to the database with' },
  { 'postgres://ada:pw@db.prod.svc.cluster.local/shop', nil, 'server: db.prod.svc.cluster.local, the service db in the namespace prod of a kubernetes cluster' },
  { 'redis://:hunter2@cache:6379/1', 'redis on cache', 'user: none, so it takes the one called default', 'password: hunter2', 'database: 1, by number. there are 16, unless somebody changed that' },
  { 'redis://hunter2@cache', nil, 'password: none. if hunter2 is the password, it needs a : in front of it', 'database: 0, because none is given' },
  { 'rediss://localhost:6380', nil, 'server: localhost, this machine. in a container, that is the container itself', 'port: 6380, redis with tls, like in azure', 'encrypted: yes, the s at the end is for that' },
  { 'mongodb://root:pw@mongo/shop', nil, 'database: shop. it also looks for the user there. authSource=admin changes that' },
  { 'mongodb://a:27017,b:27017/shop?replicaSet=rs0&w=majority&serverSelectionTimeoutMS=5000', nil, 'replicaSet: rs0, the name of the group of servers that have the same data', 'w: a write counts once most of the servers have it', 'serverSelectionTimeoutMS: waits 5 seconds for a server that it can use' },
  { 'mongodb+srv://ada:pw@shop.ab1cd.mongodb.net:27017/?retryWrites=true', nil, 'servers: it asks the dns for them, under _mongodb._tcp.shop.ab1cd.mongodb.net, which is mongodb atlas', "mistake: with +srv the address can't have a port, because the dns says it" },
  { 'amqp://guest:guest@rabbit.example.com:5672/%2F', 'rabbitmq on rabbit.example.com, as guest', 'user: guest. rabbitmq only lets guest in from the same machine, unless somebody changed that', 'virtual host: /, the one that is there from the start (vhost)' },
  { 'amqp://guest:guest@rabbit/', nil, 'user: guest', 'virtual host: one without a name. the usual one is called /, which is written as %2F here' },
  { 'mysql2://root@db/shop?pool=5', nil, 'pool: at most 5 connections for each process' },
  { 'jdbc:mysql://db/shop?useSSL=false&amp;serverTimezone=UTC', nil, 'useSSL: nothing is encrypted', 'serverTimezone: takes the times in the database as times in UTC' },
  { 'jdbc:sqlserver://db:1433;databaseName=shop;user=sa;password=pw;trustServerCertificate=true', 'sql server, the database shop on db, as sa', 'user: sa', 'trustServerCertificate: encrypted, but nobody checks who answers' },
  { 'jdbc:oracle:thin:@db.example.com:1521:orcl', nil, 'database: orcl, by its old name (sid). a / in front would make it the name of a service' },
  { 'jdbc:oracle:thin:@//db.example.com:1521/shop', nil, 'service: shop' },
  { 'jdbc:h2:mem:test', nil, "database: test, only in memory. it's gone once the last connection closes" },
  { 'jdbc:h2:mem:test;DB_CLOSE_DELAY=-1;MODE=PostgreSQL', nil, "database: test, only in memory. it's gone when the program ends", 'MODE: acts like postgresql, as well as it can' },
  { 'jdbc:sqlite:shop.db', nil, 'file: shop.db in the folder where the program runs' },
  { 'sqlite:///shop.db', nil, 'file: shop.db in the folder where the program runs, in python. sqlx in rust takes /shop.db' },
  { 'sqlite:////var/shop.db', nil, 'file: /var/shop.db' },
  { 'sqlite://shop.db?mode=rwc', nil, "mode: rwc: makes the file if it isn't there" },
  { 'sqlite::memory:', nil, "database: only in memory, so it's gone when the program ends" },
  { 'root:p@ss@tcp(127.0.0.1:3306)/shop?charset=utf8mb4&parseTime=True&loc=Local', 'mysql, the database shop on 127.0.0.1:3306', 'password: p@ss', 'charset: every letter, emojis too', 'parseTime: dates come back as time.Time in go', 'loc: dates get the time zone of this machine' },
  { 'Server=tcp:shop.database.windows.net,1433;Initial Catalog=shop;User ID=ada;Password=pw;Encrypt=True;Connection Timeout=30;', nil, 'server: shop.database.windows.net, azure sql', 'port: 1433, the usual one', 'database: shop', 'Connection Timeout: waits 30 seconds to connect' },
  { 'Server=.\\SQLEXPRESS;Database=shop;Trusted_Connection=True', nil, 'instance: SQLEXPRESS, one of several sql servers on that machine', 'Trusted_Connection: signs in as the windows user who runs the program' },
  { 'Host=db;Port=5432;Database=shop;Username=ada;Password=pw', 'postgres, the database shop on db', 'user: ada' },
  { 'Server=db;Database=shop;Uid=root;Pwd=pw', 'mysql or sql server, the database shop on db', 'password: pw' },
  { 'host=db user=ada password=pw dbname=shop port=5432 sslmode=disable TimeZone=UTC', 'postgres, the database shop on db', 'sslmode: disable: nothing is encrypted', 'TimeZone: times come in the time zone UTC' },
}) do
  local text = one[1]
  says('"' .. text .. '"', text, one[2] or one[3])
  for i = 3, #one do
    says('"' .. text .. '"', text, one[i])
  end
end
says('{ url: "redis://db:6379/1" }', 'redis://db:6379/1', 'redis on db')
says('see redis://db.', 'redis://db', 'redis on db')
says('run: psql postgres://ada:${{ secrets.PW }}@db/shop', 'postgres://ada:${{ secrets.PW }}@db/shop', 'password: ${{ secrets.PW }}')
says('url = "postgres://" + host', nil)
says('masked as mongodb+srv://ada:****@...', nil)
says('the server=x; and host=y; belong together', nil)
says('const server = http.createServer(app); server.listen(port)', nil)

-- bank accounts
says('iban = "DE89370400440532013000"', 'DE89370400440532013000', 'in germany')
says('GB82 WEST 1234 5698 7654 32', 'GB82 WEST 1234 5698 7654 32', 'branch: 123456')
says('iban = "DE88370400440532013000"', 'DE88370400440532013000', "check digits: don't fit, so there's a typo in it")
says('id = "DE88370400440532013000"', nil)

-- aws names
says('"arn:aws:s3:::logs"', 'arn:aws:s3:::logs', 'the bucket logs, but not the files in it. those need logs/*')
says('"arn:aws:s3:::logs/*"', 'arn:aws:s3:::logs/*', 'every file in the bucket logs, but not the bucket itself')
says('arn:aws:iam::123456789012:root', 'arn:aws:iam::123456789012:root', "the whole account, so everybody in it who is allowed to. it's not only the root user")
says('!Sub arn:aws:lambda:${AWS::Region}:${AWS::AccountId}:function:a', 'arn:aws:lambda:${AWS::Region}:${AWS::AccountId}:function:a', 'account: ${AWS::AccountId}')

-- hashes and fingerprints
says('SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU.', 'SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU', 'the key that github.com has, so this is really github.com')
says("script-src 'sha256-47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU='", 'sha256-47DEQpj8HBSa+/TImW+5JCeuQeRkm5NMpJWZG3hSuFU=', 'in hex: e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855')

-- what windows writes into its logs
for _, case in ipairs({
  { 'exit with code -1073741515. The', '-1073741515', 'a dll the program needs is missing' },
  { 'Exception code: 0xc0000409', '0xc0000409', 'name: STATUS_STACK_BUFFER_OVERRUN' },
  { 'status 3221225477', '3221225477', 'hex: 0xc0000005' },
  { '(HRESULT: 0x80070005 (E_ACCESSDENIED))', '0x80070005', 'no permission' },
  { 'hr=0xffffffff80004005', '0xffffffff80004005', 'name: E_FAIL' },
  { 'if (hr == E_NOINTERFACE)', 'E_NOINTERFACE', "the object can't do what the program asks for" },
  { 'install failed: 0x800F081F', '0x800F081F', "the files for it weren't found. dism needs a /source, or windows' own store of files is broken" },
  { '0x80190194', '0x80190194', 'a server answered with the http status 404' },
  { 'error 0x80370102', '0x80370102', 'name: HCS_E_HYPERV_NOT_INSTALLED' },
  { 'the bugcheck was: 0x0000001a (0x41792', '0x0000001a', 'name: MEMORY_MANAGEMENT' },
  { '* **Stop Code:** `0x00000139`', '0x00000139', 'name: KERNEL_SECURITY_CHECK_FAILURE' },
  { 'KMODE_EXCEPTION_NOT_HANDLED (1e)', 'KMODE_EXCEPTION_NOT_HANDLED (1e)', 'name: KMODE_EXCEPTION_NOT_HANDLED' },
  { '0xC1900101 - 0x20017', '0x20017', 'in the small windows that copies the new one (safe os), while it started' },
  { 'index=wineventlog EventCode=4625', '4625', 'a logon failed, the status says why' },
  { 'EventCode IN (4768, 4769)', '4769', 'somebody asked the domain controller for a kerberos ticket for a service' },
  { 'Event ID:      1000', '1000', 'a program crashed, the text says which file it was' },
  { 'sysmon EventID 10', '10', 'a program opened another one, like to read its memory' },
  { 'Logon Type:\t\t3', '3', 'over the network, like for a shared folder' },
  { 'Failure Reason:\t\t%%2313', '%%2313', 'wrong name or password' },
  { 'Sub Status:\t\t0xC0000064', '0xC0000064', "there's no user with that name" },
  { 'Result Code: 0x18', '0x18', 'wrong password' },
  { 'KRB_AP_ERR_SKEW', 'KRB_AP_ERR_SKEW', 'number: 0x25' },
  { 'Ticket Encryption Type:\t0x17', '0x17', 'rc4, weak. tickets with it are what kerberoasting is after, guessing the password of a service from its ticket' },
  { 'New UAC Value: 0x15', '0x15', 'turned off, needs no password, a normal user' },
  { 'userAccountControl: 66048', '66048', 'a normal user, the password never gets too old' },
  { '(userAccountControl:1.2.840.113556.1.4.803:=4194304)', '4194304', 'gives out kerberos answers without a password, so it can be guessed offline (as-rep roasting)' },
  { 'msDS-SupportedEncryptionTypes: 24', '24', 'aes-128, aes-256' },
  { 'pwdLastSet: 0', '0', 'the user has to pick a new password at the next logon' },
  { 'accountExpires: 9223372036854775807', '9223372036854775807', 'the account is valid forever' },
  { 'lastLogonTimestamp: 133497480000000000', '133497480000000000', '2024-01-14 23:20:00 UTC' },
  { 'maxPwdAge: -36288000000000', '-36288000000000', '42 days' },
  { 'whenCreated: 20240115093000.0Z', '20240115093000.0Z', 'unix: 1705311000' },
  { '"ticks": 638700000000000000', '638700000000000000', '2024-12-17 02:40:00 UTC' },
  { 'groupType: -2147483646', '-2147483646', 'global, for users of this domain' },
  { "GrantedAccess: '0x1410'", '0x1410', 'read its memory, look at everything about it, look at its name and state' },
  { 'Access Mask:\t\t0x10000', '0x10000', 'delete' },
  { 'SeDebugPrivilege', 'SeDebugPrivilege', 'open every program and read or change its memory. whoever has it can become the system' },
  { 'LastTaskResult : 267011', '267011', 'the task has never run yet' },
  { 'msiexec exited with exit code 1603', '1603', "the installation failed, its log says why near 'return value 3'" },
  { 'Product: X -- Error 1722. There is a problem', '1722', 'a program that the installer started failed. the log says which one' },
  { 'robocopy exit code 9', '9', "some files couldn't be copied, files were copied" },
  { 'ERROR 32 (0x00000020) Copying File', '32 (0x00000020)', 'another program uses the file' },
  { 'This device cannot start. (Code 10)', '10', "it doesn't start, often because of its driver" },
  { 'HTTP Error 500.19 - Internal Server Error', '500.19', "web.config can't be read. a module is missing, a section is locked, or there's a typo" },
  { '"Start"=dword:00000004', '00000004', 'turned off' },
  { '"A"=hex(2):43,00,3a,00,5c,00,57,00,00,00', 'hex(2):43,00,3a,00,5c,00,57,00,00,00', 'C:\\W' },
  { 'reg query HKLM\\SOFTWARE', 'HKLM', 'the settings of the whole computer' },
  { '/t REG_DWORD', 'REG_DWORD', 'a number with 32 bits' },
  { 'BUILTIN\\Users:(I)(OI)(CI)(RX)', '(I)(OI)(CI)(RX)', 'read and run (also for files and folders inside, comes from the folder above)' },
  { 'icacls d /deny bob:(W)', '(W)', 'write' },
  { 'O:BAG:SYD:P(A;OICI;FA;;;SY)(D;;WD;;;WD)', 'O:BAG:SYD:P(A;OICI;FA;;;SY)(D;;WD;;;WD)', 'everyone: may not: change permissions' },
  { '(OA;;CR;1131f6ad-9c07-11d1-f79f-00c04fc2dcd2;;AU)', '(OA;;CR;1131f6ad-9c07-11d1-f79f-00c04fc2dcd2;;AU)', 'everybody who logged on: use special rights: the right to copy active directory with its passwords, a dcsync attack needs it' },
  { "'0x00000139 (0x0000000000000003, 0xffff81021c79c990, 0xffff81021c79c8e8, 0x0)'", '0x00000139', 'name: KERNEL_SECURITY_CHECK_FAILURE' },
  { 'Faulting module name: a.dll, version: 1.0.0.0, time stamp: 0x65a5c1a2', '0x65a5c1a2', '2024-01-15 23:37:06 UTC' },
  { 'time stamp: 0xc516c2e3', '0xc516c2e3', "a number made from the program itself, it isn't a time" },
  { '2026/09/23 15:37:44 [error] open() failed', '2026/09/23 15:37:44', 'day: wednesday' },
}) do
  says(unpack(case, 1, 3))
end
for _, line in ipairs({ 'the events of 4625', 'Event ID 4.5', 'returned 1620 rows', 'Error 1406. Data too long for column', 'exit code 8', '(code 1)', 'version 500.19', 'x = 0x0000007e', 'STATUS_OK', 'E_WHATEVER', 'STATUS_PENDING = 1', 'foo:(R|W)', 'http://x/(a)', '0x80001234', 'start = 4', 'Se7enPrivilege', 'HKDF', 'the hex: 01', 'toFileTime(0)', 'logon type is unknown' }) do
  says(line, nil)
end
says('4625', '4625', 'a logon failed, the status says why', asked)
says('0x0000007e', '0x0000007e', 'name: SYSTEM_THREAD_EXCEPTION_NOT_HANDLED', asked)
says('0x1F01FF', '0x1F01FF', 'everything', asked)

-- what programs end with
for _, case in ipairs({
  { 'rsync error: some files/attrs were not transferred (see previous errors) (code 23) at main.c(1338) [sender=3.2.7]', '23', "some files weren't copied, the errors above say which" },
  { "The command '/bin/sh -c apt-get update && apt-get install -y curl git' returned a non-zero code: 100", '100', "it couldn't find, get or install something, the lines with E: say what" },
  { 'process "/bin/sh -c npm ci" did not complete successfully: exit code: 254', '254', "a file doesn't exist, often package.json" },
  { "The process '/usr/bin/git' failed with exit code 128", '128', 'it gave up, the line with fatal: says why' },
  { "Command '['git', 'checkout', 'main']' returned non-zero exit status 128.", '128', 'it gave up, the line with fatal: says why' },
  { 'make: *** [Makefile:12: test] Error 2', '2', 'the command for test failed, its own message is above' },
  { 'make[3]: *** [apps/a/b.vsimc] Error 127', '127', 'command not found' },
  { 'collect2: error: ld returned 1 exit status', '1', "the linker failed, the lines above say why, like for a function or a library that it can't find" },
  { 'mount failed: exit status 32', '32', "it couldn't be mounted, the message next to it or dmesg says why" },
  { 'systemd-fsck[359]: fsck failed with exit status 5.', '5', 'it fixed errors, there are still errors' },
  { 'x.service: Main process exited, code=killed, status=9/KILL', '9', 'stopped by signal 9: sigkill, often because memory ran out' },
  { 'x.service: Main process exited, code=exited, status=203/EXEC', '203/EXEC', "the program in ExecStart= can't be run: wrong path, not executable, or no #! line" },
  { 'Final app status: FAILED, exitCode: 15, (reason: User class threw exception', '15', 'the code of the app threw an error, the reason next to it says which' },
  { 'Exit status: -100. Diagnostics: Container released on a *lost* node', '-100', 'yarn gave it up, often because its machine went away' },
  { 'ffmpeg exited with code 4294967274', '4294967274', "an option or a value doesn't work here, the lines above say which" },
  { 'ffmpeg exited with code 2880417800', '2880417800', "there's no option with that name" },
  { 'Error: ffmpeg exited with code 254: Conversion failed!', '254', "the file or folder doesn't exist" },
  { 'The command "npm run build" exited with code 9009.', '9009', "windows doesn't know that command or program" },
  { 'python -m pytest exited with code 5', '5', 'it found no tests' },
  { 'xcodebuild: Command failed with exit code 65', '65', 'the build or the tests failed, the real error is further up' },
  { 'cargo nextest run failed with exit code 100', '100', 'some tests failed' },
  { '"rc": 100, "cmd": "apt-get install foo"', '100', "it couldn't find, get or install something, the lines with E: say what" },
  { 'check_http exited with status 2', '2', 'critical' },
  { 'Exited (255) 5 minutes ago', '255', "docker doesn't know how it ended, often because docker or the computer was restarted" },
  { 'npm ERR! errno 1', '1', 'the script failed, its own message is above' },
  { 'npm ERR! errno -2', '-2', "the file or folder doesn't exist" },
  { 'exit 130', '130', 'stopped by signal 2: sigint, ctrl+c' },
  { 'terminated with an error exit status (140)', '140', "stopped by signal 12: sigusr2, which clusters can send when the time for a job is nearly up. on macs it's sigsys" },
  { 'Process finished with exit code 138 (interrupted by signal 10:SIGBUS)', '138', "stopped by signal 10: sigusr1. on macs it's sigbus, for memory that isn't there" },
  { 'exit 148', '148', 'paused with ctrl+z on linux, fg goes on with it' },
  { 'curl exit code 28', '28', 'took too long' },
}) do
  says(unpack(case))
end
for _, line in ipairs({ 'exit code 23', 'code 23', 'the game ended (code 7)', 'rsync 3.2.7', 'node 12', 'make it 2', 'they returned 23 files', 'rsync -a a b || exit 23', 'status 23', 'exit status of 40 jobs', 'failed 23 times' }) do
  check(line, vim.tbl_filter(function(hit)
    return hit.rank < 3 and hit.answer.title:find('exit code') ~= nil
  end, hits(line)), {})
end
for text, want in pairs({
  ['rsync 23'] = "some files weren't copied, the errors above say which",
  ['grep 1'] = 'nothing found',
  ['robocopy 9'] = "some files couldn't be copied, files were copied",
  ['node 134'] = 'often out of memory, the lines above say "heap out of memory" then',
  ['unzip exited with 9'] = "the zip file doesn't exist",
  ['smartctl exit status 64'] = 'there are errors in the log of the disk',
}) do
  check(text, (whatis.explain(text)[1] or {}).short, want)
end
for text, want in pairs({ adb = { 'command' }, curl = { 'command', 'license' }, tr = { 'command', 'two letter code' } }) do
  check(text, vim.tbl_map(function(found)
    return found.title
  end, whatis.explain(text)), want)
end
check('a code that many use', vim.tbl_map(function(row)
  return row[1]
end, whatis.explain('exit code 23')[1].rows), { 'rsync', 'bundle', 'curl', 'aria2c', 'pandoc', 'others' })

-- what a flag does with exactly this value
for line, want in pairs({
  ['find . -type f,d -size +10M -mtime +30 -delete'] = { 'only files and folders', 'larger than 10 MiB', 'changed at least 31 days ago', 'deletes it' },
  ['find . -mtime -1 -mtime -7 -mtime 7 -mmin -60 -atime 0 -mtime +1h'] = { 'changed in the last 24 hours', 'changed in the last 7 days', 'changed between 7 and 8 days ago', 'changed in the last 60 minutes', 'read in the last 24 hours', 'changed more than 1 hour ago' },
  ['find . -size -100 -size 5c -maxdepth 2 -type x'] = { 'smaller than 100 blocks of 512 bytes', '5 bytes, rounded up', 'at most 2 folders deep', 'f for files, d for folders, l for links' },
  ['tail -n +5 -n20 -c 1 -3 a'] = { 'everything from line 5 on', 'the last 20 lines', 'the last byte', 'the last 3 lines' },
  ['head -n -1 -20 --lines=2 a'] = { 'all but the last line', 'the first 20 lines', 'the first 2 lines' },
  ['docker run -p 127.0.0.1:53:53/udp --publish=80 -p 7000-7010:7000-7010 -v ./a:/b:ro -v pg:/var/lib/pg nginx'] = { 'port 53 here leads to port 53 in there (udp), only for this computer', 'port 80 in there gets a free one here', 'ports 7000-7010 here lead to ports 7000-7010 in there', './a from here is /b in there, and only for reading', 'the volume pg is /var/lib/pg in there' },
  ['ssh -L 8080:localhost:80 -L 5432:db.internal:5432 -R 9000:localhost:3000 -D 1080 host'] = { 'port 8080 here leads to port 80 over there', 'port 5432 here leads to db.internal:5432, as the other side sees it', 'port 9000 over there leads to port 3000 here', 'a socks proxy on port 1080 here' },
  ['curl -m 5 --max-time 1 --retry 3 x'] = { 'gives up after 5 seconds', 'gives up after 1 second', 'tries again up to 3 times if it could help' },
}) do
  check(line, vim.list_slice(vim.tbl_map(function(row)
    return row[2]
  end, whatis.explain(line)[1].rows), 2), want)
end

-- which program of a command line ended it
for _, case in ipairs({
  { 'rsync -a src/ host:/dst', 23, 'rsync' }, { 'sudo -u bob rsync -a a b', 23, 'rsync' }, { 'cd x && rsync -a a b', 23, 'rsync' }, { "FOO=1 BAR='a b' make -j8", 2, 'make' },
  { 'cat x | grep foo', 1, 'grep' }, { 'curl -fsS https://x/y | jq .', 5, 'jq' }, { 'curl -fsS https://x/y | jq .', 22, 'curl' }, { 'xcodebuild test | xcpretty', 65, 'xcodebuild' },
  { 'python -m pytest -q', 5, 'pytest' }, { 'uv run --with x pytest', 5, 'pytest' }, { 'npx -y eslint@9 .', 1, 'eslint' }, { 'bundle exec rubocop', 1, 'rubocop' }, { 'bundle install', 5, 'bundle' }, { 'bundle exec foo', 5 },
  { 'docker run --rm -it -v a:b img pytest -q', 5, 'pytest' }, { 'docker run --rm img pytest', 125, 'docker' }, { 'docker run img foo', 127, 'docker' }, { 'kubectl exec pod -- rsync a b', 23, 'rsync' },
  { 'timeout -k 3 5 rsync -a a b', 124, 'timeout' }, { 'timeout -k 3 5 rsync -a a b', 23, 'rsync' }, { "ssh -p 22 host 'rsync -a a b'", 255, 'ssh' }, { "ssh -p 22 host 'rsync -a a b'", 23, 'rsync' },
  { 'for f in *; do rsync $f host:; done', 23, 'rsync' }, { '(cd a && wget x)', 8, 'wget' }, { 'wget "http://x/a;b&c"', 4, 'wget' }, { 'wget x; ls', 4 }, { 'wget x || curl y', 6, 'curl' }, { 'unzip a.zip 2>&1', 9, 'unzip' },
  { "bash -c 'cd x; unzip a.zip'", 9, 'unzip' }, { 'bash unzip.sh', 9 }, { 'cat <<EOF | rsync -a a b\nhello; world\nEOF', 3, 'rsync' }, { 'cargo nextest run', 100, 'cargo nextest' }, { 'gh pr checks', 8, 'gh pr checks' }, { 'gh pr list', 4, 'gh' },
  { './unzip-all', 9 }, { '', 9 }, { '"', 9 }, { 'a $(', 9 },
}) do
  local words, name = require('whatis.ended').explain(case[1], case[2])
  check(case[1] .. ' ' .. case[2], { name, words ~= nil }, { case[3], case[3] ~= nil })
end
check('any program', { require('whatis.ended').explain('./a.out', 137) }, { 'stopped by signal 9: sigkill, often because memory ran out' })
check('what the script does itself', #whatis.explain('if grep -q a b; then exit 1; fi')[1].rows > 0, true)
check('no date in ${f%.jpg}', titles('mv "$f" "${f%.jpg}.png"', 12), { 'shell' })

-- what programs get built for
says('rustup target add x86_64-unknown-linux-musl', 'x86_64-unknown-linux-musl', 'linux on 64-bit intel and amd, with musl')
says('target: aarch64-apple-darwin', 'aarch64-apple-darwin', 'macs with apple chips')
says('rg-14.1.0-x86_64-pc-windows-msvc.zip', 'x86_64-pc-windows-msvc', "windows on 64-bit intel and amd, with microsoft's tools")
says('thumbv8m.main-none-eabihf', 'thumbv8m.main-none-eabihf', 'small arm chips like the cortex-m33 (rp2350, nrf91), without a system')
says('aarch64-linux-android', 'aarch64-linux-android', 'android on 64-bit arm')
says('wasm32-unknown-unknown', 'wasm32-unknown-unknown', 'webassembly without a system, like in browsers')
says('arm-none-eabi-gcc -c a.c', 'arm-none-eabi', '32-bit arm, without a system')
says('platforms: linux/amd64,linux/arm/v7', 'linux/arm/v7', 'linux on 32-bit arm, version 7')
says('"@esbuild/darwin-arm64"', 'darwin-arm64', 'macs with apple chips')
for _, line in ipairs({ 'wasm-pack', 'arm-trusted-firmware', 'usr/arm64', 'x86-specific', 'linux-headers' }) do
  says(line, nil)
end

-- tls ciphers
says('TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256', 'TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256', 'good, in tls 1.2')
says('ssl_ciphers ECDHE-RSA-AES128-SHA:DES-CBC3-SHA;', 'ECDHE-RSA-AES128-SHA', 'only for old clients (cbc)')
says('ssl_ciphers ECDHE-RSA-AES128-SHA:DES-CBC3-SHA;', 'DES-CBC3-SHA', "don't use it, 3des is too weak")
says('TLS_AES_128_GCM_SHA256', 'TLS_AES_128_GCM_SHA256', 'good, and only in tls 1.3')
says('ssl_ciphers HIGH:!aNULL:!MD5;', '!aNULL', 'never ciphers where nobody proves who they are')
says('CipherString = DEFAULT@SECLEVEL=1', 'SECLEVEL=1', 'rsa and dh keys with 1,024 bits are allowed, which are too short today')

-- css
says('li:nth-child(3n+2) {', ':nth-child(3n+2)', 'every third one: 2, 5, 8, 11 and so on')
says('li:nth-child(-n + 3)', ':nth-child(-n + 3)', 'the first 3')
says('li:nth-last-child(n+2)', ':nth-last-child(n+2)', 'all but the last 1')
says('transition: all .2s cubic-bezier(0.34, 1.56, 0.64, 1)', 'cubic-bezier(0.34, 1.56, 0.64, 1)', 'bounces: it goes 10% too far and comes back')
says('font-size: clamp(1rem, 2.5vw, 2rem)', 'clamp(1rem, 2.5vw, 2rem)', '16px on screens up to 640px wide, 32px from 1280px on, and it grows in between')

-- git
says('git reset --hard HEAD~2', 'HEAD~2', '2 commits back')
says('git show HEAD^^', 'HEAD^^', '2 commits back')
says('git diff HEAD^2', 'HEAD^2', 'the second parent, so what the merge brought in')
says('git checkout HEAD@{2}', 'HEAD@{2}', 'where HEAD was 2 moves ago, on this machine. git reflog lists them')
says('git stash drop stash@{0}', 'stash@{0}', 'the newest stash')
says('git log @{u}..', '@{u}', 'the branch that this one follows, like origin/main')
says('@@ -12,7 +12,9 @@ function a()', '@@ -12,7 +12,9 @@', 'the 7 lines from line 12 of the old file are now the 9 lines from line 12 of the new one')
says('@@ -1 +1,2 @@', '@@ -1 +1,2 @@', 'line 1 of the old file is now the 2 lines from line 1 of the new one')
says('<<<<<<< HEAD', '<<<<<<< HEAD', 'a conflict. one side goes from here to =======, it comes from HEAD')
says('fetch = +refs/heads/*:refs/remotes/origin/*', '+refs/heads/*:refs/remotes/origin/*', 'every branch, kept as origin/the same name')
for _, line in ipairs({ 'hello @{name}', 'the HEAD of the list', 'mail@example.com', 'a = b ^ c', '=======', 'x = <<<<<<<<', 'path/../other', 'user@{host}' }) do
  says(line, nil)
end

-- rfcs and other standards
says('-- see RFC 2119', 'RFC 2119', 'what MUST, SHOULD and MAY mean in these documents')
says('// rfc2616', 'rfc2616', 'replaced by: rfc 9110, 9111 and 9112')
says('t.Format(time.RFC3339)', 'RFC3339', 'dates like 2026-12-23T12:00:00Z, a stricter iso 8601')
says('(RFC 7231, section 6.5.1).', 'RFC 7231, section 6.5.1', 'more: https://www.rfc-editor.org/rfc/rfc7231#section-6.5.1')
says('see section 6.5 of [RFC7231].', 'RFC7231', 'more: https://www.rfc-editor.org/rfc/rfc7231#section-6.5')
says('https://tools.ietf.org/html/rfc6265#section-5.4', 'rfc6265#section-5.4', 'more: https://www.rfc-editor.org/rfc/rfc6265#section-5.4')
says('RFC 8878 §3.1.1.1.1 says', 'RFC 8878 §3.1.1.1.1', 'more: https://www.rfc-editor.org/rfc/rfc8878#section-3.1.1.1.1')
says('RFC 10107', 'RFC 10107', 'more: https://www.rfc-editor.org/rfc/rfc10107', asked)
says('# PEP 8', 'PEP 8', 'how python code should look: 4 spaces, 79 characters a line, snake_case')
says('https://peps.python.org/pep-0563/', 'pep-0563', 'replaced by: pep 649 and 749')
says('PEP 572', 'PEP 572', 'since: python 3.8')
says('PEP 505', 'PEP 505', 'status: put off')
says('fixes CVE-2021-44228', 'CVE-2021-44228', 'log4shell, log4j ran code out of what it logged')
says('fixes CVE-2021-4034', 'CVE-2021-4034', 'pwnkit, pkexec gave root to everybody')
says('fixes CVE-2023-12345', 'CVE-2023-12345', 'more: https://www.cve.org/CVERecord?id=CVE-2023-12345')
says('GHSA-JFH8-c2jp-5v3q', 'GHSA-JFH8-c2jp-5v3q', 'more: https://github.com/advisories/GHSA-jfh8-c2jp-5v3q')
says('RUSTSEC-2021-0124', 'RUSTSEC-2021-0124', 'more: https://rustsec.org/advisories/RUSTSEC-2021-0124.html')
says('tags: external/cwe/cwe-079', 'cwe-079', 'cross-site scripting (xss), input ends up as code in a web page')
says('an ISO 8601 date', 'ISO 8601', 'dates like 2026-12-23T12:00:00Z and durations like P1DT2H')
says('charset=ISO-8859-15', 'ISO-8859-15', 'latin 9, western europe with one byte for each letter and with €')
says('char *iso_8859_1_to_utf_8', 'iso_8859_1', 'latin 1, letters for western europe')
says('ISO/IEC 14882:2020', 'ISO/IEC 14882:2020', 'version: c++20')
says('IEEE Std 1003.1-2017', 'IEEE Std 1003.1', 'posix')
says('IEEE 754 floats', 'IEEE 754', 'floats, how computers store numbers like 0.1')
says('mode 802.3ad', '802.3ad', 'several cables as one (lacp)')
says('WPA3 (802.11ax)', '802.11ax', 'wifi 6')
says('tc39.es/ecma262', 'ecma262', 'javascript')
says('FIPS 186-4', 'FIPS 186-4', 'dsa, rsa and ecdsa signatures, and the curves p-256 and others')
says('NIST SP 800-38D', 'SP 800-38D', 'gcm')
says('a BCP 47 tag', 'BCP 47', 'language tags like en-US')
says('since JEP 444', 'JEP 444', 'virtual threads')
says('JSR-305 annotations', 'JSR-305', '@Nullable, @Nonnull and others. it was never finished')
says('contract A is ERC721', 'ERC721', 'nfts')
says('EIP-1559 fees', 'EIP-1559', 'a base fee that gets burned')
says('a BIP39 seed', 'BIP39', '12 or 24 words as a backup')
for _, line in ipairs({ '--ecma6', 'pep talk 7', 'isolated 100', 'erc 7', 'strip 39', 'a perfc 2119', 'sp 800', 'version 802.4', 'PEP 4242', 'JEP 999' }) do
  says(line, nil)
end

-- json without spaces
says('{"cron":"0 9 * * 1-5","tz":"utc"}', '0 9 * * 1-5', 'at 09:00, monday to friday')
says('{"level":"error","time":1767225600}', '1767225600', '2026-01-01 00:00:00 UTC', asked)

-- commands and their flags
local sh = { path = 'a.sh', ft = 'sh' }
says('tar -xzf a.tgz', '-xzf', 'takes the files out, packed with gzip (.tar.gz, .tgz), which archive. - is what comes in or goes out', sh)
says('tar xzf a.tgz', 'xzf', 'takes the files out, packed with gzip (.tar.gz, .tgz), which archive. - is what comes in or goes out', sh)
says('git -C dir commit -qam "fix"', '-qam', 'says nothing, everything that changed, but no new files, the message', sh)
says('sudo -u ada rm -rf build', '-rf', "folders too, with everything in them, never asks, and doesn't complain about files that aren't there", sh)
says('ssh -v host rm -r x', '-r', 'folders too, with everything in them', sh)
says('docker run --rm -p 8080:80 nginx', '-p', 'port 8080 here leads to port 80 in there', sh)
says('docker run nginx -p 80', '-p', nil, sh)
says('find . -name "*.o" -exec rm -f {} +', '-f', "never asks, and doesn't complain about files that aren't there", sh)
says('sort -t, -k2', '-t', "what's between the fields", sh)
says('head -20 a.txt', '-20', 'the first 20 lines', sh)
says('echo "$(date -u)" | cut -d" " -f1', '-u', 'in utc', sh)
says('ls -la # rm -rf x', '-rf', nil, sh)
says('  -xzf a.tgz', '-xzf', 'takes the files out, packed with gzip (.tar.gz, .tgz), which archive. - is what comes in or goes out', { path = 'a.sh', ft = 'sh', lines = function() return { 'tar -v \\', '  -xzf a.tgz' } end })
says('RUN apt-get install -y curl', '-y', "doesn't ask", { path = 'Dockerfile', ft = 'dockerfile' })
says('\t@$(CC) -c $<', '-c', 'only compiles, without linking', { path = 'Makefile', ft = 'make' })
says('CFLAGS += -Wall -O2', '-O2', 'optimizes', { path = 'Makefile', ft = 'make' })
says('    "test": "NODE_ENV=test jest --ci",', '--ci', "doesn't write new snapshots", { path = 'package.json', ft = 'json' })
says('cmd := exec.Command("git", "log", "--oneline")', '--oneline', 'one line for each', { path = 'a.go', ft = 'go' })
says("subprocess.run(['tar', '-tf', name])", '-tf', "lists what's in it, which archive. - is what comes in or goes out", { path = 'a.py', ft = 'python' })
says('Run `chmod -R 755 dir` first.', '-R', 'the folder and everything in it', { path = 'a.md', ft = 'markdown' })
says('use top -down thinking', nil, nil, { path = 'a.md', ft = 'markdown' })
says('fd = -1;', '-1', nil, { path = 'a.c', ft = 'c' })
says('x = sort -n;', '-n', nil, { path = 'a.c', ft = 'c' })

local function command(text)
  local answer = whatis.explain(text)[1]
  return answer and answer.title == 'command' and table.concat(vim.tbl_map(function(row) return row[1] end, answer.rows), ', ') or nil
end
for text, want in pairs({
  ['tar -xzvf backup.tar.gz'] = 'tar, -x, -z, -v, -f backup.tar.gz',
  ['/usr/bin/tar xzfC a.tgz /tmp'] = 'tar, x, z, f a.tgz, C /tmp',
  ['$ git commit -am "x"'] = 'git commit, -a, -m "x"',
  ['npm i -D jest && npx jest --ci'] = 'npm i, -D, npx, jest, --ci',
  ["cut -d' ' -f1"] = "cut, -d' ', -f1",
  ["ssh -p 2222 host 'tar -c x' | tar -x"] = 'ssh, -p 2222, tar, -c, tar, -x',
  ['docker run \\\n  --rm \\\n  alpine sh -c "ls -l"'] = 'docker run, --rm, sh, -c "ls -l", ls, -l',
  ['python3 -m venv .venv'] = 'python3 -m venv',
  ['cargo --version'] = 'cargo, --version',
  ['cargo install --version 1.2 x'] = 'cargo install, --version 1.2',
  ['cargo test -- --nocapture'] = 'cargo test, --nocapture', ['ls -l long'] = 'ls, -l',
  ['ssh -vvv host'] = 'ssh, -vvv',
  ['kill -9 42'] = 'kill, -9',
  ['rm -rf ~'] = 'rm, -r, -f, ~',
  ['java -jar a.jar -v'] = 'java, -jar a.jar',
  ['dd if=a.iso of=/dev/sda bs=4M'] = 'dd, if=a.iso, of=/dev/sda, bs=4M',
  ['less'] = 'less',
}) do
  check(text, command(text), want)
end
for _, text in ipairs({ 'find the cat', 'hello -v', 'make sense', 'date', '--force' }) do
  local answer = whatis.explain(text)[1]
  check(text .. ' is not a command', answer and answer.title == 'command' and #answer.rows > 1 or false, false)
end
check('a command and what is in it', vim.tbl_map(function(a) return a.title end, whatis.explain('chmod -R 0640 dir')), { 'command', 'file mode' })

do -- the list of commands
  local list = require('whatis.commands')
  local wrong = {}
  for name, of in pairs(list.same) do
    wrong[#wrong + 1] = not list.commands[of] and name or nil
  end
  for name, of in pairs(list.variables) do
    wrong[#wrong + 1] = not list.commands[of] and name or nil
  end
  for name, entry in pairs(list.commands) do
    for _, other in ipairs({ entry.also or name, entry.behind or name, not name:find('^python %-m') and name:match('^(.*) ') or name }) do
      wrong[#wrong + 1] = not list.commands[other] and name .. ' needs ' .. other or nil
    end
    local seen = {}
    for _, line in ipairs(vim.split(entry[2] or '', '\n', { trimempty = true })) do
      local names, means = line:match('^([^|]+)|([^|%s].*)$')
      for word in (names or ''):gmatch('%S+') do
        wrong[#wrong + 1] = seen[word] and name .. ' has two ' .. word or nil
        seen[word] = true
      end
      wrong[#wrong + 1] = not means and name .. ': ' .. line or nil
    end
  end
  check('every command is written right', wrong, {})
end

-- formats that fill values into a text
local c, py, rs = { path = 'a.c', ft = 'c' }, { path = 'a.py', ft = 'python' }, { path = 'a.rs', ft = 'rust' }
says('  printf("%05.2f\\n", x);', '%05.2f', 'means: a number with 2 digits after the point, at least 5 wide, zeros in front', c)
says('  printf("%05.2f\\n", x);', '%05.2f', 'gives: 03.14 for 3.14159', c)
says('  snprintf(s, n, "%.*s", len, p);', '%.*s', 'means: the first letters of a text, the value in front of it says how many', c)
says('  log_info("%zu bytes", n);', '%zu', 'z: size_t', c)
says('  strftime(s, n, "%d %b", t);', '%d', nil, c)
says('  sscanf(line, "%63s", name);', '%63s', 'reads one word, up to a space or the end of the line, at most 63 letters', c)
says('  scanf("%s", name);', '%s', 'careful: without a width like %63s it can write past the end of the variable', c)
says('  url = "https://a.b/c%2Fd%20e";', '%20e', nil, c)
says('\treturn fmt.Errorf("open %s: %w", path, err)', '%w', 'an error. errors.Is and errors.As still find it', { path = 'a.go', ft = 'go' })
says('\tlog.Printf("%+v", x)', '%+v', 'like {X:1 Y:2}', { path = 'a.go', ft = 'go' })
says("logging.basicConfig(format='%(asctime)s %(levelname)-8s')", '%(levelname)-8s', 'means: the level, like INFO, at least 8 wide, spaces after it', py)
says('print(f"{total:>10,.2f} {name!r}")', ':>10,.2f}', 'gives: 1,234,567.89 for 1234567.891', py)
says('print(f"{total:>10,.2f} {name!r}")', '!r}', 'the way repr() shows it', py)
says('print("{:.1%}".format(x))', '{:.1%}', 'gives: 12.3% for 0.1234', py)
says('print(f"{now:%H:%M}")', '%H:%M', 'like 18:00', py)
says('cur.execute("select * from a where b = %s", (x,))', nil, nil, py)
says('    println!("{:#?} {x:02x}", y);', '{:#?}', 'anything, the way programmers read it (Debug), over several lines', rs)
says('    println!("{:#?} {x:02x}", y);', ':02x}', 'like 0a', rs)
says('Console.WriteLine($"{price:N2} {Guid.NewGuid():N}");', ':N2}', 'gives: 1,234,567.89 for 1234567.891', { path = 'a.cs', ft = 'cs' })
says('Console.WriteLine($"{price:N2} {Guid.NewGuid():N}");', ':N}', 'a guid the 32 digits without the dashes', { path = 'a.cs', ft = 'cs' })
says('new DecimalFormat("#,##0.00")', '#,##0.00', 'like 1,234,567.89', { path = 'a.java', ft = 'java' })
says('String.format("%,d", n)', '%,d', 'like 1,234,567', { path = 'a.java', ft = 'java' })
says('<string name="a">%1$s left</string>', '%1$s', 'value: number 1', { path = 'strings.xml', ft = 'xml' })
says("printf '%s\\n' \"$x\"", '%s', 'a text', { path = 'a.sh', ft = 'sh' })
says('s:gsub("%s+", "")', '%s', nil, { path = 'a.lua', ft = 'lua' })
says('#define RATE 100 // 50% default', nil, nil, c)

do -- what the languages really print, compared with 25,000 formats
  local printf = require('whatis.printf')
  for family, list in pairs({
    c = { ['%-8.3f'] = '"3.142   " for 3.14159', ['%+.2e'] = '+1.23e+03 for 1234.5678', ['%#010x'] = '0x000000ff for 255', ['%08.3d'] = '"     042" for 42', ['%.3g'] = '1.23e+03 for 1234.5678', ['%5.1f'] = '"  3.1" for 3.14159' },
    python = { ['%+x'] = '+ff for 255', ['%#o'] = '0o10 for 8', ['%012.2x'] = '0000000000ff for 255' }, go = { ['%08b'] = '00000101 for 5', ['%x'] = 'ff for 255' },
    java = { ['%,.2f'] = '1,234,567.89 for 1234567.891', ['%.10g'] = '1234.567800 for 1234.5678' }, php = { ["%'*10d"] = '********42 for 42', ['%.2e'] = '1.23e+3 for 1234.5678' },
  }) do
    for text, want in pairs(list) do
      local rows = printf.rows(assert(printf.percent(text, 1, family)))
      check(family .. ' ' .. text, rows[2][2], want)
    end
  end
  for text, want in pairs({
    ['python 08.3f'] = '0003.142 for 3.14159', ['python *^9'] = '***abc*** for abc', ['python _d'] = '1_234_567 for 1234567', ['python <05d'] = '42000 for 42', ['rust <05'] = '00042 for 42', ['rust .2e'] = '1.23e3 for 1234.5678',
    ['rust #X'] = '0xFF for 255', ['python #X'] = '0XFF for 255', ['cpp #06x'] = '0x00ff for 255', ['python 05s'] = 'abc00 for abc',
  }) do
    local family, spec = text:match('^(%l+) (.*)$')
    check(text, printf.rows(assert(printf.colon(spec, family)))[2][2], want)
  end
  for family, list in pairs({ java = { '%.2d', '%-d', '%+s', '%, x' }, php = { '%#x', '%.2d' }, c = { '%y', '%', '%5' }, python = { '%b' } }) do
    for _, text in ipairs(list) do
      check(family .. " doesn't take " .. text, printf.percent(text, 1, family), nil)
    end
  end
end

-- windows
local bat = { path = 'a.bat', ft = 'dosbatch' }
says('cd /d "%~dp0"', '%~dp0', 'the folder that this script is in, with a \\ at the end', bat)
says('cd /d "%~dp0"', '%~dp0', 'gives: C:\\tools\\ for C:\\tools\\build.bat', bat)
says('for %%f in (*.txt) do echo %%~nxf', '%%~nxf', 'means: the name of f', bat)
says('set y=%DATE:~-4%', '%DATE:~-4%', 'gives: jklm for abcdefghijklm', bat)
says('set v=%v: =% & set w=%v:a=b%', '%v:a=b%', 'v with "b" for each "a"', bat)
says('if %ERRORLEVEL% neq 0 exit /b 1', '%ERRORLEVEL%', 'the exit code of the last command, 0 if it worked', bat)
says('call x.bat %1 %*', '%*', 'all arguments', bat)
says('set "a=%dest%\\%sss%_microsoft-*.manifest"', nil, nil, bat)
says('%~dp0', '%~dp0', 'the folder that this script is in, with a \\ at the end', asked)
says('%PATH%', '%PATH%', 'the folders where commands get looked for, with ; between them', asked)

-- vim's options
local rc, conf = { path = '.vimrc', ft = 'vim' }, { path = 'lua/options.lua', ft = 'lua' }
says('set formatoptions-=cro', 'cro', 'r: enter in a comment starts the next line as a comment too', rc)
says('set formatoptions-=cro', 'cro', 'careful: only takes them out if they come right after each other, like cro. one -= for each always works', rc)
says('set formatoptions-=o', 'o', 'careful: many file types set this again when a file opens, so it only stays if an autocommand for FileType does it', rc)
check('an autocommand comes after the file types', #hits('autocmd FileType * setlocal fo-=o', rc)[2].answer.rows, 3)
says('set nowrap ts=4 so=3 " short lines', '4', 'a tab is 4 columns wide', rc)
says('set nowrap ts=4 so=3 " short lines', 'nowrap', 'turns this off: lines that are too long go on in the next row', rc)
says('set statusline +=%<%f\\ %m%=%l/%L', '%<%f\\ %m%=%l/%L', '%m: [+] if there are changes, [-] if it can\'t be changed', rc)
says('nnoremap <leader>w :set wrap! wrap?<CR>', 'wrap', 'switches this on or off: lines that are too long go on in the next row', rc)
says([[let &t_SI = "\<Esc>[6 q"]], [[\<Esc>[6 q]], 'make the cursor a bar', rc)
says('let &ts = 8', '8', 'a tab is 8 columns wide', rc)
says('set x=5', nil, nil, rc)
says("vim.opt.completeopt = { 'menu', 'noselect' }", "{ 'menu', 'noselect' }", "noselect: doesn't choose the first match for you", conf)
says("vim.opt.listchars = { tab = '» ', trail = '·' }", "{ tab = '» ', trail = '·' }", 'tab: tabs, as » and then blank', conf)
says("vim.opt.formatoptions:remove('cro')", "'cro'", "careful: takes nothing out before neovim 0.13, and since then only if they come right after each other. { 'c', 'r', 'o' } always works", conf)
says("vim.opt.fo = vim.opt.fo - 'a' + 'j'", "'j'", 'careful: neovim 0.13 stops with an error here, only one + or - works now. :append and :remove always work', conf)
says("vim.opt.shortmess:append({ 's', 'I' })", "{ 's', 'I' }", "careful: a list of letters only works since neovim 0.13. 'sI' works in every version", conf)
says("vim.o.mouse = ''", "''", 'empty: the terminal handles the mouse, so selecting works like in other programs', conf)
says('vim.wo[win].signcolumn = "yes:2"', '"yes:2"', 'always there, with room for 2 signs', conf)
says("vim.api.nvim_set_option_value('buftype', 'nofile', { buf = b })", "'nofile'", "it doesn't belong to a file and never gets saved", conf)
says('return { lines = 5, number = 3, wrap = true }', nil, nil, conf)
says("  eob = ' ',", "eob = ' '", 'eob: the lines after the end of the file, left blank', { path = 'a.lua', ft = 'lua', line = "  eob = ' ',", lines = function() return { 'fillchars = {', "  eob = ' ',", '}' } end })
says("  eob = ' ',", nil, nil, conf)
says('/* vi:set ft=c ts=4 sw=4 et: */', 'vi:set ft=c ts=4 sw=4 et', 'expandtab: the tab key writes spaces', c)
says('# vim: noet ts=8', 'vim: noet ts=8', 'tabstop=8: a tab is 8 columns wide', py)
says('# vim: a good editor', nil, nil, py)
says('set -e x=5', nil, nil, { path = 'a.txt' })
says('set ts=2 sw=2 et', 'set ts=2 sw=2 et', 'expandtab: the tab key writes spaces', asked)
says('%f:%l:%c:%m', '%f:%l:%c:%m', '%m: the message', asked)
says("'100,<50,s10,h", "'100,<50,s10,h", '<50: up to 50 lines of each register', asked)
says('n-v-c:block,i:ver25', 'n-v-c:block,i:ver25', 'i: insert: a line on the left, 25% of a letter wide', asked)

if vim.api.nvim_get_all_options_info then -- everything that this neovim has
  local options, off = require('whatis.options'), {}
  for name, info in pairs(vim.api.nvim_get_all_options_info()) do
    local option = options.get(name)
    if not option or info.shortname ~= option.short or (info.type == 'boolean') ~= (option.sort == 'on') then
      off[#off + 1] = name
    end
  end
  check('every option is there', off, {})
  for name, value in pairs({ formatoptions = 'tcqj', shortmess = 'ltToOCF', cpoptions = 'aABceFs_', whichwrap = 'b,s', guicursor = vim.o.guicursor, completeopt = vim.o.completeopt, diffopt = vim.o.diffopt, sessionoptions = vim.o.sessionoptions, foldopen = vim.o.foldopen, shada = vim.o.shada, listchars = vim.o.listchars, wildmode = 'longest:full,full' }) do
    local option, letters = options.get(name), 0
    for _, row in ipairs((options.explain(option, '=', value, nil, {})).rows) do
      letters = letters + (row[1] ~= 'vim' and row[1] ~= name and 1 or 0)
    end
    check('all of ' .. name, letters, option.sort == 'flags' and #value:gsub(',', '') or #vim.split(value, ','))
  end
end

-- names of colors, but not the ones that everybody knows
says('  color: papayawhip;', 'papayawhip', 'very light yellow', { path = 'a.css', ft = 'css' })
says('  background: tomato;', 'tomato', 'red', { path = 'a.css', ft = 'css' })
says('  color: red;', nil, nil, { path = 'a.css', ft = 'css' })
says('  color: inherit;', nil, nil, { path = 'a.css', ft = 'css' })

local several = whatis.explain('fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453) + 0x5f3759df')
check('several values, from left to right', vim.tbl_map(function(a) return a.text end, several), { '12.9898, 78.233, 43758.5453', '0x5f3759df' })
check('and which is which', whatis.render(several)[4], 'well-known number  0x5f3759df')

local function parts(line, col)
  return vim.tbl_map(function(value)
    return line:sub(value.from, value.to)
  end, whatis.values(line, col))
end
check('values without plain numbers', parts('took 12345 at 1767225600, Exited (137)'), { '1767225600', '137' })
check('any value at a column', parts('took 12345 at 1767225600, Exited (137)', 6), { '12345' })
check('nothing at a column', parts('took 12345 at 1767225600', 2), {})

-- comments that say something else than the value in front of them
local checker = require('whatis.check')
local function compare(path, line, above, below)
  local finds, right, _, schedules = checker.lines({ above or '', line, below }, path)
  return finds[1] and checker.message(finds[1].lie) or right > schedules and 'right' or schedules > 0 and 'a schedule' or 'nothing'
end
for _, case in ipairs({
  { 'a.ts', 'maxAge: 60 * 60 * 24 * 7, // 1 day', '60 * 60 * 24 * 7 is 7 days, the comment says 1 day' },
  { 'a.ts', 'const TIMEOUT = 3 * 60000 // 1 minute', '3 * 60000 is 3 minutes, the comment says 1 minute' },
  { 'a.ts', "expiresIn: '7d', // 30 days", '7d is 7 days, the comment says 30 days' },
  { 'a.js', 'timeout: 10 * 60 * 60 * 1000 // 10 minutes', '10 * 60 * 60 * 1000 is 10 hours, the comment says 10 minutes' },
  { 'a.js', 'new Date(now - 30 * 24 * 60 * 60 * 1000), // 7 days ago', '30 * 24 * 60 * 60 * 1000 is 30 days, the comment says 7 days' },
  { 'a.js', 'wait(30 * 60 * 1000) // 1 hour 30 minutes', '30 * 60 * 1000 is 30 minutes, the comment says 1 hour 30 minutes' },
  { 'a.php', "'max-age' => 10 * 60 * 60, // 10 min, max age for chrome", '10 * 60 * 60 is 10 hours, the comment says 10 min' },
  { 'a.go', 'const timeout = 5 * time.Minute // 10 minutes', '5 * time.Minute is 5 minutes, the comment says 10 minutes' },
  { 'a.go', 'maxBuffer = 128 << 20 // 64MB (64*1024*1024)', '128 << 20 is 128 MB, the comment says 64MB' },
  { 'a.rs', 'timeout: Duration::from_secs(60), // 5 minutes', 'Duration::from_secs(60) is 1 minute, the comment says 5 minutes' },
  { 'a.java', 'static final int MAX = 64 * 1024 * 1024; //64KB', '64 * 1024 * 1024 is 64 MB, the comment says 64KB' },
  { 'a.java', 'wait(TimeUnit.MINUTES.toMillis(5)); // 10 minutes', 'TimeUnit.MINUTES.toMillis(5) is 5 minutes, the comment says 10 minutes' },
  { 'a.cc', 'constexpr auto kTimeoutMs = 6000; // 4 seconds timeout', '6000 is 6 seconds, the comment says 4 seconds' },
  { 'a.h', '.double_click_us = 240000,  // 150ms', '240000 is 240 ms, the comment says 150ms' },
  { 'a.h', '#define BLOCKSIZE_MAX 0x3200000 /* 32MB */', '0x3200000 is 50 MB, the comment says 32MB' },
  { 'a.py', 'timeout = 14400  # 3 hours', '14400 is 4 hours, the comment says 3 hours' },
  { 'a.rb', 'expires_in: 5.minutes # 10 minutes', '5.minutes is 5 minutes, the comment says 10 minutes' },
  { 'a.sh', 'sleep 300 # 10 min', '300 is 5 minutes, the comment says 10 min' },
  { 'a.yml', '  interval: 5m # every 10 minutes', '5m is 5 minutes, the comment says 10 minutes' },
  { 'a.yml', '  memory: 512Mi # 1GB', '512Mi is 512 MB, the comment says 1GB' },
  { 'a.c', 'sleep(600); // 5 minutes', '600 is 10 minutes, the comment says 5 minutes' },
  { 'a.rb', 'let(:start) { 1800.hours.ago } # 1600 hours in the past', '1800.hours is 75 days, the comment says 1600 hours' },
  { 'a.c', 'usleep(300 * 1000); // 50ms', '300 * 1000 is 300 ms, the comment says 50ms' },
  { 'a.js', 'animation.duration = 3000 // 1 sec', '3000 is 3 seconds, the comment says 1 sec' },
  -- these are right
  { 'a.js', 'maxAge: 60 * 60 * 24 * 7 // a week' },
  { 'a.js', 'setTimeout(poll, 5 * 60 * 1000) // ~5 minutes' },
  { 'a.js', 'wait(5400) // 1 hour 30 minutes' },
  { 'a.js', 'const day = 86400 // 24h' },
  { 'a.js', 'const limit = 1 << 20 // 1 MiB' },
  { 'a.js', 'const limit = 5e6 // 5MB' },
  { 'a.c', '#define SIZE 65536 /* 64K */' },
  { 'a.c', 'usleep(500000); // 500ms' },
  { 'a.go', 'time.Sleep(90 * time.Second) // 1.5 minutes' },
  { 'a.py', 'timedelta(days=1, hours=12)  # 36 hours' },
  { 'a.py', 'timeout = 99999  # about 27 hours' },
  { 'a.py', 'expires = 15552000  # 6 months' },
  { 'a.go', 'store(t, 2, now-60) // a minute ago' },
  { 'a.rs', 'let time = Timestamp::from_second(1_700_000_000 - 300); // 5m ago' },
  { 'a.dart', 'size: 190 * 1024 * 1024, // ~182 MB' },
  { 'a.lua', 'test(64*1024*1000) -- 64MB' },
  { 'a.c', 'const uint16_t delay_10ms = 3600 / 10; // 3.6 seconds' },
  -- and these can't be compared
  { 'a.js', 'const frames = 60 // 1 second', 'nothing' },
  { 'a.js', 'const pages = 12 // 5 minutes', 'nothing' },
  { 'a.js', 'wait(5 * step * 1000) // 10 seconds', 'nothing' },
  { 'a.js', 'wait(end - 1000) // 10 seconds', 'nothing' },
  { 'a.js', 'wait(60000) // 5 times longer than before', 'nothing' },
  { 'a.js', "get('https://example.com/60') // 10 seconds", 'nothing' },
  { 'a.js', 'const text = "60 // 5 minutes"', 'nothing' },
  { 'a.c', 'x = 0x40; // 5 minutes', 'nothing' },
  { 'a.js', 'wait(60000 // 10 minutes', 'nothing', above = 'wait(10 *' },
  { 'a.js', 'wait(60 // 10 minutes', 'nothing', below = '  * 10 * 1000)' },
  { 'a.md', 'wait 60 // 5 minutes', 'nothing' },
  { 'a.ts', 'const TIMEOUT = 3 * 60000 // 1 minute, wat-ignore', 'nothing' },
  { 'a.yml', "- cron: '30 * * * *'", 'nothing', above = '# every 30 minutes (wat-ignore)' },
  { 'a.js', 'test({ latencyMs: 35 }) // up to 36 ms', 'nothing' },
  { 'a.yml', 'poll_interval: 1s # 100ms..1m', 'nothing' },
  { 'a.go', 'user.ExpiresAt = time.Now().Add(10 * time.Millisecond) // within 30s', 'nothing' },
  { 'a.go', 'cache("a", 12, time.Hour) // 7 s', 'nothing' },
  { 'a.lua', 'local days = 24 * 60 -- 24 hours, 60 minutes' },
  { 'a.cpp', 'const size_t kSize = 8192; // 4 KiB-aligned', 'nothing' },
  { 'a.cpp', 'file.max_size = 40 * 1024 * 1024; // 30MB to the cap', 'nothing' },
  { 'a.cpp', 'auto *pong = reinterpret_cast<float *>((uintptr_t)(320 * 1024)); // 64 KB', 'nothing' },
  { 'a.py', 'mark(first + relativedelta(days=2), "Half Day")  # half day', 'nothing' },
  { 'a.c', 'set_timeout(13560000 / 1000 / (8 * 16) * 1000); // 2 seconds timeout', 'nothing' },
  -- these count something else than seconds: halves, tenths, hundredths, frames, ticks, samples and what bluetooth uses
  { 'a.c', '#define POLL_TIMEOUT 30 /* 15 seconds */', 'nothing' },
  { 'a.c', 'int timeout = 30; // 3 seconds', 'nothing' },
  { 'a.c', 'params.timeout = 400; // 4s', 'nothing' },
  { 'a.js', 'const WAIT_TIMEOUT = 300 /* ~5s max */', 'nothing' },
  { 'a.kt', 'interval = 40 // 50 ms', 'nothing' },
  { 'a.java', 'private static final int BLEED_DURATION = 80; // 4 seconds', 'nothing' },
  { 'a.js', 'const DURATION = 160000; // 10 seconds', 'nothing' },
  { 'a.c', 'unsigned int timeout = 5 * 60; // 5 seconds', 'nothing' },
  { 'a.c', 'uint64_t often = 10ULL * NANOSEC; /* every 10 seconds */', 'nothing' },
  { 'a.c', 'usleep(4); // 3.3 us', 'nothing' },
  { 'a.c', 'usleep(100000); /* 2 s */', 'nothing', above = 'for (int i = 0; i < 20; i++) {' },
  { 'a.c', 'usleep(100000); /* 2 s */', '100000 is 100 ms, the comment says 2 s', above = 'while (1) {' },
  { 'a.swift', 'usleep(250_000) // Wait 100ms', '250_000 is 250 ms, the comment says 100ms', above = 'while attempts < 20 {' },
  { 'a.py', 'timer.setInterval(30)  # 11 s in the app', 'nothing' },
  { 'a.go', '{27 * time.Second, 33 * time.Second}, // 30s ±10%', 'nothing' },
  { 'a.rs', 'send(ms(32_000), 64, true); // 3_000 ms delay', 'nothing' },
  -- schedules
  { 'a.yml', "- cron: '0 */12 * * *' # Run every 4 hours", '0 */12 * * * is every 12 hours, the comment says every 4 hours' },
  { 'a.yml', "- cron: '30 6 * * *'", '30 6 * * * is at 06:30 every day, the comment says every weekday', above = '  # every weekday at 6:30' },
  { 'a.yml', "- cron: '03 1 * * MON-FRI'", 'nothing', above = '# Run every morning to detect broken dependencies' },
  { '.github/workflows/a.yml', "- cron: '0 20 * * SUN' # every Sunday at 20 am UTC", 'right' },
  { 'a.go', 'SyncSchedule = "0 30 * * * *" // every half hour', '0 30 * * * * is every hour at :30, the comment says every half hour' },
  { 'a.cc', 'ReplayPress(s, {0x38, 0x30});          // 665.6 s, back', 'nothing' },
  { 'a.yml', "- cron: '0 9 * * *' # 6 AM UTC", '0 9 * * * is at 09:00 every day, the comment says 6 AM UTC' },
  { '.github/workflows/a.yml', "- cron: '0 8 * * 1-5' # 8am ET", '0 8 * * 1-5 is at 08:00 UTC, monday to friday, the comment says 8am ET' },
  { 'a.go', 'spec := "0 30 * * * *" // every half hour', '0 30 * * * * is every hour at :30, the comment says every half hour' },
  { 'a.yml', "- cron: '0 0 * * 1' # every sunday", '0 0 * * 1 is at 00:00 every monday, the comment says sunday' },
  { 'a.yml', "- cron: '0 */6 * * *' # every 6 hours" },
  { 'a.yml', "- cron: '0 5 1,15 * *' # 05:00 UTC on the 1st and 15th of every month" },
  { 'a.yml', "- cron: '0 0 1 */6 *' # every 6 months" },
  { 'a.yml', "- cron: '0 9 * * 1-5' # daily, but not on weekends", 'nothing' },
  { '.github/workflows/a.yml', "- cron: '0 13 * * 1-5' # 8am ET" },
  { '.github/workflows/a.yml', "- cron: '0 8 * * 1-5' # 8am ET", 'a schedule', below = '  timezone: America/New_York' },
  { 'a.yml', "- cron: '0 7 * * 1' # after the nightly jobs", 'nothing' },
  { 'a.yml', "- cron: '0 0 * * 1' # Sunday night (Monday 00:00 UTC)" },
  { '.github/workflows/a.yml', "- cron: '30 * * * *'", '30 * * * * is every hour at :30, the comment says every 30 minutes', above = '# run every 30 minutes' },
  { '.github/workflows/a.yml', "- cron: '23 6 * * *'", '23 6 * * * is at 06:23 UTC every day, the comment says hourly', above = '# hourly at minute 23' },
  { '.github/workflows/a.yml', "- cron: '0 0 * * *'", above = '# Twice a day at 00:00 and 12:00 UTC' },
  { 'a.ts', "next('0 9 * * *', 'America/Los_Angeles')", above = '// 9:00 PST (17:00 UTC) on Saturday' },
  { 'a.ts', [['*/7 * * * *', // starts over every hour, so not "every 7 minutes"]], 'nothing' },
  { 'a.yml', "- cron: '40 1-23/5 * * *' # every 5 hours from 1 to 23, at minute 40" },
  { 'a.yml', "- cron: '30 3 */4 * *'", 'nothing', above = '# shortly before it gets turned off at 04:00 UTC' },
  { 'a.rb', "cron '0 */12 * * ? *' # every 12 hours" }, -- the way aws writes them
}) do
  check('comment: ' .. (case.above or '') .. case[2], compare(case[1], case[2], case.above, case.below), case[3] or 'right')
end
check('comments that count up', { checker.lines({
  'time.Sleep(time.Second)',
  'time.Sleep(1500 * time.Millisecond) // 2.5s',
  'time.Sleep(200 * time.Millisecond) // 2.7s',
}, 'a.go') }, { {}, 0, 0, 0 })
check('the end of a longer comment', { checker.lines({
  '# there can be more runs than one,',
  '# but only one every hour',
  "- cron: '0 9 * * *'",
}, 'a.yml') }, { {}, 0, 0, 0 })

-- date formats with a wrong letter
local week = '%s is the year that the week belongs to, so %s. the year is %s'
local us, iso = '2026-12-28 can turn into 2027-12-28', '2027-01-01 turns into 2026-01-01'
for _, case in ipairs({
  { 'a.java', 'new SimpleDateFormat("YYYY-MM-dd")', week:format('YYYY', us, 'yyyy') },
  { 'a.java', 'static final String DAY = "dd/MM/YY";', week:format('YY', us, 'yy') },
  { 'a.kt', 'DateTimeFormatter.ofPattern("yyyy-MM-dd HH:MM")', 'MM is the month. the minute is mm' },
  { 'a.scala', 'DateTimeFormatter.ofPattern("yyyy-MM-DD")', 'DD is the day of the year. the day of the month is dd' },
  { 'a.swift', 'formatter.dateFormat = "MMM d, YYYY"', week:format('YYYY', us, 'yyyy') },
  { 'a.m', '[formatter setDateFormat:@"YYYY-MM-dd"];', week:format('YYYY', us, 'yyyy') },
  { 'a.xml', '<fileNamePattern>app.%d{YYYY-MM-dd}.log</fileNamePattern>', week:format('YYYY', us, 'yyyy') },
  { 'a.js', "moment(x).format('YYYY-MM-DD HH:MM')", 'MM is the month. the minute is mm' },
  { 'a.cs', 'd.ToString("yyyy-mm-dd")', 'mm is the minute. the month is MM' },
  { 'a.php', "echo date('Y-m-d H:m:s');", 'm is the month. the minute is i' },
  { 'a.php', "$x->format('o-m-d')", week:format('o', iso, 'Y') },
  { 'a.py', "now.strftime('%G-%m-%d')", week:format('%G', iso, '%Y') },
  { 'a.py', "now.strftime('%Y-%M-%d')", '%M is the minute. the month is %m' },
  { 'a.java', 'new SimpleDateFormat("yyyy-MM-dd HH:mm:ss")' },
  { 'a.java', [[DateTimeFormatter.ofPattern("YYYY-'W'ww")]] },
  { 'a.java', '// new SimpleDateFormat("YYYY-MM-dd")', 'nothing' },
  { 'a.java', 'new SimpleDateFormat("YYYY-MM-dd") // wat-ignore', 'nothing' },
  { 'a.java', 'String f = "YYYY-MM-dd";', 'right', above = 'import org.joda.time.DateTime;' },
  { 'a.java', 'DateTimeFormat.forPattern("YYYY-MM-dd")' },
  { 'a.java', 'String f = "YYYY-MM-dd";', 'nothing', above = 'import org.apache.poi.ss.usermodel.CellStyle;' },
  { 'a.java', 'String help = "the date as YYYY-MM-dd";', 'nothing' },
  { 'a.js', "$('#day').datepicker({ dateFormat: 'yy-mm-dd', format: 'yyyy-mm-dd' })", 'nothing' },
  { 'a.py', "now.strftime('%G-W%V')" },
  { 'a.py', "now.strftime('%Y-%M-%D')", '%M is the minute. the month is %m' },
  { 'a.lua', "{ fmt = '%Y-%M-%DT%h:%m' }", 'nothing' },
  { 'a.html', "{{ sent | date: 'YYYY-MM-dd' }}", week:format('YYYY', iso, 'yyyy') },
  { 'a.html', '{{ sent | date("YYYY-MM-DD HH:mm") }}' },
  { 'a.java', [["to_timestamp('2014-02-13 00:30:30', 'YYYY-MM-dd HH:mm:ss')"]], 'nothing' },
  { 'a.java', [["to_timestamp(:sent, 'YYYY-MM-dd H24:MI:SS')"]] },
  { 'a.java', [["to_char(sent, 'YYYY-MM-DD HH24:mm')"]], 'mm is the month. the minute is MI' },
  { 'a.kt', 'GMTDateParser("dd-MMM-YYYY hh:mm:ss zzz")', 'nothing' },
  { 'a.tpl', [[{$room.to|date_format:"%d-%b-%G"}]], week:format('%G', iso, '%Y') },
  { 'a.py', [[git + " log -1 --date=format:\"%G-%m-%d %H:%M\""]], week:format('%G', iso, '%Y') },
  { 'a.conf', '${font Roboto}${time %d %B %G}', week:format('%G', iso, '%Y') },
  { 'a.ini', 'time-alt=%A %B %d, %G', week:format('%G', iso, '%Y') },
  { 'a.tcl', 'puts [clock format $now -format {%G/%m/%d}]', week:format('%G', iso, '%Y') },
  { 'bin/dump', "timestamp=$(date +'%G-%m-%d')", week:format('%G', iso, '%Y'), above = '#!/usr/bin/env bash' },
  { 'waybar/modules', '"format-alt": "{:L%a %b %d, %G}",', week:format('%G', iso, '%Y'), above = '{' },
  { 'waybar/config', "status_command while date +'%a %b %G'; do sleep 1; done", week:format('%G', iso, '%Y'), above = '# the bar' },
  { 'LICENSE', "timestamp=$(date +'%G-%m-%d')", 'nothing', above = 'the MIT license' },
}) do
  check('format: ' .. (case.above or '') .. case[2], compare(case[1], case[2], case.above), case[3] or 'right')
end

-- schedules that run on more days than they should
local first = 'runs on the 1st to 7th, and also every monday. for only the first monday, write */31,1-7'
for _, case in ipairs({
  { '.github/workflows/a.yml', "- cron: '0 9 1-7 * 1'", first },
  { '.github/workflows/a.yml', "- cron: '0 9 1-7 * MON'", first, above = '# First Monday of each month at 09:00 UTC' },
  { '.github/workflows/a.yml', "- cron: '0 9 */31,1-7 * 1'" },
  { '.github/workflows/a.yml', "- cron: '0 9 */100,1-7 * 1'" },
  { '.github/workflows/a.yml', "- cron: '0 9 8-14 * 2'", 'runs on the 8th to 14th, and also every tuesday. for only the second tuesday, the job has to look at the date itself' },
  { '.github/workflows/a.yml', "- cron: '0 9 1-7 * 1'", below = '    if [ "$(date -u +%u)" != 1 ]; then exit 0; fi' },
  { '.github/workflows/a.yml', "- cron: '0 9 1 * 1'" },
  { '.github/workflows/a.yml', "- cron: '0 9 1-7 * *'" },
  { '.github/workflows/a.yml', "# - cron: '0 9 1-7 * 1'", 'nothing' },
  { 'job.yaml', '  schedule: "0 9 1-7 * 1"', 'runs on the 1st to 7th, and also every monday. for only the first monday, the job has to look at the date itself', above = 'kind: CronJob' },
  { 'values.yaml', '  schedule: "0 9 1-7 * 1"', 'nothing' },
  { 'crontab', '0 9 1-7 * 1 /usr/bin/backup', first },
  { '/etc/cron.d/backup', '0 9 1-7 * 1 root /usr/bin/backup', first },
  { 'crontab', '0 9 1-7 * 1 [ "$(date +\\%u)" = 1 ] && /usr/bin/backup' },
  { 'renovate.json', '"schedule": ["* 2 1-7 * 1"]', 'nothing' },
}) do
  check('schedule: ' .. (case.above or '') .. case[2] .. (case.below or ''), compare(case[1], case[2], case.above, case.below), case[3] or 'a schedule')
end

-- what's wrong in a kubernetes cluster
local cluster = require('whatis.cluster')
local function ago(s)
  return os.date('!%Y-%m-%dT%H:%M:%SZ', now - s)
end
-- short ways to write what kubectl get -o json would return
local function thing(kind, name, more)
  local item = vim.tbl_extend('force', { kind = kind, metadata = {} }, more or {})
  item.metadata = vim.tbl_extend('keep', item.metadata, { name = name, namespace = 'shop', uid = kind .. name, creationTimestamp = ago(600) })
  return item
end
local function of(kind, name)
  return { { kind = kind, name = name, uid = kind .. name } }
end
local function pod(name, status, more)
  return thing('Pod', name, vim.tbl_extend('force', { status = vim.tbl_extend('keep', status, { phase = 'Running' }) }, more or {}))
end
local function container(name, state, more)
  return vim.tbl_extend('force', { name = name, image = name .. ':1', ready = false, restartCount = 0, state = state, lastState = vim.empty_dict() }, more or {})
end
local function warning(kind, name, reason, message, more)
  return vim.tbl_extend('force', { kind = 'Event', metadata = { name = name .. '.1' }, type = 'Warning', reason = reason, message = message, lastTimestamp = ago(20), involvedObject = { kind = kind, name = name, namespace = 'shop' }, series = vim.NIL }, more or {})
end
local function told(items, want)
  return vim.tbl_map(function(problem)
    return problem.what .. ' ' .. problem.name .. ' ' .. problem.status .. ': ' .. table.concat(problem.says, '. ')
  end, (cluster(items, now, want)))
end
local function problems(...)
  return told({ ... })
end
local loop = { waiting = { reason = 'CrashLoopBackOff', message = 'back-off 2m40s restarting failed container' } }
local function crash(code, reason, more)
  return { containerStatuses = { container('api', loop, vim.tbl_extend('force', { restartCount = 6, lastState = { terminated = { exitCode = code, reason = reason, finishedAt = ago(100) } } }, more or {})) } }
end
local up = { running = { startedAt = ago(500) } }
local fine = { conditions = { { type = 'Ready', status = 'True' } }, containerStatuses = { container('api', up, { ready = true }) } }
local function version(name, hash)
  return { metadata = { labels = { app = name, ['pod-template-hash'] = hash }, ownerReferences = of('ReplicaSet', name .. '-' .. hash) } }
end

check('nothing is wrong', problems(pod('api-0', fine), thing('Service', 'api', { spec = { selector = { app = 'api' } } }), thing('Deployment', 'api', { spec = { template = { metadata = { labels = { app = 'api' } } } } })), {})
check('a program that keeps ending', problems(pod('api-0', crash(3, 'Error'))), { 'pod api-0 CrashLoopBackOff: it keeps ending, 6 times so far, the last time 1 minute ago. exit code 3' })
check('memory ran out', problems(pod('api-0', crash(137, 'OOMKilled')))[1]:match('exit code .*'), 'exit code 137: memory ran out, most of the time because the container hit its limit, so the kernel ended it')
check('a program that ends without an error', problems(pod('api-0', crash(0, 'Completed'), { metadata = { ownerReferences = of('ReplicaSet', 'api') } }))[1]:match('exit code .*'),
  'exit code 0: it ended without an error, but a deployment is for programs that keep running. work that ends belongs into a job')
check('a probe that ends it', problems(
  pod('api-0', crash(137, 'Error')),
  warning('Pod', 'api-0', 'Unhealthy', 'Liveness probe failed: Get "http://10.244.0.9:8080/": dial tcp 10.244.0.9:8080: connect: connection refused'),
  warning('Pod', 'api-0', 'Killing', 'Container api failed liveness probe, will be restarted', { type = 'Normal' })
)[1]:match('kubernetes .*'), 'kubernetes ended it itself, because its liveness probe failed: nothing listens on that port, or not yet')
check('a probe that maybe ended it', problems(pod('api-0', crash(0, 'Completed'), { spec = { containers = { { name = 'api', livenessProbe = { periodSeconds = 10 } } } } }))[1]:match('exit code .*'),
  'exit code 0: it ended without an error, maybe because a probe failed and kubernetes stopped it. kubectl describe pod shows that for an hour')
check('a probe that asks the wrong port', problems(
  pod('api-0', crash(0, 'Completed'), { spec = { containers = { { name = 'api', ports = { { containerPort = 3000 } }, livenessProbe = { httpGet = { port = 8080 } } } } } }),
  warning('Pod', 'api-0', 'Killing', 'Container api failed liveness probe, will be restarted', { type = 'Normal' })
)[1]:match('kubernetes .*'), 'kubernetes ended it itself, because its liveness probe failed. the probe asks port 8080, but the container only names 3000')
check('pods with the same problem', problems(
  pod('api-a', crash(3, 'Error'), version('api', '5d8f7c9b6d')), pod('api-b', crash(3, 'Error'), version('api', '5d8f7c9b6d')), pod('api-c', fine, version('api', '5d8f7c9b6d')), pod('api-d', fine, version('api', '7c5ddbdf54'))
), { 'pod api-a CrashLoopBackOff: it keeps ending, 6 times so far, the last time 1 minute ago. exit code 3. 2 of 3 pods are like this, and 1 pod of another version still answers' })
check('a service without anybody', problems(pod('api-a', crash(3, 'Error'), version('api', '5d8f7c9b6d')), thing('Service', 'api', { spec = { selector = { app = 'api' } } }))[1]:match('nobody .*'), 'nobody answers at the service api')
check('an image', problems(
  pod('api-0', { phase = 'Pending', containerStatuses = { container('api', { waiting = { reason = 'ImagePullBackOff', message = 'Back-off pulling image "api:1"' } }) } }),
  warning('Pod', 'api-0', 'Failed', 'Error: ErrImagePull', { lastTimestamp = ago(5) }),
  warning('Pod', 'api-0', 'Failed', 'Failed to pull image "api:1": rpc error: code = NotFound desc = failed to resolve reference "docker.io/library/api:1": not found')
), { "pod api-0 ImagePullBackOff: the image api:1 can't be pulled: the registry has no image with this name and tag" })
check('no node', problems(pod('db-0', { phase = 'Pending', conditions = { { type = 'PodScheduled', status = 'False', reason = 'Unschedulable', message = '0/2 nodes are available: 2 Insufficient memory. preemption: 0/2 nodes are available: 2 No preemption victims found for incoming pod.' } } })),
  { 'pod db-0 Pending: no node fits: not enough memory left' })
check('a container that others wait for', problems(pod('api-0', { phase = 'Pending', initContainerStatuses = { container('wait', up) }, containerStatuses = { container('api', { waiting = { reason = 'PodInitializing' } }) } })),
  { 'pod api-0 Init: init container wait: it has been running for 8 minutes, and the others only start when it has ended' })
check('a volume', problems(
  pod('api-0', { phase = 'Pending', containerStatuses = { container('api', { waiting = { reason = 'ContainerCreating' } }) } }), warning('Pod', 'api-0', 'FailedMount', 'MountVolume.SetUp failed for volume "tls" : secret "shop-tls" not found')
), { "pod api-0 ContainerCreating: a volume couldn't be mounted: there's no secret with this name in its namespace" })
check('not ready', problems(pod('api-0', { containerStatuses = { container('api', up), container('proxy', up, { ready = true }) } })),
  { "pod api-0 1/2 ready: container api: it started 8 minutes ago, but isn't ready, so services send nothing to it" })
check('restarted', problems(pod('api-0', { containerStatuses = { container('api', up, { ready = true, restartCount = 2, lastState = { terminated = { exitCode = 1, reason = 'Error', finishedAt = ago(502) } } }) } })),
  { 'pod api-0 Running: it runs, but it was restarted 8 minutes ago, and 2 times so far. exit code 1' })
check('a statefulset that waits', problems(
  pod('db-1', { containerStatuses = { container('db', up) } }, { metadata = { labels = { ['controller-revision-hash'] = 'db-old' }, ownerReferences = of('StatefulSet', 'db') } }),
  thing('StatefulSet', 'db', { spec = { updateStrategy = { type = 'RollingUpdate' } }, status = { updateRevision = 'db-new' } })
)[1]:match('its .*'), 'its statefulset has new settings, but waits until this pod is ready before it uses them. deleting the pod helps')
check('a node with its pods', problems(
  thing('Node', 'node-2', { metadata = { namespace = vim.NIL }, status = { conditions = { { type = 'Ready', status = 'Unknown', reason = 'NodeStatusUnknown', lastTransitionTime = ago(700) }, { type = 'DiskPressure', status = 'Unknown' } } } }),
  pod('api-0', fine, { spec = { nodeName = 'node-2' }, metadata = { deletionTimestamp = ago(300) } })
), { "node node-2 NotReady: the node stopped reporting, so it's off, stuck or cut off. it has been like this for 11 minutes, with 1 pod on it" })
local function off(name)
  return thing('Node', name, { status = { conditions = { { type = 'Ready', status = 'Unknown', reason = 'NodeStatusUnknown', lastTransitionTime = ago(700) } } } })
end
local function on(node, name)
  return pod(name, crash(3, 'Error'), { spec = { nodeName = node }, metadata = version('api', '5d8f7c9b6d').metadata })
end
check('a pod on a node that is off', problems(off('node-2'), on('node-2', 'api-a'))[2], "pod api-a CrashLoopBackOff: it keeps ending, 6 times so far, the last time 1 minute ago. exit code 3. that's from before its node node-2 stopped answering")
check('a pod on a node that answers says more', problems(off('node-2'), on('node-2', 'api-a'), on('node-1', 'api-b'))[2], 'pod api-b CrashLoopBackOff: it keeps ending, 6 times so far, the last time 1 minute ago. exit code 3. both pods are like this')
check('only that one gets asked for its log', vim.tbl_map(function(problem)
  return problem.log and problem.log.pod or problem.name
end, (cluster({ off('node-2'), on('node-2', 'api-a'), on('node-1', 'api-b'), on('node-2', 'api-c') }, now))), { 'node-2', 'api-b' })
check('a new node', problems(thing('Node', 'node-3', { metadata = { creationTimestamp = ago(20) }, spec = { unschedulable = true }, status = { conditions = { { type = 'Ready', status = 'False', reason = 'KubeletNotReady', lastTransitionTime = ago(20) } } } })),
  { "node node-3 NotReady: the node isn't ready. often its network plugin is missing. it only joined the cluster 20 seconds ago, so give it a moment", 'node node-3 SchedulingDisabled: it gets no new pods, because of kubectl cordon or drain' })
local function job(name, status, at)
  return thing('Job', name, { metadata = { ownerReferences = of('CronJob', 'backup') }, status = { conditions = { { type = status, status = 'True', reason = status == 'Failed' and 'BackoffLimitExceeded' or nil, lastTransitionTime = ago(at) } } } })
end
check('a job', problems(job('backup-1', 'Failed', 200), pod('backup-1-x', { phase = 'Failed', containerStatuses = { container('b', { terminated = { exitCode = 127, reason = 'Error', finishedAt = ago(200) } }) } }, { metadata = { ownerReferences = of('Job', 'backup-1') } })),
  { 'job backup-1 Failed: it gave up 3 minutes ago: its pods failed more often than backoffLimit allows, which is 6 times if nothing is set. exit code 127: command not found' })
local strict = job('sync', 'Failed', 200)
strict.spec = { backoffLimit = 0 }
check('a job with one try', problems(strict), { 'job sync Failed: it gave up 3 minutes ago: its pod failed, and backoffLimit: 0 means that it only gets one try' })
strict.spec.backoffLimit = 2
check('a job with a few tries', problems(strict), { 'job sync Failed: it gave up 3 minutes ago: its pods failed more often than backoffLimit allows, which is 2 times here' })
check('a job that went well later', problems(job('backup-1', 'Failed', 200), job('backup-2', 'Complete', 100)), {})
check('labels, ports and names that nobody has', problems(
  pod('api-0', fine, { metadata = { labels = { app = 'api' } }, spec = { containers = { { name = 'api', ports = { { containerPort = 3000, name = 'web' } } } } } }),
  thing('Service', 'a', { spec = { selector = { app = 'apy' } } }),
  thing('Service', 'b', { spec = { selector = { app = 'api' }, ports = { { port = 80, targetPort = 8080 } } } }),
  thing('Service', 'c', { spec = { selector = { app = 'api' }, ports = { { port = 80, targetPort = 'http' } } } }),
  thing('Service', 'd', { spec = { selector = { app = 'api' }, ports = { { port = 80, targetPort = 'web' }, { port = 3000 } } } }),
  thing('Ingress', 'e', { spec = { rules = { { http = { paths = { { backend = { service = { name = 'd', port = { number = 80 } } } }, { backend = { service = { name = 'web', port = { number = 80 } } } } } } } } } })
), {
  'service a no pods: no pod has the labels it looks for (app=apy), so nobody answers. 1 pod has app=api',
  'service b wrong port: it sends to port 8080, but the containers of its pods only name 3000',
  'service c wrong port: it sends to a port with the name http, but no container of its pods has one with that name',
  "ingress e no service: it sends to the service web, which isn't there",
})
check('labels that nearly fit', problems(
  pod('api-0', fine, { metadata = { labels = { app = 'shop', tier = 'backend' } } }), pod('api-1', fine, { metadata = { labels = { app = 'shop', tier = 'backend' } } }), pod('db-0', fine, { metadata = { labels = { app = 'db', tier = 'data' } } }),
  thing('Service', 'api', { spec = { selector = { app = 'shop', tier = 'api' }, ports = { { port = 80 } } } }), thing('Service', 'mail', { spec = { selector = { app = 'mail' } } }),
  thing('Ingress', 'web', { spec = { rules = { { http = { paths = { { backend = { service = { name = 'apis', port = { number = 80 } } } } } } } } } })
), {
  'service api no pods: no pod has the labels it looks for (app=shop,tier=api), so nobody answers. 2 pods have tier=backend',
  'service mail no pods: no pod has the labels it looks for (app=mail), so nobody answers',
  "ingress web no service: it sends to the service apis, which isn't there. but there's one with the name api",
})
check('a quota', problems(thing('Deployment', 'api', { status = { conditions = { { type = 'ReplicaFailure', status = 'True', message = 'pods "api-1" is forbidden: exceeded quota: compute' } } } })),
  { "deployment api FailedCreate: the pod couldn't be created: the namespace has used up its quota" })
check('warnings about other things', problems(
  thing('Service', 'web'), warning('Service', 'web', 'SyncLoadBalancerFailed', 'Error syncing load balancer: no subnets'), warning('Service', 'gone', 'SyncLoadBalancerFailed', 'Error syncing load balancer: no subnets'),
  warning('Certificate', 'tls', 'Failed', 'The certificate request has failed'), warning('Certificate', 'tls', 'Issued', 'it worked', { type = 'Normal', lastTimestamp = ago(5) })
), { "service web SyncLoadBalancerFailed: the cloud couldn't make or change the load balancer" })

-- the command for terminals. with $WAT it's the one that runs without neovim
local function run_wat(args, stdin)
  local command = vim.env.WAT and { vim.env.WAT } or { vim.v.progpath, '-l', 'bin/wat' }
  return vim.system(vim.list_extend(command, args), { stdin = stdin }):wait()
end
local function wat(args, stdin)
  local out = run_wat(args, stdin)
  return { (out.stdout:gsub('\r', '')), out.code }
end
check('wat with a value', wat({ '0x3dcccccd' }), { 'number\n  decimal     1,036,831,949\n  as a float  0.1\n  binary      0011 1101 1100 1100 1100 1100 1100 1101\n', 0 })
check('wat with a value after two dashes', wat({ '--', '-1073741819' })[1]:match('hex +(%S+)'), '0xc0000005')
check('wat without an answer', wat({ 'hello' }), { '', 1 })
check('wat with a small size', wat({ '1 KB' }), { 'size\n  is  1,000 bytes\n  or  1,024 bytes, for programs that count in 1024s\n', 0 })

-- what the message of a pod or a service leaves out
local function waits(name, message, spec, more)
  return pod(name, { phase = 'Pending', conditions = message and { { type = 'PodScheduled', status = 'False', reason = 'Unschedulable', message = message } } or nil }, vim.tbl_extend('force', { spec = spec }, more or {}))
end
local photos = { volumes = { { name = 'photos', persistentVolumeClaim = { claimName = 'photos' } } } }
local claim = thing('PersistentVolumeClaim', 'photos', { status = { phase = 'Pending' } })
local one_node = 'NodePath only supports ReadWriteOnce and ReadWriteOncePod (1.22+) access modes'
local busy, full = "0/1 nodes are available: 1 node(s) didn't have free ports for the requested pod ports.", '0/1 nodes are available: pod has unbound immediate PersistentVolumeClaims.'
local function wants(port)
  return { containers = { { name = 'web', ports = { { containerPort = 80, hostPort = port } } } } }
end
local function has(port)
  return vim.tbl_extend('force', wants(port), { nodeName = 'node-1' })
end
local function balancer(status)
  return thing('Service', 'web', { spec = { type = 'LoadBalancer' }, status = { loadBalancer = status or vim.empty_dict() } })
end
local function on(kubelet, more)
  return thing('Node', 'node-1', vim.tbl_extend('force', { status = { nodeInfo = { kubeletVersion = kubelet }, conditions = { { type = 'Ready', status = 'True' } } } }, more or {}))
end
local function hashed(name, hash)
  return { labels = { ['pod-template-hash'] = hash }, ownerReferences = of('ReplicaSet', name .. '-' .. hash) }
end
for _, one in ipairs({
  { 'a claim and the pod that waits for it', { claim, warning('PersistentVolumeClaim', 'photos', 'ProvisioningFailed', one_node), waits('gallery-0', nil, photos) },
    { "claim photos Pending: the volume couldn't be made: only one node at a time can use this kind of storage, so accessModes has to be ReadWriteOnce. the pod gallery-0 waits for it" } },
  { 'two pods, with a message of the scheduler', { claim, warning('PersistentVolumeClaim', 'photos', 'ProvisioningFailed', one_node), waits('gallery-0', full, photos), waits('gallery-1', full, photos) },
    { "claim photos Pending: the volume couldn't be made: only one node at a time can use this kind of storage, so accessModes has to be ReadWriteOnce. 2 pods wait for it" } },
  { 'a claim that nobody complains about', { claim, waits('gallery-0', nil, photos) }, { 'pod gallery-0 Pending: it waits for the volume of its claim photos, for 10 minutes already' } },
  { 'a scheduler that is not there', { waits('job-0', nil, { schedulerName = 'volcano' }) }, { "pod job-0 Pending: it wants the scheduler volcano, and that one hasn't taken it, so it isn't there or it's busy" } },
  { 'no scheduler', { waits('job-0', nil, {}) }, { 'pod job-0 Pending: no scheduler has taken it yet, so kube-scheduler is off or busy' } },
  { 'a port of the node', { waits('web-0', busy, wants(80)), pod('proxy-0', { phase = 'Running' }, { metadata = { namespace = 'kube-system' }, spec = has(80) }) }, { 'pod web-0 Pending: no node fits: another pod with the same hostPort. port 80 of the node belongs to kube-system/proxy-0' } },
  { 'a port of one of the nodes', { waits('web-0', busy, wants(80)), pod('proxy-0', { phase = 'Running' }, { spec = has(80) }), on('v1.37.0'), thing('Node', 'node-2', on('v1.37.0')) }, { 'pod web-0 Pending: no node fits: another pod with the same hostPort. port 80 of node-1 belongs to proxy-0' } },
  { 'the port of an older version', { waits('web-b-x', busy, wants(80), { metadata = hashed('web', 'b') }), pod('web-a-x', { phase = 'Running' }, { metadata = hashed('web', 'a'), spec = has(80) }) },
    { 'pod web-b-x Pending: no node fits: another pod with the same hostPort. port 80 of the node still belongs to the older web-a-x. with strategy.type: Recreate, that one ends first' } },
  { 'more pods than nodes', { waits('web-a-y', busy, wants(80), { metadata = hashed('web', 'a') }), pod('web-a-x', { phase = 'Running' }, { metadata = hashed('web', 'a'), spec = has(80) }) },
    { 'pod web-a-y Pending: no node fits: another pod with the same hostPort. each node can only have one pod of this deployment, because they all want port 80 of it. 1 of 2 pods is like this' } },
  { 'a service without an address', { balancer(), on('v1.37.0') }, { 'service web <pending>: it still has no address: it looks like nothing here gives them out. clouds have a controller for that, and elsewhere something like metallb does it' } },
  { 'a service with one', { balancer({ ingress = { { ip = '10.0.0.7' } } }), on('v1.37.0') }, {} },
  { 'in kind', { balancer(), on('v1.37.0', { spec = { providerID = 'kind://docker/kind/node-1' } }) }, { 'service web <pending>: it still has no address: kind gives out none by itself. cloud-provider-kind does' } },
  { 'in k3s', { balancer(), on('v1.37.4+k3s1') }, { "service web <pending>: it still has no address: in k3s, a pod with the name svclb-web-… in kube-system gives it one. kubectl whatis wrong -A says why that doesn't work" } },
  { 'in k3s without servicelb', { balancer(), on('v1.37.4+k3s1'), pod('coredns-0', { phase = 'Running' }, { metadata = { namespace = 'kube-system' } }) }, { "service web <pending>: it still has no address: k3s's own load balancer (servicelb) seems to be off, and nothing else gives it one" } },
  { 'in k3s, with the pod that makes it', { balancer(), on('v1.37.4+k3s1'), waits('svclb-web-x', busy, wants(80), { metadata = { namespace = 'kube-system', labels = { ['svccontroller.k3s.cattle.io/svcname'] = 'web', ['svccontroller.k3s.cattle.io/svcnamespace'] = 'shop' } } }) },
    { 'pod svclb-web-x Pending: no node fits: another pod with the same hostPort. k3s makes it for the service shop/web, which has no address until it runs' } },
  { 'the pod of k3s for a service that is asked for', { balancer(), waits('svclb-web-x', busy, wants(80), { metadata = { namespace = 'kube-system', labels = { ['svccontroller.k3s.cattle.io/svcname'] = 'web', ['svccontroller.k3s.cattle.io/svcnamespace'] = 'shop' } } }) },
    { 'pod svclb-web-x Pending: no node fits: another pod with the same hostPort. k3s makes it for the service shop/web, which has no address until it runs' }, { kind = 'Service', name = 'web' } },
  { 'a part of the api that only starts', { thing('APIService', 'v1beta1.metrics.k8s.io', { status = { conditions = { { type = 'Available', status = 'False', reason = 'MissingEndpoints', lastTransitionTime = ago(20) } } } }) }, {} },
}) do
  check(one[1], told(one[2], one[4]), one[3])
end

-- one thing and what belongs to it
local shop = {
  thing('Ingress', 'shop', { spec = { rules = { { http = { paths = { { backend = { service = { name = 'front', port = { number = 80 } } } } } } } } } }),
  thing('Service', 'front', { spec = { selector = { app = 'web' }, ports = { { port = 80, targetPort = 3000 } } } }),
  thing('Service', 'db', { spec = { selector = { app = 'postgres' }, ports = { { port = 5432 } } } }),
  thing('Deployment', 'web'),
  thing('Job', 'backup-29700000', { metadata = { ownerReferences = of('CronJob', 'backup') } }),
  pod('web-7c5ddbdf54-9jx2v', crash(1, 'Error'), { metadata = { labels = { app = 'web', ['pod-template-hash'] = '7c5ddbdf54' }, ownerReferences = of('ReplicaSet', 'web-7c5ddbdf54') }, spec = { nodeName = 'node-1' } }),
  pod('web-7c5ddbdf54-hwktp', crash(1, 'Error'), { metadata = { labels = { app = 'web', ['pod-template-hash'] = '7c5ddbdf54' }, ownerReferences = of('ReplicaSet', 'web-7c5ddbdf54') }, spec = { nodeName = 'node-1' } }),
  pod('web-admin-0', crash(2, 'Error'), { metadata = { ownerReferences = of('StatefulSet', 'web-admin') } }),
  pod('backup-29700000-x7k2p', crash(3, 'Error'), { metadata = { ownerReferences = of('Job', 'backup-29700000') } }),
  thing('Node', 'node-1', { status = { conditions = { { type = 'Ready', status = 'True' }, { type = 'DiskPressure', status = 'True' } } } }),
}
for _, one in ipairs({
  { { name = 'web-7c5ddbdf54-hwktp' }, { 'node node-1', 'pod web-7c5ddbdf54-hwktp' }, 'one of two pods with the same problem, and its node' },
  { { name = 'web' }, { 'node node-1', 'pod web-7c5ddbdf54-9jx2v' }, 'a deployment, but not another one with a longer name' },
  { { name = 'web-' }, { 'node node-1', 'pod web-7c5ddbdf54-9jx2v', 'pod web-admin-0' }, 'the start of a name' },
  { { kind = 'Ingress', name = 'shop' }, { 'node node-1', 'pod web-7c5ddbdf54-9jx2v' }, 'an ingress' },
  { { kind = 'CronJob', name = 'backup' }, { 'pod backup-29700000-x7k2p' }, 'a cronjob' },
  { { name = 'db' }, { 'service db' }, 'a service' },
  { { kind = 'Service' }, { 'service db' }, 'all services' },
  { { name = 'cart' }, {}, 'something that is not there' },
}) do
  check(one[3], vim.tbl_map(function(problem)
    return problem.what .. ' ' .. problem.name
  end, (cluster(shop, now, one[1]))), one[2])
end
shop[#shop].spec = { unschedulable = true }
check('a node that gets no new pods', #cluster(shop, now, { name = 'web' }) .. ' ' .. #cluster(shop, now, { kind = 'Node' }), '2 2')
check('what belongs to it', select(2, cluster(shop, now, { name = 'web' })), { Deployment = 1, Pod = 2, Service = 1, Node = 1 })

-- kubectl whatis, with a stand-in for kubectl
if vim.fn.has('win32') == 0 then
  local bin = vim.fn.tempname()
  vim.fn.mkdir(bin, 'p')
  vim.fn.writefile({ '#!/bin/sh', 'echo "$*" >> "$0.calls"', 'case "$*" in', [[
    'get pods -n shop') printf 'NAME    READY   STATUS      RESTARTS   AGE\napi-0   0/1     OOMKilled   2          5m\napi-1   1/1     Running     0          5m' ;;
    'get pods,'*nope) echo '{"items":[]}' ;;
    'get pods,'*' -n empty') echo '{"items":[]}'; echo 'services is forbidden: User "bob" cannot list resource "services", jobs.batch is forbidden: User "bob" cannot list resource "jobs"' >&2; exit 1 ;;
    'get pods,'*) cat "$0.json" ;;
    'get events '*) echo '{"items":[]}' ;;
    'get namespace nope') echo 'Error from server (NotFound): namespaces "nope" not found' >&2; exit 1 ;;
    'get namespace'*) echo 'shop   Active   5m' ;;
    'logs web-0'*) printf 'listening on 3000\ngot SIGTERM, closing\nbye\n' ;;
    logs*) printf 'ready\nError: connect ECONNREFUSED 10.96.0.12:5432\n    at TCPConnectWrap.afterConnect (node:net:1611:16)\n' ;;
    *) echo 'Error from server (NotFound): pods "api-7" not found' >&2; exit 3 ;;
  ]], 'esac' }, bin .. '/kubectl')
  vim.uv.fs_chmod(bin .. '/kubectl', 493)
  local plugin = bin .. '/kubectl-whatis'
  vim.uv.fs_symlink(vim.fn.fnamemodify(vim.env.WAT or 'bin/wat', ':p'), plugin)
  local env = { PATH = bin .. ':' .. vim.env.PATH }
  local function kubectl(...)
    local command = vim.env.WAT and { plugin } or { vim.v.progpath, '-l', plugin }
    local out = vim.system(vim.list_extend(command, { ... }), { env = env }):wait()
    return { out.stdout, out.stderr, out.code }
  end
  check('kubectl whatis get pods', kubectl('get', 'pods', '-n', 'shop'), {
    'NAME    READY   STATUS      RESTARTS   AGE\napi-0   0/1     OOMKilled   2          5m  memory ran out, most of the time because the container hit its limit, so the kernel ended it\napi-1   1/1     Running     0          5m', '', 0,
  })
  check('an error of kubectl', kubectl('describe', 'pod', 'api-7'), {
    '', 'Error from server (NotFound): pods "api-7" not found\n  there\'s none with this name, at least not in this namespace. -n picks another one\n', 3,
  })
  check('kubectl whatis with a word', kubectl('ErrImageNeverPull'), { "kubernetes\n  means  the image isn't on this node, and imagePullPolicy: Never keeps kubernetes from getting it\n", '', 0 })
  check('kubectl whatis with an amount', kubectl('250m')[1]:match('is +([^\n]+)'), 'a quarter of a processor core')
  local started = now
  now = os.time()
  vim.fn.writefile({ vim.json.encode({ items = { pod('api-0', crash(3, 'Error')), pod('web-0', fine) } }) }, bin .. '/kubectl.json')
  now = started
  check('kubectl whatis wrong', kubectl('wrong', '-n', 'shop', '--context=dev'), { table.concat({
    'pod api-0  CrashLoopBackOff',
    '  it keeps ending, 6 times so far, the last time 1 minute ago',
    '  exit code 3',
    '  the end of its log:',
    '    ready',
    '    Error: connect ECONNREFUSED 10.96.0.12:5432',
    '      nothing listens there. for a service, none of its pods is ready',
    '  kubectl describe pod api-0 -n shop', '' }, '\n'), '', 1 })
  check('what it asks kubectl for', vim.list_slice(vim.fn.readfile(bin .. '/kubectl.calls'), 3), {
    'get pods,persistentvolumeclaims,services,deployments.apps,statefulsets.apps,daemonsets.apps,jobs.batch,horizontalpodautoscalers.autoscaling,ingresses.networking.k8s.io,events,nodes -o json -n shop --context=dev',
    'logs api-0 --tail=50 -n shop --context=dev',
  })
  check('kubectl whatis wrong for one pod', kubectl('wrong', '-n', 'shop', 'web'), { 'nothing i know of is wrong with web in the namespace shop (1 pod)\n', '', 0 })
  check('kubectl whatis wrong for another', kubectl('wrong', '-n', 'shop', 'pod/api-0')[1]:match('^[^\n]+'), 'pod api-0  CrashLoopBackOff')
  check('kubectl whatis wrong for a kind', kubectl('wrong', '-n', 'shop', 'pods')[1]:match('^[^\n]+'), 'pod api-0  CrashLoopBackOff')
  check('kubectl whatis wrong for something else', kubectl('wrong', '-n', 'shop', 'deploy', 'cart'), { "there's nothing with the name cart in the namespace shop\n", '', 1 })
  env.CLICOLOR_FORCE = '1'
  check('colors for a pager', kubectl('wrong')[1]:match('^[^\n]+'), 'pod \27[1mapi-0\27[0m  \27[31mCrashLoopBackOff\27[0m')
  env.CLICOLOR_FORCE = nil
  local hidden = "you may not look at these here, so they aren't checked: services, jobs\n"
  check('a namespace that is empty', kubectl('wrong', '-n', 'empty'), { "there's nothing in the namespace empty\n", hidden, 0 })
  check('a namespace that is not there', kubectl('wrong', '-n', 'nope'), { "there's no namespace with the name nope\n", '', 1 })
  vim.fn.delete(bin .. '/kubectl.calls')
  check('kubectl whatis wrong for a label', kubectl('wrong', '-l', 'app=api')[1]:match('^[^\n]+'), 'pod api-0  CrashLoopBackOff')
  check('and what that asks for', vim.fn.readfile(bin .. '/kubectl.calls'), {
    'get pods,persistentvolumeclaims,services,deployments.apps,statefulsets.apps,daemonsets.apps,jobs.batch,horizontalpodautoscalers.autoscaling,ingresses.networking.k8s.io -o json -l app=api',
    'get events -o json',
    'logs api-0 --tail=50 -n shop',
  })
  now = os.time()
  vim.fn.writefile({ vim.json.encode({ items = { pod('web-0', { containerStatuses = { container('web', up, { ready = true, restartCount = 2, lastState = { terminated = { exitCode = 0, reason = 'Completed', finishedAt = ago(100) } } }) } }), warning('Pod', 'web-0', 'Killing', 'Container web failed liveness probe, will be restarted', { type = 'Normal' }) } }) }, bin .. '/kubectl.json')
  now = started
  check('a log that only says goodbye', kubectl('wrong')[1], 'pod web-0  Running\n  it runs, but it was restarted 1 minute ago, and 2 times so far\n  kubernetes ended it itself, because its liveness probe failed\n  kubectl describe pod web-0\n')
  vim.fn.delete(bin, 'rf')
end

-- the program and the plugin for wezterm use another lua, but they have to say the same
local function notes_of(command)
  return vim.split(vim.system(command, { stdin = table.concat(said, '\n') .. '\n' }):wait().stdout, '\r?\n')
end
for name, command in pairs({
  ['the program'] = vim.env.WAT and { vim.env.WAT } or nil,
  ['wezterm'] = vim.fn.executable('lua5.4') == 1 and { 'lua5.4', 'tests/wezterm.lua', '-' } or nil,
}) do
  local here, there = notes_of({ vim.v.progpath, '-l', 'bin/wat' }), notes_of(command)
  check('as many lines in ' .. name, #there, #here)
  for i, line in ipairs(here) do
    check(name .. ' about ' .. line, there[i], line)
  end
end
check('wat with lines', wat({}, '0 9 * * 1 ~/a\n\nh = 0x5f3759df'), {
  '0 9 * * 1 ~/a  at 09:00 every monday\n\nh = 0x5f3759df  the fast inverse square root from quake iii\n', 0,
})

local cargo = table.concat(vim.fn.readfile('cli/Cargo.toml'), '\n')
check('wat --version', vim.trim(run_wat({ '--version' }).stdout), 'wat ' .. cargo:match('version = "(.-)"'))
local package = vim.json.decode(table.concat(vim.fn.readfile('vscode/package.json'), '\n'))
check('the same version for vs code', package.version, cargo:match('version = "(.-)"'))
check('wat with windows line ends', run_wat({}, 'h = 0x5f3759df\r\n').stdout:gsub('\r+\n', '\r\n'), 'h = 0x5f3759df  the fast inverse square root from quake iii\r\n')

-- the language server for other editors
local function talk(messages)
  local input, replies = '', {}
  for i, m in ipairs(messages) do
    local text = vim.json.encode({ jsonrpc = '2.0', id = m[3] and i or nil, method = m[1], params = m[2] })
    input = input .. ('Content-Length: %d\r\n\r\n%s'):format(#text, text)
  end
  for text in (run_wat({ '--lsp' }, input).stdout .. 'Content-Length'):gmatch('%d[\r\n]+(.-)Content%-Length') do
    local reply = vim.json.decode(text, { luanil = { object = true } })
    if reply.id then
      replies[reply.id] = reply.result or reply.error or 'nothing'
    else
      replies.sent = vim.list_extend(replies.sent or {}, { reply })
    end
  end
  return replies
end
local file = { uri = 'file:///a.c' }
local replies = talk({
  { 'initialize', { capabilities = { textDocument = { hover = { contentFormat = { 'markdown', 'plaintext' } } } } }, true },
  { 'initialized', vim.empty_dict() },
  { 'textDocument/didOpen', { textDocument = { uri = file.uri, languageId = 'c', version = 1, text = '// \r\n"𝕏ü" + 0x5f3759df;\n' } } },
  { 'textDocument/hover', { textDocument = file, position = { line = 1, character = 10 } }, true },
  { 'textDocument/hover', { textDocument = file, position = { line = 1, character = 1 } }, true },
  { 'textDocument/inlayHint', { textDocument = file, range = { start = { line = 0, character = 0 }, ['end'] = { line = 9, character = 0 } } }, true },
  { 'textDocument/didChange', { textDocument = file, contentChanges = { { text = 'chmod 0640 x' } } } },
  { 'textDocument/hover', { textDocument = file, position = { line = 0, character = 7 } }, true },
  { 'textDocument/rename', vim.empty_dict(), true },
  { 'shutdown', nil, true },
  { 'exit' },
})
check('server says what it can do', replies[1].capabilities, {
  codeActionProvider = true, hoverProvider = true, inlayHintProvider = true, positionEncoding = 'utf-16', textDocumentSync = 1,
})
check('hover', replies[4], {
  contents = { kind = 'markdown', value = '**well-known number**\n```text\nmeans    the fast inverse square root from quake iii\ndecimal  1,597,463,007\n```' },
  range = { start = { line = 1, character = 8 }, ['end'] = { line = 1, character = 18 } },
})
check('hover on nothing', replies[5], 'nothing')
check('notes as hints', replies[6], { { position = { line = 1, character = 19 }, label = 'the fast inverse square root from quake iii', paddingLeft = true } })
check('hover after a change', replies[8].range, { start = { line = 0, character = 6 }, ['end'] = { line = 0, character = 10 } })
check('a request it does not know', replies[9].code, -32601)
check('shutdown', replies[10], 'nothing')
check('no warnings for editors without them', replies.sent, nil)

local sent = talk({
  { 'initialize', { capabilities = { textDocument = { publishDiagnostics = vim.empty_dict() } } }, true },
  { 'textDocument/didOpen', { textDocument = { uri = file.uri, languageId = 'c', version = 1, text = '\r\nf("ü", 5 * 60); // 1 minute\r\n' } } },
  { 'textDocument/didClose', { textDocument = file } },
}).sent
check('warnings in other editors', vim.tbl_map(function(m) return m.params end, sent), {
  { uri = file.uri, diagnostics = { {
    range = { start = { line = 1, character = 19 }, ['end'] = { line = 1, character = 27 } },
    message = '5 * 60 is 5 minutes, the comment says 1 minute', severity = 2, source = 'whatis',
  } } },
  { uri = file.uri, diagnostics = {} },
})

local function fixes(uri, text)
  local range = { start = { line = 0, character = 0 }, ['end'] = { line = 0, character = 0 } }
  local actions = talk({
    { 'initialize', { capabilities = vim.empty_dict() }, true },
    { 'textDocument/didOpen', { textDocument = { uri = uri, languageId = '', version = 1, text = text } } },
    { 'textDocument/codeAction', { textDocument = { uri = uri }, range = range, context = { diagnostics = {} } }, true },
  })[3]
  return vim.tbl_map(function(a) return { a.title, a.edit.changes[uri][1].range.start.character, a.edit.changes[uri][1].newText } end, actions)
end
check('a fix', fixes('file:///a.ts', 'wait(3 * 60000) // 1 minute\nwait(5 * 60000) // 1 minute'), { { 'write "3 minutes"', 19, '3 minutes' } })
check('a fix for a schedule', fixes('file:///a.yml', "- cron: '0 */12 * * *' # every 4 hours"), { { 'write "every 12 hours"', 25, 'every 12 hours' } })
check('a fix for a date format', fixes('file:///a.java', 'new SimpleDateFormat("YYYY-MM-dd")'), { { 'write "yyyy"', 22, 'yyyy' } })
check('no fix if it takes more than that', fixes('file:///a.yml', "- cron: '0 9 * * *' # at 6 AM UTC"), {})

-- the comments of a whole folder
local folder = vim.fn.tempname()
for path, text in pairs({
  ['src/a.ts'] = 'wait(3 * 60000) // 1 minute\r\nwait(60000) // 1 minute\r\n',
  ['.github/workflows/b.yml'] = "on:\n  schedule:\n    # every 4 hours\n    - cron: '0 */12 * * *'\n",
  ['node_modules/c.js'] = 'wait(3 * 60000) // 1 minute\n',
  ['d.js'] = 'wait(3 * 60000) // 1 minute\0\n',
}) do
  vim.fn.mkdir(vim.fs.dirname(folder .. '/' .. path), 'p')
  local out = assert(io.open(folder .. '/' .. path, 'wb'))
  out:write(text)
  out:close()
end
local function in_folder(paths)
  local out = wat(vim.list_extend({ '--check' }, paths))
  return { (out[1]:gsub(vim.pesc(folder .. '/'), '')), out[2] }
end
local finds = {
  '.github/workflows/b.yml:3:7: 0 */12 * * * is every 12 hours, the comment says every 4 hours\n'
    .. 'src/a.ts:1:20: 3 * 60000 is 3 minutes, the comment says 1 minute\n', 1,
}
check('wat --check with a folder', in_folder({ folder }), finds)
check('and with a file', in_folder({ folder .. '/node_modules/c.js' }), { 'node_modules/c.js:1:20: 3 * 60000 is 3 minutes, the comment says 1 minute\n', 1 })
check('and with nothing wrong', in_folder({ folder .. '/d.js' }), { '', 0 })
check('and without the file', in_folder({ folder .. '/e.js' }), { '', 2 })
if vim.system({ 'git', 'init', '-q', folder }):wait().code == 0 then
  check('and with git', in_folder({ folder }), finds)
end
if not vim.env.WAT then
  vim.cmd.Whatis({ 'check', folder })
  vim.wait(5000, function()
    return #vim.fn.getqflist() > 0
  end)
  check(':Whatis check', vim.tbl_map(function(item) return { item.lnum, item.col, item.text } end, vim.fn.getqflist()), {
    { 3, 7, '0 */12 * * * is every 12 hours, the comment says every 4 hours' },
    { 1, 20, '3 * 60000 is 3 minutes, the comment says 1 minute' },
  })
  vim.cmd.cclose()
end
vim.fn.delete(folder, 'rf')

-- lines in a neovim config that do nothing
local config = require('whatis.config')
local function idle(text, want, path)
  path = path or 'init.lua'
  local lines = vim.split(text, '\n')
  local got = vim.tbl_map(function(find)
    return find.row .. ' ' .. lines[find.row]:sub(find.s, find.e) .. ': ' .. find.text
  end, config.check({ { path = path, lines = lines } })[path])
  check('idle: ' .. text:sub(1, 60), got, want)
end
local anyway = 'neovim does this anyway'
idle('vim.opt.hlsearch = true\nvim.o.number = true', { '1 vim.opt.hlsearch = true: ' .. anyway })
idle('vim.o.hidden = true; vim.o.number = true', { '1 vim.o.hidden = true: ' .. anyway })
idle('vim.o.ts = 8 -- a comment', { '1 vim.o.ts = 8: ' .. anyway })
idle("vim.opt.backspace = { 'start', 'eol', 'indent' }", { "1 vim.opt.backspace = { 'start', 'eol', 'indent' }: " .. anyway })
idle("local g, opt = vim.g, vim.opt\nopt.wrap = true\ng.loaded_python_provider = 0", {
  '2 opt.wrap = true: ' .. anyway, '3 g.loaded_python_provider = 0: python 2 is gone, so neovim never reads this',
})
idle('vim.o.number = true\nvim.o.nu = true', { '2 vim.o.nu = true: line 1 does this already' })
idle('vim.o.wrap = false\nvim.o.wrap = true', {})
idle('vim.bo.expandtab = true\nvim.o.expandtab = true', {})
idle('local function f()\n  vim.o.wrap = true\nend\nvim.o.wrap = x and true', {})
idle("vim.opt.shortmess:append('F')", { "1 vim.opt.shortmess:append('F'): it's in there anyway" })
idle("vim.opt.shortmess:append({ 'F', 'I' })", {})
local later = 'file types add r and o later, so this takes an autocommand'
idle('vim.cmd [[set formatoptions-=cro]] -- it does nothing', { '1 set formatoptions-=cro: ' .. later })
idle("vim.opt.formatoptions:remove({ 'c', 'r', 'o' })", { "1 vim.opt.formatoptions:remove({ 'c', 'r', 'o' }): " .. later })
idle("vim.opt.formatoptions:remove('o')\nvim.cmd('autocmd FileType * setlocal formatoptions-=o')", { "1 vim.opt.formatoptions:remove('o'): it isn't in there anyway" })
idle('for k, v in pairs({\n  backup = false,\n  number = true,\n}) do vim.opt[k] = v end', { '2 backup = false: ' .. anyway })
idle('local options = {\n  wrap = true, -- long lines\n}\nfor k, v in pairs(options) do\n  vim.opt[k] = v\nend', { '2 wrap = true: ' .. anyway })
idle('vim.cmd([[\n  syntax on\n  set ruler nu\n  " set wrap\n]])', { '2 syntax on: neovim turns this on by itself', '3 ruler: ' .. anyway })
idle('--[[\nvim.o.wrap = true\n]]\nlocal text = [[\nvim.o.wrap = true\n]]', {})
idle("vim.keymap.set('n', 'x', 'y', { noremap = true })\nlocal opts = { noremap = true, silent = true }\nvim.keymap.set('n', 'x', 'y', opts)", {
  '1 noremap = true: vim.keymap.set ignores noremap (2 times in this file)',
})
idle("vim.keymap.set('n', 'x', 'y', { noremap = false })", { '1 noremap = false: vim.keymap.set ignores noremap, only remap = true does this' })
idle("local opts = { noremap = true }\nvim.api.nvim_set_keymap('n', 'x', 'y', opts)\nvim.keymap.set('n', 'x', 'y', opts)", {})
idle('vim.diagnostic.config({\n  underline = true,\n  virtual_text = { signs = true },\n  signs = false,\n})', { '2 underline = true: ' .. anyway })
idle('set nocompatible\nset hidden ts=4 | set ruler\nfiletype plugin indent on', {
  '1 set nocompatible: neovim ignores this option', '2 hidden: ' .. anyway, '2 set ruler: ' .. anyway, '3 filetype plugin indent on: neovim turns this on by itself',
}, 'init.vim')
idle("if !has('nvim')\n  set hidden\nelse\n  set wildmenu\nendif\nfiletype off\nfiletype on", { '4 set wildmenu: ' .. anyway }, 'init.vim')
idle('function! s:f()\n  set hidden\nendfunction\nlet &t_Co = 256', { '4 let &t_Co = 256: neovim ignores this option' }, 'init.vim')
idle("require('lazy').setup({ 'LazyVim/LazyVim' })\nvim.o.wrap = true\nvim.o.hidden = true", { '3 vim.o.hidden = true: ' .. anyway })
check('and what other files say', config.check({ { path = 'a.lua', lines = { 'vim.o.wrap = true' } }, { path = 'b.lua', lines = { 'vim.o.wrap = false' } } }), { ['a.lua'] = {}, ['b.lua'] = {} })

-- the defaults have to be the ones of this neovim
for name, default in pairs(require('whatis.defaults')) do
  local ok, info = pcall(vim.api.nvim_get_option_info2, name, {})
  if ok then
    check('default of ' .. name, info.default, default)
  end
end

local home = vim.fn.tempname()
vim.fn.mkdir(home .. '/nvim/lua/tests', 'p')
vim.fn.writefile({ 'vim.o.hidden = true' }, home .. '/nvim/init.lua')
vim.fn.writefile({ 'vim.o.hidden = true' }, home .. '/nvim/lua/tests/a.lua')
vim.env.XDG_CONFIG_HOME = home
check('wat --config', wat({ '--config' }), { home .. '/nvim/init.lua:1:1: vim.o.hidden = true  neovim does this anyway\n', 1 })
check('and with a file', wat({ '--config', home .. '/nvim/init.lua' }), { home .. '/nvim/init.lua:1:1: vim.o.hidden = true  neovim does this anyway\n', 1 })
check('and without one', wat({ '--config', home .. '/x' }), { '', 2 })
if not vim.env.WAT then
  vim.cmd.Whatis({ 'config', home .. '/nvim' })
  vim.wait(5000, function()
    return vim.fn.getqflist({ title = 0 }).title == 'whatis config'
  end)
  check(':Whatis config', vim.tbl_map(function(item) return { item.lnum, item.col, item.text } end, vim.fn.getqflist()), {
    { 1, 1, 'vim.o.hidden = true  neovim does this anyway' },
  })
  vim.cmd.cclose()
end
vim.fn.delete(home, 'rf')

-- notes only exist on a real screen, so this needs a second nvim with one
local child = vim.fn.jobstart({ vim.v.progpath, '--clean', '-n', '--embed', '--cmd', 'set rtp^=.' }, { rpc = true })
vim.rpcrequest(child, 'nvim_ui_attach', 80, 24, { rgb = true })
local function row(n)
  return vim.trim(vim.rpcrequest(child, 'nvim_exec_lua', [[
    vim.cmd.redraw()
    local out = {}
    for col = 1, 80 do out[col] = vim.fn.screenstring(..., col) end
    return table.concat(out)
  ]], { n }))
end
vim.rpcrequest(child, 'nvim_buf_set_lines', 0, 0, -1, false, { 'h ^= 0x5f3759df', 'wait 12345', '0 9 * * 1 # cron' })
vim.rpcrequest(child, 'nvim_command', 'Whatis inline')
check('inline notes', row(1), 'h ^= 0x5f3759df  the fast inverse square root from quake iii')
check('not for plain numbers', row(2), 'wait 12345')
check('and for cron', row(3), '0 9 * * 1 # cron  at 09:00 every monday')
vim.rpcrequest(child, 'nvim_command', 'Whatis inline')
check('and they turn off again', row(1), 'h ^= 0x5f3759df')
vim.fn.jobstop(child)

io.stdout:write(('%d passed, %d failed\n'):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
