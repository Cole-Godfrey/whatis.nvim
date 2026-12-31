local util = require('whatis.util')

-- Q4_0 comes from block_q4_0 in ggml/src/ggml-common.h (18 bytes per 32 weights).
-- The other averages come from the Llama 3.1 8B example in tools/quantize/README.md.
local formats = {
  Q4_0 = 4.5, Q4_K_M = 4.8944, Q5_K_S = 5.5704, IQ3_XS = 3.4977,
}

local parts = {
  Q4 = 'uses 4-bit weights', Q5 = 'uses 5-bit weights', IQ3 = 'uses importance-aware 3-bit quantization',
  ['0'] = 'the original block format, with one scale per block', K = 'groups weights into larger blocks',
  M = 'medium variant', S = 'small variant', XS = 'extra-small variant',
}

local function explain(text, ctx, s, e)
  local name = text:upper()
  if name == 'F16' then
    local filename = ctx.lower:find('^%.gguf%f[^%w_]', e + 1)
    local tag = ctx.lower:sub(1, s - 1):find('%f[%w]ollama%s+run%s+[%w_./:%-]+[:%-]$')
      and not ctx.lower:find('^[%.%-%/:%w_]', e + 1)
    if filename or tag then
      return { title = 'model precision', short = '16 bits for each number of the model', rows = {
        { 'F16', 'half-precision floating point' }, { 'weight size', '2 bytes per number' },
      } }
    end
    return
  end

  local bits = formats[name]
  if not bits then
    return
  end
  local short = ('about %.1f bits for each number of the model'):format(bits)
  if bits < 16 / 3 then
    short = short .. ', so less than a third of the size with 16 bits'
  else
    short = short .. ', so a little over a third of the size with 16 bits'
  end
  local rows = {}
  for part in name:gmatch('[^_]+') do
    rows[#rows + 1] = { part, parts[part] }
  end
  rows[#rows + 1] = { 'weight size', short }
  rows[#rows + 1] = { 'quality', 'rounding the weights saves memory and can make answers less accurate' }
  return { title = 'model quantization', short = short, rows = rows }
end

return {
  {
    name = 'model quantization', rank = 1,
    find = util.patterns('%f[%w_][iI]?[qQ]%d+_[%w_]+%f[^%w_]', '%f[%w_][fF]16%f[^%w_]'),
    explain = explain,
  },
}
