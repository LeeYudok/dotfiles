#!/usr/bin/env bash
# 실제 사용자 설정을 읽지 않고 두 zshrc의 PuTTY 선택과 진단기 실패를 검증한다.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp" ZDOTDIR="$tmp" PATH="$tmp:/usr/bin:/bin:$(dirname "$(command -v zsh)")"
printf '%s\n' '#!/bin/sh' 'echo "PROMPT=normal"' > "$tmp/starship"
chmod +x "$tmp/starship"
for rc in zsh/zshrc.linux zsh/zshrc.macos; do
  for pair in putty-256color:auto xterm-256color:1; do
    TERM=${pair%:*} DOTFILES_ASCII=${pair#*:} zsh -fic 'source "$1"; [[ $PROMPT == "%n@%m %~ > " && $aliases[ll] == "ls -l" ]]' zsh "$rc"
  done
  TERM=putty DOTFILES_ASCII=0 zsh -fic 'source "$1"; [[ $PROMPT == normal ]]' zsh "$rc"
done
if ./doctor.sh > "$tmp/report"; then exit 1; fi
grep -q 'FAIL ~/.zshrc' "$tmp/report"
test ! -e "$tmp/.config/dotfiles"
echo 'OK PuTTY, doctor'
