#!/usr/bin/env -S zsh -f
# tries whatis.plugin.zsh in a shell in a terminal that nobody sees
emulate -L zsh
setopt extended_glob
zmodload zsh/zpty zsh/datetime
folder=${0:A:h:h}
home=$(mktemp -d)
mkdir $home/bin
for name code in rsync 23 grep 1 foo 137 git 128 timeout 124; do
  print -l '#!/bin/sh' "exit $code" > $home/bin/$name
  chmod +x $home/bin/$name
done
integer passed failed

start() { # what gets set before the plugin
  zpty -d shell 2>/dev/null
  screen=
  zpty shell "env -i HOME=$home PATH=${(q)home}/bin:${(q)PATH} TERM=xterm-256color PS1='$ ' zsh -f -i"
  type "stty rows 40 cols 110; $1; source $folder/whatis.plugin.zsh; echo re''ady"$'\n'
  shows '' ready
}

type() {
  screen=
  zpty -w -n shell $1
}

# waits until a text is on the screen
seen() {
  local piece
  float end=$(( EPOCHREALTIME + ${2:-5} ))
  while (( EPOCHREALTIME < end )); do
    if zpty -r -t shell piece; then
      screen+=$piece
    else
      [[ ${${screen//$'\e'[\[\]][0-9;?]#[a-zA-Z]/}//$'\r'/} == *$1* ]] && return 0
      sleep 0.02
    fi
  done
  return 1
}

shows() { # name, text
  if seen $2; then
    (( passed++ ))
  else
    (( failed++ ))
    print -r "FAIL ${1:-start}: there's no \"$2\" in ${(V)screen}"
  fi
}

hides() { # name, text that ends the wait, text that may not be there
  shows $1 $2
  if [[ $screen == *$3* ]]; then
    (( failed++ ))
    print -r "FAIL $1: \"$3\" is in ${(V)screen}"
  else
    (( passed++ ))
  fi
}

start ''
type $'rsync -a src/ host:\n'
shows 'after a command' "rsync 23: some files weren't copied"
type $'\ek'
shows 'the key on an empty line' "rsync 23: some files weren't copied"
type 'tar -xzvf backup.tar.gz'
type $'\ek'
shows 'the key on a command' 'packed with gzip'
type $'\C-u'
type $'cd / && foo; echo do\'\'ne\n'
hides 'only the last part counts' done 'stopped by'
type $'foo\n'
shows 'any program' '137: stopped by signal 9'
type $'grep x y; echo do\'\'ne\n'
type $'grep x y\n'
type $'echo do\'\'ne\n'
hides 'a quiet code' done 'nothing found'
type $'git x\n'
type $'echo do\'\'ne\n'
hides 'a quiet program' done 'gave up'
type $'\n'
type $'alias r="timeout 5 foo"\n'
type $'r\n'
shows 'an alias' 'timeout 124: the time was up'
type $'zzz qqq\ek'
shows 'an unknown command' 'nothing i know'
type $'\C-u'
type $'stty rows 12; echo do\'\'ne\n'
shows '' done
type $'docker run --rm -it -p 8080:80 -v $PWD:/app node:18-alpine sh -c "npm ci && npm test" 2>&1 | tee log\ek'
hides 'a long text gets cut' 'starts a container' 'runs the test script'

start "WHATIS_QUIET=all WHATIS_KEY='^X?'"
type $'rsync a b\n'
type $'echo do\'\'ne\n'
hides 'all of them quiet' done 'copied'
type $'rsync -z\C-x?'
shows 'another key' 'packs it on the way'

start 'precmd() { true }; a() { true }; precmd_functions=(a)'
type $'rsync a b\n'
shows 'after another hook' 'rsync 23: '

start 'bindkey -v'
type $'rsync -z\eK'
shows 'vi mode' 'packs it on the way'

zpty -d shell
rm -r $home
print "$passed passed, $failed failed"
(( ! failed ))
