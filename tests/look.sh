#!/bin/sh
# tries wat --look in a terminal. needs tmux. run with: sh tests/look.sh path/to/wat
cd "$(dirname "$0")/.." || exit 1
wat=${1:-bin/wat}
failed=0

t() {
  tmux -L whatis-test -f /dev/null "$@"
}

says() {
  for _ in 1 2 3 4 5 6 7 8 9 10; do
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

t kill-server 2>/dev/null
t new-session -d -x 80 -y 20 "printf 'a = 0x5f3759df\nb = 1767225600, 4711\n' | $wat --look; echo bye; sleep 9"
says 'it starts with the last value' 'unix time in seconds'
t send-keys Tab
says 'tab goes to the next one' 'quake iii'
t send-keys Down
says 'the arrow keys change the row' 'unix time in seconds'
t send-keys -l "$(printf '\033[<0;18;2M')"
says 'a click explains plain numbers too' '0x1267'
t send-keys q
says 'q closes it' 'bye'
t kill-server
t new-session -d -x 80 -y 20 "printf '0 9 * * 1 /usr/bin/backup\nset -e; took 1 KB\nchmod 0640 x\n' | $wat --look; echo bye; sleep 9"
says 'it knows schedules and commands without a file around them' 'read, write'
t kill-server
exit $failed
