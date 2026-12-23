local util = require('whatis.util')

local floor, abs, max, min = math.floor, math.abs, math.max, math.min

-- screens store light with a curve, but math on colors needs it without
local function to_light(c)
  return c <= 0.04045 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end

local function from_light(c)
  return c <= 0.0031308 and c * 12.92 or 1.055 * c ^ (1 / 2.4) - 0.055
end

-- oklch says how light a color is, how strong and which hue, close to how people see it
local function to_oklch(r, g, b)
  r, g, b = to_light(r), to_light(g), to_light(b)
  local l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ^ (1 / 3)
  local m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ^ (1 / 3)
  local s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ^ (1 / 3)
  local x = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
  local y = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
  return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s, math.sqrt(x * x + y * y), math.deg(math.atan2(y, x)) % 360
end

local function from_oklab(light, x, y)
  local l = (light + 0.3963377774 * x + 0.2158037573 * y) ^ 3
  local m = (light - 0.1055613458 * x - 0.0638541728 * y) ^ 3
  local s = (light - 0.0894841775 * x - 1.2914855480 * y) ^ 3
  return from_light(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    from_light(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    from_light(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
end

local function to_hsl(r, g, b)
  local top, low = max(r, g, b), min(r, g, b)
  local range, light = top - low, (top + low) / 2
  if range == 0 then
    return 0, 0, light
  end
  local hue = top == r and (g - b) / range or top == g and (b - r) / range + 2 or (r - g) / range + 4
  return hue * 60 % 360, range / (1 - abs(2 * light - 1)), light
end

local function from_hsl(hue, strength, light)
  local function channel(n)
    local k = (n + hue / 30) % 12
    return light - strength * min(light, 1 - light) * max(-1, min(k - 3, 9 - k, 1))
  end
  return channel(0), channel(8), channel(4)
end

-- up to how many degrees something has a name
local hues = {
  { 12, 'pink' }, { 36, 'red' }, { 80, 'orange' }, { 113, 'yellow' }, { 134, 'yellow-green' }, { 164, 'green' }, { 217, 'cyan' },
  { 282, 'blue' }, { 330, 'purple' }, { 360, 'pink' },
}
local tints = {
  { 25, 'pinkish ' }, { 50, 'reddish ' }, { 110, 'yellowish ' }, { 190, 'greenish ' }, { 285, 'bluish ' }, { 330, 'purplish ' }, { 360, 'pinkish ' },
}

local function pick(list, hue)
  for _, item in ipairs(list) do
    if hue <= item[1] then
      return item[2]
    end
  end
end

-- "dark blue". the limits come from comparing it with the names people gave colors in xkcd's survey
local function words(r, g, b)
  local light, strength, hue = to_oklch(r, g, b)
  local shade = light < (strength < 0.1 and 0.3 or 0.22) and 'very dark ' or light < 0.45 and 'dark ' or light > 0.9 and 'very light '
    or light > 0.75 and 'light ' or ''
  if strength < (light > 0.45 and light < 0.85 and 0.042 or 0.035) then
    local tint = strength > 0.012 and pick(tints, hue) or ''
    if light > (tint == '' and 0.965 or 0.92) then
      return tint ~= '' and tint .. 'white' or light > 0.995 and 'white' or 'almost white'
    elseif light < 0.13 then
      return light < 0.05 and 'black' or 'almost black'
    end
    return shade .. tint .. 'gray'
  end

  local name = pick(hues, hue)
  if strength > 0.25 and light > 0.6 and hue > 315 and hue < 345 then
    name = 'magenta'
  elseif (name == 'orange' or hue > 80 and hue < 98) and light < 0.86 and strength < (light > 0.72 and 0.1 or 0.135) then
    name = 'brown'
  elseif name == 'orange' and light < 0.55 then
    name = hue < 42 and 'red' or 'brown'
  elseif name == 'yellow' and light < 0.68 then
    name = 'olive'
  elseif name == 'yellow' and light < 0.77 then
    return 'dark yellow'
  elseif name == 'red' and light > 0.74 then
    name = 'pink'
  elseif name == 'red' and light > 0.7 and strength < 0.2 then
    return 'light red'
  elseif name == 'pink' and light < 0.55 then
    name = hue <= 12 and 'red' or hue > 340 and strength > 0.15 and 'magenta' or 'purple'
  elseif name == 'cyan' and light < 0.71 then
    name = 'teal'
  end
  local top = max(r, g, b)
  if light > 0.6 and (top - min(r, g, b)) / top > 0.6 then -- yellow and cyan are light by nature
    shade = ''
  elseif shade == '' and strength < 0.085 then
    shade = 'grayish '
  end
  return shade .. name
end

-- how the parts of rgb(), hsl(), oklch() and oklab() turn into red, green and blue, and what 100% of each part is
local functions = {
  rgb = {
    whole = { 255, 255, 255 },
    read = function(r, g, b, args)
      -- lots of code counts from 0 to 1 instead
      local small = max(r, g, b) <= 1 and args:find('%.')
      local top = small and 1 or 255
      return r / top, g / top, b / top
    end,
  },
  hsl = {
    whole = { 360, 100, 100 },
    read = function(h, s, l)
      return from_hsl(h % 360, s / 100, l / 100)
    end,
  },
  oklch = {
    whole = { 1, 0.4, 360 },
    read = function(l, c, h)
      return from_oklab(l, c * math.cos(math.rad(h)), c * math.sin(math.rad(h)))
    end,
  },
  oklab = {
    whole = { 1, 0.4, 0.4 },
    read = from_oklab,
  },
}

---@return number? r
---@return number? g
---@return number? b
---@return number? alpha
local function from_function(name, args)
  local kind = functions[name]
  args = args:gsub('deg', '')
  if not kind or args:find('[%a$@{]') then -- var(--x) and other things to work out first
    return
  end
  local n = {}
  for number, percent in args:gmatch('([+-]?[%d.]+)(%%?)') do
    local value = tonumber(number)
    n[#n + 1] = value and percent == '%' and value / 100 * (kind.whole[#n + 1] or 1) or value
  end
  if #n ~= 3 and #n ~= 4 then
    return
  end
  local r, g, b = kind.read(n[1], n[2], n[3], args)
  return r, g, b, n[4]
end

---@return number? r
---@return number? g
---@return number? b
---@return number? alpha
local function from_hex(digits, alpha_first)
  if #digits < 5 then
    digits = digits:gsub('.', '%0%0')
  end
  local n = {}
  for pair in digits:gmatch('..') do
    n[#n + 1] = tonumber(pair, 16) / 255
  end
  if alpha_first and n[4] then
    return n[2], n[3], n[4], n[1]
  end
  return n[1], n[2], n[3], n[4]
end

local color_words = {
  'colou?r', 'background', 'border', 'fill', 'stroke', '%f[%a]fg%f[%A]', '%f[%a]bg%f[%A]', '%f[%a]gui[fbs][gp]%f[%A]', 'palette', 'theme',
  'shadow', 'gradient', 'tint', '%f[%a]hex%f[%A]',
}

local n = util.hex
local find_color = util.patterns(
  '#' .. n(3) .. '%f[^%w_-]', '#' .. n(4) .. '%f[^%w_-]', '#' .. n(6) .. '%f[^%w_-]', '#' .. n(8) .. '%f[^%w_-]',
  '%f[%w]0x' .. n(6) .. '%f[^%w_]', '%f[%w]0x' .. n(8) .. '%f[^%w_]',
  '%f[%w]rgba?%b()', '%f[%w]hsla?%b()', '%f[%w]oklch%b()', '%f[%w]oklab%b()',
  '%f[%w.]%d%d?%d?%.?%d* %d%d?%d?%.?%d*%% %d%d?%d?%.?%d*%%' -- shadcn keeps hsl colors in css without the hsl()
)

-- #123456 can also be an issue, #facade a heading and #bad the length of a lua table
local function sure(digits, ctx, s, e)
  local letters = digits:find('%a')
  if ctx.asked or (letters and digits:find('%d') and #digits > 4) then
    return true
  end
  local before = ctx.line:sub(1, s - 1)
  local said = util.mentions(ctx, color_words) or ctx.line:find('^;', e + 1)
  if letters then
    return said or before:find('["\'`]$')
  end
  local assigned = before:find('[%w-]%s*[:=][^:]*$') and not before:find('%s%($')
  return (said and assigned) or (#digits ~= 4 and before:find('["\']$'))
end

local color = {
  name = 'color',
  find = function(_, init, ctx)
    return find_color(ctx.lower, init)
  end,
  explain = function(text, ctx, s, e)
    text = text:lower()
    local r, g, b, alpha
    local name, args = text:match('^(%a+)(%b())$')
    if name then
      name = name:gsub('a$', '')
      r, g, b, alpha = from_function(name, args)
    elseif text:find('^#') then
      local digits = text:sub(2)
      if ctx.line:sub(1, s - 1):find('[%w_&/]$') or not sure(digits, ctx, s, e) then -- not in &#123456; or page#abc123
        return
      end
      r, g, b, alpha = from_hex(digits, ctx.path:find('%.a?xa?ml$'))
    elseif text:find('^0x') then
      if ctx.asked or not util.mentions(ctx, color_words) then
        return
      end
      r, g, b, alpha = from_hex(text:sub(3), true)
    elseif ctx.line:sub(1, s - 1):find('%-%-[%w-]+:%s*$') then
      name = 'hsl'
      r, g, b, alpha = from_function(name, text)
    end
    if not r then
      return
    end

    local outside = max(r, g, b) > 1.01 or min(r, g, b) < -0.01
    if outside and name == 'rgb' then
      return
    end
    r, g, b = max(0, min(1, r)), max(0, min(1, g)), max(0, min(1, b))
    local function byte(c)
      return floor(c * 255 + 0.5)
    end
    local hex = ('#%02x%02x%02x'):format(byte(r), byte(g), byte(b))
    local looks = words(r, g, b)
    local rows = { { 'shows', '██████', { fg = hex } }, { 'looks', looks } }
    if name then
      rows[#rows + 1] = { 'hex', hex .. (outside and ', as close as most screens get' or '') }
    end
    if name ~= 'rgb' then
      rows[#rows + 1] = { 'rgb', ('%d, %d, %d'):format(byte(r), byte(g), byte(b)) }
    end
    if name ~= 'hsl' then
      local h, strength, light = to_hsl(r, g, b)
      rows[#rows + 1] = { 'hsl', ('%d, %.0f%%, %.0f%%'):format(floor(h + 0.5) % 360, strength * 100, light * 100) }
    end
    if alpha and alpha < 1 then
      rows[#rows + 1] = { 'opacity', ('%.0f%%'):format(alpha * 100) }
    end
    return { title = 'color', short = looks, rows = rows, rank = text:find('^0x') and 2 or 1 }
  end,
}

---@type whatis.Kind[]
return { color }
