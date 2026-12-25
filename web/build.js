// puts the whole site into web/site
import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { build } from 'esbuild'
import { Lua } from 'wasmoon-lua5.1'
import { bundle } from './bundle.js'

process.chdir(import.meta.dirname)
await rm('site', { recursive: true, force: true })
await mkdir('site')
const read = (file) => readFile(file, 'utf8')

const code = await bundle(/(cli|ended|graph|look|server|stdio)\.lua$/) + await read('ask.lua')
await writeFile('site/whatis.txt', code)

await build({
  entryPoints: ['page.js', 'check.js', 'config.js'],
  outdir: 'site',
  bundle: true,
  minify: true,
  format: 'esm',
  target: 'es2022',
  external: ['module', 'fs', 'url', 'path', 'node:*'],
  alias: { lodash: './lodash.js' },
  banner: { js: `/*\nlua.wasm is lua 5.1, copyright (c) 1994-2012 lua.org, puc-rio, and comes with wasmoon-lua5.1. both have this license:\n\n${await read('node_modules/wasmoon-lua5.1/LICENSE')}*/` },
})
await copyFile('node_modules/wasmoon-lua5.1/dist/liblua5.1.wasm', 'site/lua.wasm')
for (const file of ['index.html', 'comments.html', 'years.html', 'monthly.html', 'config.html', 'page.css', 'list.js', 'icon.svg', 'card.png', 'comments.png', 'years.png', 'monthly.png', 'config.png', 'scaladex.png', 'indexnow.txt']) await copyFile(file, 'site/' + file)
await copyFile('../.github/demo.gif', 'site/neovim.gif')
await copyFile('../.github/tmux.gif', 'site/tmux.gif')
await copyFile('../.github/config.gif', 'site/config.gif')

// the page with all well-known numbers, in the order and sections of the lists
const lua = await Lua.create()
await lua.doString(code)
await lua.doString(`
  -- json only has words as keys, so the numbers in a list with gaps turn into words
  function words(value)
    if type(value) ~= 'table' then
      return value
    end
    local n, gaps, new = 0, false, {}
    for _ in pairs(value) do
      n = n + 1
    end
    for i = 1, n do
      gaps = gaps or value[i] == nil
    end
    for key, inside in pairs(value) do
      new[gaps and tostring(key) or key] = words(inside)
    end
    return new
  end`)
const load = async (name) => JSON.parse(await lua.doString(`return vim.json.encode(words(require('whatis.${name}')))`))
const constants = await load('constants')
const decimals = await load('decimals')
const sections = new Map()
let title, count = 0
for (const line of (await read('../lua/whatis/constants.lua') + (await read('../lua/whatis/decimals.lua'))).split('\n')) {
  title = line.match(/^ {2}-- (.+)/)?.[1] ?? title
  const key = line.match(/^ {2}\['(.+?)'\] =/)?.[1]
  const row = key ? [key, constants[key]] : /^ {2}\{/.test(line) && Object.values(decimals.shift())
  if (key) delete constants[key]
  if (row) sections.set(title, [...(sections.get(title) ?? []), [row[0].split(' '), row[1]]])
}
if (decimals.length || Object.keys(constants).length) throw new Error('some rows are missing')
for (const [words, , numbers] of await load('tables')) {
  const text = words.replace('number %d that', 'what').replace('number %d in ', '').replace('%d', words.includes('sine') ? '1, 2, 3 and so on' : '2, 3, 5 and so on')
  sections.get('cryptography').push([numbers.match(/\w+/g).map((n) => '0x' + n), text])
}
const escape = (text) => text.replace(/[&<>"]/g, (c) => `&#${c.charCodeAt()};`)
const number = (n) => `<span id="${n}">${n}</span>${n.startsWith('0x') ? ` <small>${BigInt(n)}</small>` : ''}`
const cell = (numbers) => {
  count += numbers.length
  const shown = numbers.length > 40 ? numbers.slice(0, 4) : numbers
  const more = numbers.length - shown.length
  return shown.map(number).join(shown[0].startsWith('0x') ? '<br>' : ' ') + (more ? `<br><small>and ${more} more</small>` : '')
}
const id = (text) => text.replaceAll(' ', '-')
const tables = [...sections].map(([name, rows]) => `<h2 id="${id(name)}">${name}</h2>
<table>
${rows.map(([numbers, words]) => `<tr${numbers.length > 40 ? ` data-more="${numbers.join(' ')}"` : ''}><td>${cell(numbers)}</td><td>${escape(words)}</td></tr>`).join('\n')}
</table>`).join('\n')
const links = [...sections.keys()].map((name) => `<a href="#${id(name)}">${name}</a>`).join('\n')
const list = await read('numbers.html')
await writeFile('site/numbers.html', list.replaceAll('COUNT', count).replace('LINKS', () => links).replace('TABLES', () => tables))
console.log(count, 'numbers in', sections.size, 'sections')

// apple's error numbers, crash codes and device names
const [errors, codes, devices] = [await load('errors'), await load('codes'), await load('devices')]
const byNumber = (list) => (Array.isArray(list) ? list.map((entry, i) => [i + 1, entry]) : Object.entries(list)).sort(([a], [b]) => Math.abs(a) - Math.abs(b)) // lua counts from 1
const named = (list, show = (n) => n) => byNumber(list).map(([n, entry]) => [show(n), ...entry.match(/^(\S+) (.*)$/s).slice(1)])
const hex = (n) => '0x' + Number(n).toString(16)
const signed = (n) => `${hex(n)} <small>${n - 2 ** 32}</small>`
const means = Object.fromEntries(Object.values(codes.signals))
const reports = Object.entries(errors.crash)
const apple = new Map([
  ['exceptions in crash reports', reports.map(([name, text]) => [name, '', text])],
  ['codes ios gives when it ends an app', Object.entries(await load('constants')).filter(([, text]) => /\bios (stopped|wrote)/.test(text)).map(([n, text]) => [n, '', text])],
  ['termination reasons', Object.entries(codes.reasons).flatMap(([who, list]) => byNumber(list).map(([n, text]) => [`${who.toUpperCase()} ${n}`, '', text]))],
  ['signals on macs and iphones', codes.mac_signals.map((name, i) => [i + 1, name.toUpperCase(), means[name]])],
  ['network errors, NSURLErrorDomain', named(errors.nsurl)],
  ['files, json and core data, NSCocoaErrorDomain', named(errors.cocoa)],
  ['macos errors, OSStatus', named(errors.macos)],
  ['purchases, SKErrorDomain', named(errors.domains.skerrordomain)],
  ['sign in with apple, AuthorizationError', named(errors.domains['com.apple.authenticationservices.authorizationerror'])],
  ['face id and touch id, LocalAuthentication', named(errors.domains['com.apple.localauthentication'])],
  ['location, kCLErrorDomain', named(errors.domains.kclerrordomain)],
  ['icloud, CKErrorDomain', named(errors.domains.ckerrordomain)],
  ['web views, WebKitErrorDomain', named(errors.domains.webkiterrordomain)],
  ['usb and drivers, IOReturn', named(errors.iokit, signed)],
  ['installing an app on a device', byNumber(errors.install).map(([n, text]) => [signed(n), '', text])],
  ['device names', Object.entries(devices).map(([text, names]) => [names.split(' ').join('<br>'), '', text])],
])
const codePage = async (file, sections, others = 0) => {
  const count = [...sections.values()].flat().filter(([first]) => first !== 'others').reduce((sum, [first]) => sum + String(first).split('<br>').length, 0)
  await writeFile(`site/${file}`, (await read(file)).replaceAll('COUNT', count.toLocaleString('en')).replace('OTHERS', others)
    .replace('LINKS', () => [...sections.keys()].map((name) => `<a href="#${id(name)}">${name}</a>`).join('\n'))
    .replace('TABLES', () => [...sections].map(([name, rows]) => `<h2 id="${id(name)}">${name}</h2>
<table>
${rows.map(([first, second, text]) => `<tr><td>${first}${second && second !== '-' ? ` <small>${second}</small>` : ''}</td><td>${escape(text)}</td></tr>`).join('\n')}
</table>`).join('\n')))
  console.log(count, 'codes on', file)
}
await codePage('apple.html', apple)

// and the ones that windows writes into its logs. each line of the lists is a number, sometimes a name, and what it means
const windows = await load('windows')
const lines = (topic) => windows[topic].trimEnd().split('\n').map((line) => line.match(/^(\S+) (.*)$/).slice(1))
const plain = (topic, show = (key) => key) => lines(topic).map(([key, text]) => [show(key), '', text])
const withName = (topic, show = (key) => key) => lines(topic).map(([key, rest]) => [show(key), ...rest.match(/^(\S+) (.*)$/).slice(1)])
const zerox = (key) => '0x' + key
const long = (key) => parseInt(key, 16) < 2 ** 31 ? zerox(key) : `0x${key} <small>${parseInt(key, 16) - 2 ** 32}</small>`
const mixed = (key) => `${key} <small>${hex(key)}</small>`
const results = withName('hresult', long)
const starting = (pattern) => results.filter(([first]) => pattern.test(first))
const topics = { winget: /^0x8a15/, net: /^0x8013/, wsl: /^0x(800403|8037)/, wmi: /^0x80041/, database: /^0x80040e/ }
const [exits, lastErrors] = [[], []]
for (const [n, name, text] of named(errors.windows)) (n > 1600 && n < 1655 || n == 3010 || n == 3011 ? exits : lastErrors).push([n < 65536 ? `${n} <small>0x8007${Number(n).toString(16).padStart(4, 0)}</small>` : n, name, text])
const copied = JSON.parse(await lua.doString(`local out = {}
  for i, n in ipairs({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 16 }) do out[i] = { n, require('whatis').explain('robocopy exit code ' .. n)[1].short } end
  return vim.json.encode(out)`))
await codePage('windows.html', new Map([
  ['crash codes, NTSTATUS', withName('status', long)],
  ['blue screens', withName('bugs', (key) => '0x' + key.toUpperCase().padStart(8, 0))],
  ['errors, HRESULT', results.filter(([first]) => !Object.values(topics).some((pattern) => pattern.test(first)))],
  ['windows update and dism', withName('update', long)],
  ['upgrades, 0xC1900101 - 0x20017', [...plain('phases', (key) => `0x${key}____`), ...plain('steps', (key) => `0x___${key}`)]],
  ['activating windows', withName('activation', long)],
  ['exit codes of installers, msiexec', exits],
  ['messages of installers, Error 1722', plain('messages')],
  ['exit codes of robocopy', copied.map(([n, text]) => [n, '', text])],
  ['winget', starting(topics.winget)],
  ['wsl and virtual machines', starting(topics.wsl)],
  ['.net', starting(topics.net)],
  ['wmi', starting(topics.wmi)],
  ['databases', starting(topics.database)],
  ['scheduled tasks', withName('task', (key) => mixed(parseInt(key, 16)))],
  ['device manager, Code 43', plain('device')],
  ['websites in iis, HTTP Error 500.19', plain('iis')],
  ['errors by number, GetLastError', lastErrors],
  ['events in the security log', plain('events')],
  ['events in the other logs', plain('system')],
  ['events of sysmon', plain('sysmon')],
  ['logon types', withName('logon')],
  ['why a logon failed, %%2313', withName('reasons', (key) => '%%' + key)],
  ['kerberos errors', withName('kerberos', zerox)],
  ['encryption of kerberos tickets', plain('encryption', zerox)],
  ['userAccountControl', withName('account', mixed)],
  ['uac value in the security log', plain('audit', (key) => hex(key))],
  ['sAMAccountType', plain('kinds')],
  ['privileges', plain('rights')],
  ['access masks of files', plain('files', zerox)],
  ['access masks of programs, GrantedAccess', plain('processes', zerox)],
  ['letters of icacls', plain('icacls', (key) => `(${key})`)],
  ['letters of sddl, kinds of rules', plain('sddl_types')],
  ['letters of sddl, files and the registry', plain('sddl_rights')],
  ['letters of sddl, services', plain('sddl_service')],
  ['letters of sddl, active directory', plain('sddl_directory')],
  ['letters of sddl, users', plain('sddl_users')],
  ['well-known users and groups, SID', [
    ...Object.entries(codes.sids), ...byNumber(codes.windows_groups).map(([n, text]) => ['S-1-5-32-' + n, text]), ...byNumber(codes.windows_users).map(([n, text]) => ['S-1-5-21-…-' + n, text]),
  ].map(([sid, text]) => [sid, '', text])],
  ['registry', [...lines('roots').map(([key, rest]) => [key, ...rest.match(/^(\S+) (.*)$/).slice(1)]), ...plain('values')]],
  ['when a service starts, Start in the registry', plain('start')],
]))

// what programs end with. first what's the same nearly everywhere, then program by program
const ask = async (list) => JSON.parse(await lua.doString(`local exits, out = require('whatis.exits'), {}
  for i, one in ipairs({ ${list.map(([name, n]) => `{ ${name ? `'${name}'` : 'false'}, ${n} }`).join(', ')} }) do
    out[i] = one[1] and exits.meaning(one[1], one[2]) or not one[1] and (exits.common(one[2])) or 'nothing'
  end
  return vim.json.encode(out)`))
const answers = async (name, numbers, show = (n) => n) => (await ask(numbers.map((n) => [name, n]))).map((text, i) => [show(numbers[i]), '', text])
const range = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => from + i)
const programs = (await read('../lua/whatis/exits.lua')).match(/M\.programs = \[\[\n(.*?)\]\]/s)[1].trimEnd().split('\n\n').map((block) => {
  const [names, ...rows] = block.split('\n')
  return [names.replace(' +', '').split(', ').map((name) => name.replace(/^~|\?$/g, '')), rows.map((row) => row.match(/^(\S+) (.*)$/).slice(1)), names.endsWith(' +')]
})
const exitPage = new Map([
  ['nearly everywhere', await answers('', [0, 1, 2, 101, 124, 125, 126, 127, 128, 255])],
  ['ended by a signal, which is 128 and its number', await answers('', [...range(129, 143), 146, 148, 152, 153, 159])],
  ['from sysexits.h, for programs that use it', await answers('', range(64, 78))],
  ['on windows', [...await answers('', [9009, 4294967295, 4294901760]), ...(await lua.doString(`local out = {}
    for i, n in ipairs({ 3221225477, 3221225725, 3221225781, 3221225786, 3221226505, 3762504530 }) do out[i] = { n, require('whatis').explain('exited with code ' .. n)[1].short } end
    return vim.json.encode(out)`).then(JSON.parse)).map(([n, text]) => [n, hex(n), text])]],
])
for (const [names, rows, sum] of programs.sort(([[a]], [[b]]) => a < b ? -1 : 1)) {
  const list = names[0] === 'curl' ? byNumber(errors.curl).map(([n, text]) => [n, '', text])
    : rows.map(([n, text]) => [n, '', text])
  if (names[0] === 'ffmpeg') {
    const windows = (n) => `${n} <small>${2 ** 32 - 256 + n} on windows</small>`
    list.push(['8', '', (await ask([['ffmpeg', 8]]))[0]], ...await answers('ffmpeg', [183]), ...await answers('ffmpeg', [218, 228, 234, 243, 244, 251, 254], windows))
  }
  list.sort(([a], [b]) => parseInt(a) - parseInt(b))
  if (sum) list.push(['others', '', 'these numbers added up, so 5 means 1 and 4'])
  exitPage.set(names.join(', '), list)
}
await codePage('exits.html', exitPage, programs.length - 5) // the title names five of them

// vim's options, with the letters and words that each one can have
const options = []
for (const line of (await read('../lua/whatis/options.lua')).match(/\[=\[\n(.*?)\]=\]/s)[1].trimEnd().split('\n')) {
  const [, word, meaning] = line.match(/^  (\S+) (.*)$/) ?? []
  const [, name, short, sort, text] = line.match(/^(\w+) ?(\w*) (:|=\w*) ?(.*)$/) ?? []
  if (word) options.at(-1).words.push([word, meaning])
  else options.push({ name, short, sort, text, words: [] })
}
// # is where the value goes, and #{...} what to say without one
const say = (text) => escape(text.replace(/##/g, '\0').replace(/#\{(.*?)\}/g, '$1').replace('#in', 'n spaces in').replace('#out', 'n spaces back').replace(/#(?![a-z])/g, 'n').replace(/\0/g, '#'))
const word = (text, meaning, option) => text === '""' ? 'empty' : /flags|cino/.test(option.sort) ? escape(text) : escape(text.replace(/#/g, meaning.includes('#{') ? '…' : 'n'))
const words = (option) => `<ul class="letters">\n${option.words.map(([text, meaning]) => `<li><b>${word(text, meaning, option)}</b> ${say(meaning)}</li>`).join('\n')}\n</ul>`
const vimOpt = await read('vim-opt.html')
await writeFile('site/vim-opt.html', vimOpt.replace('FORMATOPTIONS', () => words(options.find((option) => option.name === 'formatoptions'))))
const rows = (list) => `<table class="options">\n${list.map((option) => `<tr id="${option.name}"><td>${option.name}${option.short && ` <small>${option.short}</small>`}</td><td>${say(option.text)}${option.words.length ? words(option) : ''}</td></tr>`).join('\n')}\n</table>`
const letters = [...new Set(options.map((option) => option.name.startsWith('t_') ? 't_' : option.name[0]))]
const parts = letters.map((letter) => [letter === 't_' ? 'terminal codes' : letter, options.filter(({ name }) => letter === 't_' ? name.startsWith('t_') : name[0] === letter && !name.startsWith('t_'))])
await writeFile('site/options.html', (await read('options.html')).replaceAll('COUNT', options.filter(({ name }) => !name.startsWith('t_')).length)
  .replace('LINKS', () => parts.map(([name]) => `<a href="#${id(name)}">${name}</a>`).join('\n'))
  .replace('TABLES', () => parts.map(([name, list]) => `<h2 id="${id(name)}">${name}</h2>\n${rows(list)}`).join('\n')))
console.log(options.length, 'options of vim')
