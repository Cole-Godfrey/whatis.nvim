#!/bin/sh
# for tmux: alt and click on a value in any pane to see what it means, or press a key to go through all of them
wat=$(cd "$(dirname "$0")" && pwd)/bin/wat
command -v nvim >/dev/null || wat=wat # the one that runs without neovim
click=$(tmux show-option -gqv @whatis-click)
key=$(tmux show-option -gqv @whatis-key)
look=$(tmux show-option -gqv @whatis-look)

# the line goes through an option, so nothing on the screen ever ends up in a shell command
explain_on() {
  tmux bind-key -T "$1" "$2" set-option -gF @whatis-at "#{client_name} #{client_width} #{client_height} \
#{status-position} #{status} #{pane_id} #{pane_left} #{pane_top} #{scroll_position} #{$3_x} #{$3_y} #{$4}" \
    '\;' run-shell -b "'$wat' --tmux"
}

[ -n "$click" ] || tmux bind-key -n M-MouseDown1Pane select-pane -t =
explain_on root "${click:-M-MouseUp1Pane}" mouse mouse_line
if [ -n "$key" ]; then
  explain_on copy-mode "$key" copy_cursor copy_cursor_line
  explain_on copy-mode-vi "$key" copy_cursor copy_cursor_line
fi
if [ -n "$look" ]; then
  tmux bind-key "$look" run-shell -b "'$wat' --tmux-look '$wat' '#{client_name}' '#{pane_id}' #{pane_left} #{pane_top} \
#{pane_width} #{pane_height} #{status-position} #{status} #{scroll_position}"
fi
