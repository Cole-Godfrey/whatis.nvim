local whatis = require('whatis')
local checker = require('whatis.check')
local config = require('whatis.config')

-- what gets a note when somebody pastes several lines
whatis.setup({ inline = {
  'aws id', 'capabilities', 'constant', 'cron', 'device', 'dns answer', 'downloaded file', 'duration', 'error code', 'error name', 'exit code', 'file attribute',
  'http status', 'ip', 'key code', 'kubernetes', 'linter code', 'mode', 'oid', 'protocol', 'sid', 'signal', 'size', 'support', 'system call', 'time zone', 'unix time', 'uuid', 'version',
  'windows',
} })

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

-- what the page about neovim configs calls, with all files of one config as json
function is_config(path)
  return config.is_config(path)
end
function idle(files)
  local list = vim.json.decode(files)
  for _, file in ipairs(list) do
    file.lines = vim.split(file.text, '\r?\n')
  end
  local found, finds = config.check(list), {}
  for _, file in ipairs(list) do
    for _, find in ipairs(found[file.path]) do
      local line = file.lines[find.row]
      finds[#finds + 1] = {
        path = file.path, row = find.row, text = find.text, fix = find.fix,
        before = line:sub(1, find.s - 1), code = line:sub(find.s, find.e), after = line:sub(find.e + 1),
      }
    end
  end
  return vim.json.encode(finds)
end
