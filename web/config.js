// looks for lines that do nothing in a neovim config, in one that's pasted or in a public repository
import { count, files, link, lua, make, read, Say, why } from './repo.js'

const form = document.querySelector('form')
const field = form.querySelector('textarea')
const state = document.querySelector('#state')
const found = document.querySelector('#found')
const after = document.querySelector('#after')

const row = (repo, { path, row: at, text, fix, before, code, after }) => {
  const place = make(repo ? 'a' : 'span', repo ? `${path.split('/').pop()}:${at}` : `line ${at}`)
  if (repo) place.href = link(repo, path, at)
  const line = make('td', before.trimStart().slice(-80), make('mark', code.slice(0, 300)), after.slice(0, 200))
  const reason = make('td', `${text}. `, place)
  if (fix?.length > 30) {
    reason.append(make('pre', fix))
    reason.lastChild.className = 'wrap'
  }
  return make('tr', line, reason)
}

// the folder with the init.lua. if there are several, it's the one that isn't as deep as the others
const other = /^(lua|plugin|after|tests?|pack|plugged|colors|spec|vendor)$/
const folder = (paths) => {
  const folders = paths.filter((path) => /(^|\/)init\.(lua|vim)$/.test(path)).map((path) => path.replace(/\/?[^/]+$/, ''))
    .filter((path) => !path || /n?vim/i.test(path) && !path.split('/').some((part) => other.test(part)))
  const depth = (path) => (path ? path.split('/').length : 0)
  const size = (path) => paths.filter((file) => file.startsWith(path)).length
  return folders.sort((a, b) => depth(a) - depth(b) || size(b) - size(a))[0]
}

let run = 0
const show = (finds, looked, repo) => {
  found.replaceChildren(...finds.map((find) => row(repo, find)))
  state.textContent = finds.length ? `${looked}. ${finds.length === 1 ? 'this does' : `these ${finds.length} do`} nothing:` : `${looked}, and as far as i can tell, everything in there does something.`
  after.hidden = false
}
const check = async (repo, inside) => {
  const mine = ++run // a new one stops the last one
  found.replaceChildren()
  state.textContent = 'getting the list of files'
  const paths = await files(repo)
  const root = inside?.replace(/\/?(init\.(lua|vim))?$/, '') ?? folder(paths)
  if (root === undefined) throw new Say(`there's no init.lua or init.vim of neovim in ${repo}.`)
  const global = await lua()
  const start = root ? `${root}/` : ''
  const wanted = paths.filter((path) => path.startsWith(start) && global.get('is_config')(path.slice(start.length)))
  const list = []
  await read(repo, wanted.slice(0, 1000), (path, text) => {
    if (mine !== run) return false
    list.push({ path, text })
    state.textContent = `${count(list.length, 'file')} of ${wanted.length}`
  })
  if (mine !== run) return
  list.sort((a, b) => wanted.indexOf(a.path) - wanted.indexOf(b.path))
  const finds = JSON.parse(global.get('idle')(JSON.stringify(list)))
  show(finds, `${count(list.length, 'file')}${root ? ` in ${root}` : ''}`, repo)
}
const paste = async (text) => {
  const mine = ++run
  const global = await lua()
  if (mine !== run) return
  const [first] = text.split(/^\s*lua\s*<</m) // vim script can have lua in it
  const path = /^\s*(local\s|return\b|require\b|vim\.|--)/m.test(first) ? 'init.lua' : 'init.vim'
  show(JSON.parse(global.get('idle')(JSON.stringify([{ path, text }]))), count(text.trim().split('\n').length, 'line'))
}

const start = () => {
  const text = field.value.trim()
  const [, owner, name, inside] = text.match(/^(?:\S*github\.com[/:])?([\w-]+)\/([\w.-]+)(?:\/(?:tree|blob)\/[^/\s]+\/(\S+))?\/?$/) ?? []
  const repo = owner && `${owner}/${name.replace(/\.git$/, '')}`
  if (repo) history.replaceState(null, '', `#${repo}`)
  if (text) (repo ? check(repo, inside) : paste(text)).catch((error) => (state.textContent = why(error)))
}

form.addEventListener('submit', (event) => {
  event.preventDefault()
  start()
})
field.addEventListener('keydown', (event) => {
  if (event.key === 'Enter' && !field.value.trim().includes('\n') && !/\s/.test(field.value.trim())) {
    event.preventDefault()
    start()
  }
})
field.addEventListener('input', () => (field.rows = Math.min(field.value.split('\n').length, 8)))
field.addEventListener('paste', () => setTimeout(start))
// a link can bring its own repository, like #nvim-lua/kickstart.nvim
if (location.hash.includes('/')) {
  field.value = decodeURIComponent(location.hash.slice(1))
  start()
}
