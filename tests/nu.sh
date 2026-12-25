#!/bin/sh
# tries whatis.nu in a terminal. needs tmux and nushell. run with: sh tests/nu.sh
cd "$(dirname "$0")/.." || exit 1
failed=0

t() {
  tmux -L whatis-nu -f /dev/null "$@"
}

says() {
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    if t capture-pane -p | grep -qF -- "$2"; then
      echo "ok    $1"
      return
    fi
    sleep 0.3
  done
  echo "FAIL  $1"
  t capture-pane -p
  failed=1
}

config=$(mktemp)
cat > "$config" <<EOF
\$env.config.show_banner = false
\$env.PROMPT_COMMAND = {|| 'here' }
\$env.PROMPT_COMMAND_RIGHT = {|| '' }
use $PWD/whatis.nu
EOF

t kill-server 2>/dev/null
t new-session -d -x 100 -y 30 "nu --no-history --config $config"
says 'it starts' 'here>'
t send-keys -l 'ls -l | first 3'
t send-keys M-k
says "alt+k explains nushell's commands" 'first  return only the first several rows'
t send-keys -l '; tar -xf a.tar'
says 'the list follows what you type' '-f a.tar  which archive'
t send-keys Enter
says 'enter closes it and leaves the line alone' 'here> ls -l | first 3; tar -xf a.tar'
t send-keys C-u
t send-keys -l 'curl -sf http://localhost:9 | from json'
t send-keys Enter
says 'a line says what the exit code means' "curl 7: couldn't connect"
t send-keys M-k
says 'on an empty line it explains the last exit code' "exit code 7  couldn't connect"
t send-keys Escape
sleep 0.7
t send-keys -l 'print (1 + 2)'
t send-keys Enter
sleep 0.5
t send-keys M-k
says 'and has nothing to say after a command that worked' 'nothing i know'
t kill-server
rm "$config"
exit $failed
