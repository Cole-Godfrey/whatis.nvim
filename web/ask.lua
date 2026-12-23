local whatis = require('whatis')
local checker = require('whatis.check')

-- what the page calls. one line gets answers, and several lines get a note each
function ask(text)
  if not vim.trim(text):gsub('\\\r?\n', ' '):find('\n') then -- a command can go on in the next line, with \ at the end
    return vim.json.encode({ answers = whatis.explain(text) })
  end
  local lines = {}
  for i, line in ipairs(vim.split(vim.trim(text), '\r?\n')) do
    lines[i] = { line, i <= 2000 and whatis.notes(line) or nil }
  end
  return vim.json.encode({ lines = lines })
end

-- what the pages about wrong comments, dates and schedules call, for a file and for its text
function wants(path, sort)
  return checker.can_check(path) and not checker.is_skipped(path) and (sort ~= 'days' or path:find('%.ya?ml$') ~= nil or path:find('cron') ~= nil)
end
function check(path, text, sort)
  local all, right, dates, days = checker.lines(vim.split(text, '\r?\n'), path)
  local finds = vim.tbl_filter(function(find)
    return (find.lie.days and 'days' or find.lie.text and 'dates' or 'comments') == sort
  end, all)
  return vim.json.encode({ finds = finds, right = sort == 'dates' and dates or sort == 'days' and days or right - dates - days })
end
