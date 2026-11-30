# macOS·Linux 공통 대화형 CLI 설정. 플랫폼별 zshrc 에서 읽는다.

if (( $+commands[zoxide] )); then
  export _ZO_DOCTOR=0
  eval "$(zoxide init zsh --cmd cd)"
fi

# Debian·Ubuntu 패키지명의 실행 파일도 익숙한 명령으로 쓸 수 있다.
if (( ! $+commands[fd] && $+commands[fdfind] )); then alias fd=fdfind; fi
if (( ! $+commands[bat] && $+commands[batcat] )); then alias bat=batcat; fi

if (( $+commands[fzf] )); then
  () {
    local finder viewer
    if (( $+commands[fd] )); then finder=fd
    elif (( $+commands[fdfind] )); then finder=fdfind; fi
    if (( $+commands[bat] )); then viewer=bat
    elif (( $+commands[batcat] )); then viewer=batcat; fi

    export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS---height 40% --layout=reverse --border --info=inline}"
    if [[ -n $finder ]]; then
      export FZF_DEFAULT_COMMAND="${FZF_DEFAULT_COMMAND-$finder --type f --hidden --exclude .git}"
      export FZF_CTRL_T_COMMAND="${FZF_CTRL_T_COMMAND-$FZF_DEFAULT_COMMAND}"
    fi
    if [[ -n $viewer && -z ${FZF_CTRL_T_OPTS+x} ]]; then
      export FZF_CTRL_T_OPTS="--preview '$viewer --paging=never --color=always --style=numbers -- {}'"
    fi
  }
  if _dotfiles_fzf_init="$(fzf --zsh 2>/dev/null)"; then
    eval "$_dotfiles_fzf_init"
  fi
  unset _dotfiles_fzf_init
fi

# fzf 가 파일 검색을 설정한 뒤 Atuin 이 명령 히스토리용 Ctrl-R 을 등록한다.
[[ ! -r "$HOME/.config/dotfiles/zsh/atuin.zsh" ]] || source "$HOME/.config/dotfiles/zsh/atuin.zsh"
