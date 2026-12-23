// puts the whole site into web/site
import { copyFile, mkdir, readFile, readdir, rm, writeFile } from 'node:fs/promises'
import { build } from 'esbuild'
import { Lua } from 'wasmoon-lua5.1'

process.chdir(import.meta.dirname)
await rm('site', { recursive: true, force: true })
await mkdir('site')
const read = (file) => readFile(file, 'utf8')

// the plugin's own files in one, behind a stand-in for the parts of neovim they use
let code = await read('../cli/vim.lua')
const unused = /(cli|graph|look|server|stdio)\.lua$/
for (const file of (await readdir('../lua', { recursive: true })).filter((f) => f.endsWith('.lua') && !unused.test(f)).sort()) {
  const name = file.replace(/([/\\]init)?\.lua$/, '').replace(/[/\\]/g, '.')
  code += `\npackage.preload['${name}'] = function(...)\n${await read('../lua/' + file)}\nend\n`
}
code += await read('ask.lua')
await writeFile('site/whatis.txt', code)

await build({
  entryPoints: ['page.js', 'check.js'],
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
for (const file of ['index.html', 'comments.html', 'page.css', 'list.js', 'icon.svg', 'card.png', 'comments.png']) await copyFile(file, 'site/' + file)
await copyFile('../.github/demo.gif', 'site/neovim.gif')
await copyFile('../.github/tmux.gif', 'site/tmux.gif')

// the page with all well-known numbers, in the order and sections of the lists
const lua = await Lua.create()
await lua.doString(code)
const load = async (name) => JSON.parse(await lua.doString(`return vim.json.encode(require('whatis.${name}'))`))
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
