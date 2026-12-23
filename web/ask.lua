local whatis = require('whatis')
local checker = require('whatis.check')

-- what the page calls. one line gets answers, and several lines get a note each
function ask(text)
  if not vim.trim(text):find('\n') then
    return vim.json.encode({ answers = whatis.explain(text) })
  end
  local lines = {}
  for i, line in ipairs(vim.split(vim.trim(text), '\r?\n')) do
    lines[i] = { line, i <= 2000 and whatis.notes(line) or nil }
  end
  return vim.json.encode({ lines = lines })
end

-- what the page about wrong comments calls, for a file and for its text
function wants(path)
  return checker.signs(path) ~= nil and not checker.is_skipped(path)
end
function check(path, text)
  local finds, right = checker.lines(vim.split(text, '\r?\n'), path)
  return vim.json.encode({ finds = finds, right = right })
end
