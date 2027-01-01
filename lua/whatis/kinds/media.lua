-- media types whose names don't explain what they contain
local util = require('whatis.util')

local types = {
  ['application/octet-stream'] = 'any kind of file, so browsers download it',
  ['application/x-www-form-urlencoded'] = 'form fields as key=value pairs, joined with & and with special characters escaped',
  ['multipart/form-data'] = 'form fields in separate parts, so files can be uploaded too',
  ['text/event-stream'] = 'a stream of server-sent events over http',
  ['application/x-ndjson'] = 'one json value on each line',
  ['application/problem+json'] = 'json that explains what went wrong in an http api',
  ['application/vnd.openxmlformats-officedocument.wordprocessingml.document'] = 'a word document (.docx)',
  ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'] = 'an excel spreadsheet (.xlsx)',
  ['application/vnd.openxmlformats-officedocument.presentationml.presentation'] = 'a powerpoint presentation (.pptx)',
}

local token = '[%w!#$&^_.+%-]'
local boundary = '[%w!#$&^_.+/%-]'

return {
  {
    name = 'media',
    rank = 1,
    find = util.patterns('%f' .. boundary .. token .. '+/' .. token .. '+%f[^%w!#$&^_.+/%-]'),
    explain = function(text)
      local description = types[text:lower()]
      return description and { title = 'media type', short = description, rows = { { 'means', description } } }
    end,
  },
}
