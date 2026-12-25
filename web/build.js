// puts the whole site into web/site
import { copyFile, mkdir, readFile, rm, writeFile } from 'node:fs/promises'
import { build } from 'esbuild'
import { Lua } from 'wasmoon-lua5.1'
import { bundle } from './bundle.js'

process.chdir(import.meta.dirname)
await rm('site', { recursive: true, force: true })
await mkdir('site')
const read = (file) => readFile(file, 'utf8')

const code = await bundle(/(cli|graph|look|server|stdio)\.lua$/) + await read('ask.lua')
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
const appleCount = [...apple.values()].flat().reduce((sum, [first]) => sum + String(first).split('<br>').length, 0)
await writeFile('site/apple.html', (await read('apple.html')).replaceAll('COUNT', appleCount.toLocaleString('en'))
  .replace('LINKS', () => [...apple.keys()].map((name) => `<a href="#${id(name)}">${name}</a>`).join('\n'))
  .replace('TABLES', () => [...apple].map(([name, rows]) => `<h2 id="${id(name)}">${name}</h2>
<table>
${rows.map(([first, second, text]) => `<tr><td>${first}${second && second !== '-' ? ` <small>${second}</small>` : ''}</td><td>${escape(text)}</td></tr>`).join('\n')}
</table>`).join('\n')))
console.log(appleCount, 'codes of apple')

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
