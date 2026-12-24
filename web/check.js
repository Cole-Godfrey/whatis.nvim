// looks for wrong comments, date formats or schedules in a public repository
import { count, files, link, lua, make, read, why } from './repo.js'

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

const row = (repo, path, lines, { row: at, lie }) => {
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
  const place = make('a', `${path.split('/').pop()}:${at}`)
  place.href = link(repo, path, at)
  return make('tr', code, make('td', `${lie.text ?? lie.is}. `, place))
}

let run = 0
const check = async (repo) => {
  const mine = ++run // a new one stops the last one
  found.replaceChildren()
  state.textContent = 'getting the list of files'
  const paths = await files(repo)
  const global = await lua()
  const wants = global.get('wants'), look = global.get('check')
  const all = paths.filter((path) => wants(path, sort))
  let done = 0, right = 0
  await read(repo, all.slice(0, most), (path, text) => {
    if (mine !== run) return false
    if (!text.slice(0, 8000).includes('\0')) {
      const said = JSON.parse(look(path, text, sort))
      right += said.right
      const lines = said.finds.length ? text.split(/\r?\n/) : []
      for (const find of said.finds) found.append(row(repo, path, lines, find))
    }
    done++
    state.textContent = `${count(done, 'file')} of ${Math.min(all.length, most).toLocaleString('en')}`
  })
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
  check(repo).catch((error) => (state.textContent = why(error)))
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
