import { Lua } from 'wasmoon-lua5.1'

const field = document.querySelector('#value')
const answer = document.querySelector('#answer')
const examples = document.querySelectorAll('#examples button')

const make = (tag, text, ...children) => {
  const node = document.createElement(tag)
  node.textContent = text
  node.append(...children)
  return node
}

// the plugin colors some values, like a terminal color shown in that color
const paint = (node, look = {}) => {
  if (look.fg) node.style.color = look.fg
  if (look.bg) node.style.background = look.bg
  if (look.bold) node.style.fontWeight = 'bold'
  if (look.italic) node.style.fontStyle = 'italic'
  const lines = [look.underline && 'underline', look.strikethrough && 'line-through'].filter(Boolean)
  if (lines.length) node.style.textDecoration = lines.join(' ')
  return node
}

const article = ({ title, short, rows, text }, _, all) => {
  const list = make('dl', '')
  const row = (label, value, look) => list.append(make('div', '', make('dt', label), paint(make('dd', value), look)))
  if (all.length > 1) row('value', text, { fg: 'var(--hue)' })
  if (short) row('kind', title)
  for (const [label, value, look] of rows) if (value !== short || look) row(label, value, look)
  return make('article', '', make('h2', short || title), list)
}

const nothing = () => {
  const link = make('a', 'open an issue')
  link.href = 'https://github.com/Cole-Godfrey/whatis.nvim/issues'
  return make('p', "that's nothing i know. if it should be in here, ", link, '.')
}

const lines = (all) => {
  const list = make('ul', '')
  list.className = 'lines'
  for (const [line, note] of all) list.append(make('li', line, ...(note ? ['  ', make('span', note)] : [])))
  return list
}

const lua = await Lua.create({ customWasmUri: 'lua.wasm' })
await lua.doString(await (await fetch('whatis.lua')).text())
const ask = lua.global.get('ask')

const show = () => {
  field.style.height = 'auto'
  field.style.height = field.scrollHeight + 2 + 'px'
  for (const b of examples) b.setAttribute('aria-pressed', b.textContent === field.value)
  if (!field.value.trim()) return answer.replaceChildren()
  const said = JSON.parse(ask(field.value))
  if (said.lines) answer.replaceChildren(lines(said.lines))
  else answer.replaceChildren(...(said.answers.length ? said.answers.map(article) : [nothing()]))
}

for (const b of examples) {
  b.addEventListener('click', () => {
    field.value = b.textContent
    show()
    if (answer.getBoundingClientRect().top < 0) field.scrollIntoView({ block: 'center' })
  })
}

// a link can bring its own value, like #1767225600
const linked = () => {
  try {
    field.value = decodeURIComponent(location.hash.slice(1)) || field.value
  } catch {}
  show()
}

field.addEventListener('input', show)
addEventListener('hashchange', linked)
linked()
if (matchMedia('(pointer: fine)').matches) field.select()
