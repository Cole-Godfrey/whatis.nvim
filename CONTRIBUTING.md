# adding something

most of what whatis.nvim knows is in tables, so you can add to it without knowing much lua. if you'd like to start with something small, look at the [good first issues](https://github.com/Cole-Godfrey/whatis.nvim/issues?q=is%3Aissue%20state%3Aopen%20label%3A%22good%20first%20issue%22).

## a value

the end of the [readme](README.md#missing-a-number) says which table is for what. ports are in `lua/whatis/ports.lua`, for example, and each one is a line:

```lua
[5432] = 'postgres',
```

write it in lowercase, in words that make sense to somebody who sees the value for the first time.

then add a line to `tests/run.lua`. this one says that `5432` gets the answer `postgres` when it's in this text:

```lua
says('ports: 5432:5432', '5432', 'postgres')
```

`nvim -l tests/run.lua` runs the tests, which takes about a second.

## a new sort of value

each sort has a file in `lua/whatis/kinds/` with a pattern that finds it and a function that explains it. a small one looks like this:

```lua
local util = require('whatis.util')

local names = { AAPL = 'apple', MSFT = 'microsoft' }

return {
  {
    name = 'stock',
    rank = 1,
    find = util.patterns('%f[%w]%u%u%u%u%f[%W]'),
    explain = function(text)
      local name = names[text]
      return name and { title = 'stock', short = name, rows = { { 'is', name } } }
    end,
  },
}
```

add its name to the list in `lua/whatis/kinds/init.lua`. a `rank` of 1 means it's sure. use 2 for a guess, which shows up in `:Whatis` but not on `K`.

## trying it

`nvim --cmd 'set rtp^=.'` in this folder starts neovim with your version, and `:Whatis 5432` explains what you type after it.

## sending it

say in the pull request where the facts come from, like a link to the docs. and look at the answer in neovim yourself first, also when a program wrote the code for you.
