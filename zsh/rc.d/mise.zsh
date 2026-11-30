# 대화형 셸에서 현재 프로젝트의 도구 경로를 적용한다.
if [[ -o interactive ]] && (( $+commands[mise] )); then
  eval "$(mise activate zsh)"
fi
