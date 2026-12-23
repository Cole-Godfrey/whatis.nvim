// looks for wrong comments, date formats or schedules in a public repository. github sends the files straight to the browser
import { Lua } from 'wasmoon-lua5.1'

const form = document.querySelector('form')
const field = form.querySelector('input')
const state = document.querySelector('#state')
const found = document.querySelector('#found')
const after = document.querySelector('#after')
const { sort } = form.dataset
const most = 5000
const words = {
  comments: { one: 'comment', more: ' that can be compared', wrong: ["doesn't fit", "don't fit"] },
  dates: { one: 'date format', more: '', wrong: ['is wrong', 'are wrong'] },
  days: { one: 'schedule', more: '', wrong: ['runs too often', 'run too often'] },
}[sort]

const make = (tag, ...children) => {
  const node = document.createElement(tag)
  node.append(...children)
  return node
}
const count = (n, one) => `${n.toLocaleString('en')} ${one}${n === 1 ? '' : 's'}`

const row = (url, path, lines, { row: at, lie }) => {
  // a schedule can have its comment on the line above
  const shown = lines.slice(at - 1, lines[at - 1].includes(lie.value) ? at : at + 1).map((line) => line.trim().slice(0, 300))
  const code = make('td')
  const wrong = sort === 'comments' ? lie.says : lie.value
  for (const line of shown) {
    const s = line === shown[0] ? line.lastIndexOf(wrong) : -1
    if (code.firstChild) code.append(make('br'))
    if (s < 0) code.append(line)
    else code.append(line.slice(0, s), make('mark', wrong), line.slice(s + wrong.length))
  }
  const link = make('a', `${path.split('/').pop()}:${at}`)
  link.href = `${url}/blob/HEAD/${path.split('/').map(encodeURIComponent).join('/')}#L${at}`
  return make('tr', code, make('td', `${lie.text ?? lie.is}. `, link))
}

let engine, run = 0
const load = async () => {
  const lua = await Lua.create({ customWasmUri: 'lua.wasm' })
  await lua.doString(await (await fetch('whatis.txt')).text())
  return { wants: lua.global.get('wants'), check: lua.global.get('check') }
}

const check = async (repo) => {
  const mine = ++run // a new one stops the last one
  found.replaceChildren()
  state.textContent = 'getting the list of files'
  const answer = await fetch(`https://api.github.com/repos/${repo}/git/trees/HEAD?recursive=1`)
  if (answer.status === 404) return (state.textContent = `there's no public repository called ${repo}.`)
  if (answer.status === 403 || answer.status === 429) return (state.textContent = 'github only lets you look at 60 repositories an hour like this. try again later.')
  if (!answer.ok) return (state.textContent = `github says there's nothing in ${repo}.`)
  const { wants, check } = await (engine ??= load())
  const all = (await answer.json()).tree.filter((f) => f.type === 'blob' && f.size && f.size < 500_000 && wants(f.path, sort)).map((f) => f.path)
  const paths = all.slice(0, most)
  let next = 0, done = 0, right = 0, stopped = false
  const work = async () => {
    while (next < paths.length && !stopped && mine === run) {
      const path = paths[next++]
      const file = await fetch(`https://raw.githubusercontent.com/${repo}/HEAD/${path.split('/').map(encodeURIComponent).join('/')}`)
      if (file.status === 429) stopped = true
      if (!file.ok) continue
      const text = await file.text()
      if (mine !== run) return
      if (!text.slice(0, 8000).includes('\0')) {
        const said = JSON.parse(check(path, text, sort))
        right += said.right
        const lines = said.finds.length ? text.split(/\r?\n/) : []
        for (const find of said.finds) found.append(row(`https://github.com/${repo}`, path, lines, find))
      }
      done++
      state.textContent = `${count(done, 'file')} of ${paths.length.toLocaleString('en')}`
    }
  }
  await Promise.all(Array.from({ length: 60 }, work))
  if (mine !== run) return
  const wrong = found.children.length
  const looked = done < all.length ? `the first ${count(done, 'file')} of ${all.length.toLocaleString('en')} have` : `${count(done, 'file')} ${done === 1 ? 'has' : 'have'}`
  state.textContent = `${looked} ${count(right + wrong, words.one)}${words.more}. `
    + (wrong ? `${wrong === right + wrong && wrong === 1 ? 'it' : wrong.toLocaleString('en')} ${words.wrong[wrong === 1 ? 0 : 1]}:` : right ? (right === 1 ? "it's right." : "they're all right.") : '')
  after.hidden = false
}

const start = () => {
  const [, owner, name] = field.value.trim().match(/^(?:.*github\.com[/:])?([\w-]+)\/([\w.-]+)/) ?? []
  if (!owner) return (state.textContent = 'type it like owner/name.')
  const repo = `${owner}/${name.replace(/\.git$/, '')}`
  history.replaceState(null, '', `#${repo}`)
  check(repo).catch(() => (state.textContent = "that didn't work. are you online?"))
}

form.addEventListener('submit', (event) => {
  event.preventDefault()
  start()
})
// a link can bring its own repository, like #neovim/neovim
if (location.hash.includes('/')) {
  field.value = decodeURIComponent(location.hash.slice(1))
  start()
}
