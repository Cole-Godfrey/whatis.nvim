# alt+k lists what each part of the command you're typing does. after a command fails, a line says what its exit code
# means, and `whatis 1767225600` explains a value. needs nushell 0.116 and either neovim or wat, see
# https://github.com/Cole-Godfrey/whatis.nvim#in-nushell

const folder = path self .

def wat [args: list<string>] {
  let wat = which --all wat | where type == external
  if ($wat | is-not-empty) {
    ^wat ...$args | complete
  } else if (which nvim | is-not-empty) {
    ^nvim -l ($folder | path join bin wat) ...$args | complete
  } else {
    error make --unspanned { msg: 'whatis needs neovim, or wat from github.com/Cole-Godfrey/whatis.nvim/releases' }
  }
}

def answers [text: string] {
  let said = wat [--json '--' $text] | get stdout
  if ($said !~ '^\[') {
    error make --unspanned { msg: 'whatis needs a newer wat, from github.com/Cole-Godfrey/whatis.nvim/releases' }
  }
  $said | from json
}

# the first sentence of a help text. "Show hidden files." turns into "show hidden files", like the texts of wat
def plain [text: string] {
  let first = $text | lines | get --optional 0 | default '' | str replace --regex '\. [A-Z].*' '' | str trim --right --char '.'
  if $first =~ '^[A-Z][a-z ]' { ($first | str substring 0..0 | str lowercase) + ($first | str substring 1..) } else { $first }
}

# cuts a line into its commands: nushell's own ones with their flags, and other programs with everything behind them
def commands [line: string] {
  let known = scope commands
  mut list = []
  mut inside = false # behind a program, so what comes next belongs to it
  mut end = 0
  for token in (ast --flatten $line) {
    let span = $token.span
    if ($line | str substring $end..<$span.start) =~ '[;\n]' { $inside = false }
    if $token.shape == shape_external {
      $list ++= [{ program: true, start: $span.start, end: $span.end, name: $token.content, flags: [] }]
      $inside = true
    } else if $token.shape == shape_internalcall {
      let name = $token.content | str replace --all --regex '\s+' ' '
      $inside = ($known | where name == $name and type == external | is-not-empty)
      $list ++= [{ program: $inside, start: $span.start, end: $span.end, name: $name, flags: [] }]
    } else if $token.shape in [shape_pipe shape_closure shape_block shape_redirection] {
      $inside = false
    } else if ($list | is-not-empty) and ($inside or $token.shape == shape_flag) {
      let last = $list | last
      # -la comes once for each letter
      let flags = if $token.shape == shape_flag and $span.start >= $end { $last.flags ++ [$token.content] } else { $last.flags }
      $list = ($list | drop) ++ [($last | merge { end: (if $inside { $span.end } else { $last.end }), flags: $flags })]
    }
    $end = $span.end
  }
  $list | each {|command| $command | insert text ($line | str substring $command.start..<$command.end) }
}

# what nushell's own help says about a command and its flags
def from-help [command: record] {
  let found = scope commands | where name == $command.name
  if ($found | is-empty) {
    let alias = scope aliases | where name == $command.name
    return ($alias | each {|one| { name: $one.name, means: $'short for ($one.expansion)' } })
  }
  let flags = $found.0.signatures | values | get --optional 0 | default [] | where parameter_type in [switch named]
  let parts = $command.flags | each {|flag|
    if $flag starts-with '--' { $flag | split row '=' | first } else { $flag | str substring 1.. | split chars | each { '-' + $in } }
  } | flatten
  let means = if $found.0.description == '' and $found.0.type == custom { 'a custom command' } else { plain $found.0.description }
  [{ name: $command.name, means: $means }] ++ ($parts | each {|part|
    let flag = $flags | where { ('--' + $in.parameter_name) == $part or $'-($in.short_flag)' == $part }
    if ($flag | is-not-empty) { { name: $part, means: (plain ($flag.0.description | default '')) } }
  } | compact)
}

def from-wat [command: record] {
  let answer = answers $command.text | where title == command
  if ($answer | is-not-empty) {
    return ($answer.0.rows | each {|row| { name: $row.0, means: $row.1 } })
  }
  let help = from-help $command
  if ($help | is-not-empty) { return $help }
  let found = which --all $command.name | where type == external
  [{ name: $command.name, means: (if ($found | is-empty) { "there's no program with that name" } else { $found.0.path }) }]
}

# what each part of a line does
def parts [line: string] {
  commands $line | each {|command|
    if $command.program { from-wat $command } else { from-help $command }
  } | flatten | uniq
}

# what an exit code means for the programs in a line. nushell stops at the first one that fails, like && does in other shells
def ended [code: int, line: string] {
  let programs = commands $line | where program | get text | str join ' && '
  if ($programs | is-empty) { return '' }
  wat [--exit ($code | into string) $programs] | get stdout | str trim
}

def menu [line: string] {
  let last = $env.WHATIS? | default { line: '', code: 0 }
  let rows = if ($line | str trim | is-not-empty) {
    parts $line
  } else if $last.code != 0 {
    let text = ended $last.code $last.line
    [{ name: $'exit code ($last.code)', means: (if $text == '' { "i don't know that one" } else { $text | str replace --regex '^.*?: ' '' }) }]
  } else {
    []
  }
  let rows = if ($rows | is-empty) { [{ name: 'nothing i know', means: '' }] } else { $rows }
  # a menu with one entry closes itself. taking an entry writes the same line again
  $rows ++ (if ($rows | length) == 1 { [{ name: ' ', means: '' }] } else { [] }) | each {|row|
    { value: $line, display_override: $row.name, description: $row.means, span: { start: 0, end: ($line | str length) } }
  }
}

# explains a value, like 0x5f3759df, 1767225600, '*/15 9-17 * * 1-5' or 'exit code 137'
export def --wrapped main [
  ...value: string # quotes are only needed if nushell would read it as something else
]: [nothing -> any, string -> any] {
  let input = $in
  let text = if ($value | is-empty) { $input | default '' } else { $value | str join ' ' }
  let answers = answers $text | each {|answer|
    # a row without a name goes on with the one before
    let rows = $answer.rows? | default [] | reduce --fold [] {|row, all|
      if $row.0 == '' and ($all | is-not-empty) {
        let last = $all | last
        ($all | drop) ++ [{ name: $last.name, value: ($last.value | append $row.1) }]
      } else {
        $all ++ [{ name: $row.0, value: $row.1 }]
      }
    }
    { title: $answer.title, rows: ($rows | reduce --fold {} {|row, all| $all | merge { ($row.name): $row.value } }) }
  }
  match ($answers | length) {
    0 => { error make --unspanned { msg: $'nothing i know: ($text)' } }
    1 => { { what: $answers.0.title } | merge $answers.0.rows }
    _ => { $answers | reduce --fold {} {|answer, all| $all | merge { ($answer.title): $answer.rows } } }
  }
}

export-env {
  # codes and programs that don't get a line, because they said it already
  $env.WHATIS_QUIET = $env.WHATIS_QUIET? | default [1 126 127 130 141 146 148 -1073741510 git make ls]
  let key = $env.WHATIS_KEY? | default { modifier: alt, keycode: char_k }

  # this isn't a string, so nushell doesn't hand it on to other programs
  if ($env.WHATIS? | is-empty) {
    $env.WHATIS = { line: '', code: 0, new: false }
    $env.config.menus ++= [{
      name: whatis
      only_buffer_difference: false
      marker: '? '
      type: { layout: columnar, columns: 1, col_padding: 2 }
      style: { text: green, selected_text: green, description_text: yellow }
      source: {|buffer| menu $buffer }
    }]
    $env.config.keybindings ++= [{
      name: whatis
      modifier: $key.modifier
      keycode: $key.keycode
      mode: [emacs vi_insert vi_normal helix_insert helix_normal]
      event: { send: menu, name: whatis }
    }]
    $env.config.hooks.pre_execution = $env.config.hooks.pre_execution? | default [] | append {||
      $env.WHATIS = { line: (commandline), code: 0, new: true }
    }
    $env.config.hooks.pre_prompt = $env.config.hooks.pre_prompt? | default [] | append {||
      let last = $env.WHATIS
      let code = if $last.new { $env.LAST_EXIT_CODE } else { $last.code }
      $env.WHATIS = { line: $last.line, code: $code, new: false }
      # nushell itself says it when a signal ended a program, and that's a code like -9. windows has much bigger ones
      if $last.new and $code not-in (-64)..0 and $code not-in $env.WHATIS_QUIET and all not-in $env.WHATIS_QUIET {
        let text = ended $code $last.line
        if $text != '' and ($text | split row ' ' | first) not-in $env.WHATIS_QUIET {
          print --stderr $'(ansi attr_dimmed)($text)(ansi reset)'
        }
      }
    }
  }
}
