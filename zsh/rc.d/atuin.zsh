# 명령 기록은 로컬에 저장하고 기존 위쪽 화살표 동작을 보존한다.
if [[ -o interactive ]] && (( $+commands[atuin] )); then
  export ATUIN_AUTO_SYNC=false ATUIN_UPDATE_CHECK=false
  export ATUIN_DAEMON__ENABLED=false
  eval "$(atuin init zsh --disable-up-arrow)"
fi
