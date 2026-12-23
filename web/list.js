// hides the rows without what's in the field
const field = document.querySelector('#find')
const nothing = document.querySelector('#nothing')
const rows = [...document.querySelectorAll('tr')].map((row) => {
  const section = row.closest('table').previousElementSibling.textContent
  return [row, [section, row.textContent, row.dataset.more].join(' ').toLowerCase()]
})

const show = () => {
  const words = field.value.toLowerCase().split(/\s+/)
  for (const [row, text] of rows) row.hidden = !words.every((word) => text.includes(word))
  for (const table of document.querySelectorAll('table')) {
    table.hidden = table.previousElementSibling.hidden = !table.querySelector('tr:not([hidden])')
  }
  document.querySelector('nav').hidden = field.value.trim() !== ''
  nothing.hidden = rows.some(([row]) => !row.hidden)
  nothing.querySelector('a').href = './#' + encodeURIComponent(field.value.trim())
}

field.addEventListener('input', show)
if (field.value) show() // the browser fills it in again after going back
