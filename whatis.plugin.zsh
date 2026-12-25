# alt+k, or K in vi's normal mode, explains the command you're typing. after a command fails, a line says what its
# exit code means. needs neovim or wat, see https://github.com/Cole-Godfrey/whatis.nvim#in-zsh

typeset -g _whatis_folder=${${(%):-%x}:A:h} _whatis_line= _whatis_last= _whatis_code=0

: ${WHATIS_KEY='^[k'}
# codes and programs that don't get a line, because they or zsh said it already
(( $+WHATIS_QUIET )) || typeset -ga WHATIS_QUIET=(1 126 127 130 141 146 148 git make ls)

_whatis_wat() {
  if (( $+commands[wat] )); then
    command wat "$@"
  elif (( $+commands[nvim] )); then
    command nvim -l $_whatis_folder/bin/wat "$@"
  else
    print -ru2 'this needs neovim, or wat from github.com/Cole-Godfrey/whatis.nvim/releases'
    return 2
  fi
}

whatis-explain() {
  emulate -L zsh
  local text='nothing i know'
  if [[ $BUFFER == *[^[:space:]]* ]]; then
    text=$(_whatis_wat -- "$BUFFER" 2>&1)
    text=${text#command$'\n'}
  elif (( _whatis_code )); then
    text=$(_whatis_wat --exit $_whatis_code "$_whatis_last" 2>&1)
    text=${text:-"i don't know what $_whatis_code means here"}
  fi

  # a text that doesn't fit below the prompt would push it off the screen
  local -a rows=("${(@f)text}")
  local -i room=$(( LINES - BUFFERLINES - 3 )) i width
  for (( i = 1; i <= $#rows; i++ )); do
    width=${(m)#rows[i]}
    (( room -= width ? (width - 1) / COLUMNS + 1 : 1 ))
    if (( room < 0 )); then
      rows=("${(@)rows[1,i-2]}" …)
      break
    fi
  done
  zle -M -- "${(F)rows}"
}

_whatis_preexec() {
  _whatis_line=$3
}

_whatis_precmd() {
  local code=$? text
  [[ -n $_whatis_line ]] || return 0
  emulate -L zsh
  _whatis_code=$code _whatis_last=$_whatis_line _whatis_line=
  local -a quiet=(${=WHATIS_QUIET})
  (( code && ! $quiet[(Ie)$code] && ! $quiet[(Ie)all] )) || return 0
  text=$(_whatis_wat --exit $code "$_whatis_last" 2>/dev/null)
  # it's always one line, like "rsync 23: some files weren't copied"
  if [[ $text == (*' '|)$code:' '* && $text != *$'\n'* ]] && (( ! $quiet[(Ie)${text%% *}] )); then
    [[ -n $NO_COLOR ]] || text=$'\e[2m'$text$'\e[0m'
    print -ru2 -- $text
  fi
}

zle -N whatis-explain
if [[ -n $WHATIS_KEY ]]; then
  bindkey -M emacs $WHATIS_KEY whatis-explain
  bindkey -M vicmd K whatis-explain
fi

autoload -Uz add-zsh-hook
add-zsh-hook preexec _whatis_preexec
add-zsh-hook precmd _whatis_precmd
