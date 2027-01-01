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
# 선행 파일의 PATH 는 도구 초기화 전에 적용된다.
mkdir "$tmp/pre"
printf '%s\n' '#!/bin/sh' 'echo "PROMPT=pre"' > "$tmp/pre/starship"
chmod +x "$tmp/pre/starship"
echo 'path=("$HOME/pre" $path)' > "$tmp/.zshrc.pre.local"
for rc in zsh/zshrc.linux zsh/zshrc.macos; do
  TERM=xterm-256color zsh -fic 'source "$1"; [[ $PROMPT == pre ]]' zsh "$rc"
done
rm "$tmp/.zshrc.pre.local"
# 개인용 상태 표시줄이 있으면 stdin 을 넘겨 대신 실행한다.
mkdir -p "$tmp/.claude"
echo 'printf "local:%s" "$(cat)"' > "$tmp/.claude/statusline-command.local.sh"
[ "$(echo '{"a":1}' | bash claude/statusline-command.sh)" = 'local:{"a":1}' ]
rm "$tmp/.claude/statusline-command.local.sh"
if ./doctor.sh > "$tmp/report"; then exit 1; fi
grep -q 'FAIL ~/.zshrc' "$tmp/report"
test ! -e "$tmp/.config/dotfiles"
mkdir -p "$HOME/.codex"
./doctor.sh > "$tmp/report" || :
grep -q 'FAIL Codex status-line' "$tmp/report"
grep -q 'FAIL Codex hooks' "$tmp/report"
test ! -e "$HOME/.codex/config.toml"
test ! -e "$HOME/.codex/hooks.json"
python3 codex/status-line.py apply
python3 codex/hooks.py apply
./doctor.sh > "$tmp/report" || :
grep -q 'OK   Codex status-line' "$tmp/report"
grep -q 'OK   Codex hooks' "$tmp/report"
plugins="$HOME/.local/share/zsh/plugins"
for name in zsh-autosuggestions zsh-syntax-highlighting; do
  mkdir -p "$plugins/$name"
  echo "loaded+=($name)" > "$plugins/$name/$name.zsh"
done
HOMEBREW_PREFIX="$tmp/brew" zsh -fic 'source zsh/zshrc.macos; [[ $loaded == "zsh-autosuggestions zsh-syntax-highlighting" ]]'
echo 'OK PuTTY, doctor, Codex, zsh'
