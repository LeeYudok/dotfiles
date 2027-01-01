#!/usr/bin/env bash
# 실행 파일과 설정을 읽기 전용으로 점검한다. 선택 도구 누락은 실패로 처리하지 않는다.
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.local/share/dotfiles/bin:$HOME/.local/share/dotfiles/shell-tools/current/bin:$HOME/.local/bin:$PATH"
bad=0
tool() {
  local level=$1 label=$2 cmd version
  shift 2
  for cmd in "$@"; do
    if command -v "$cmd" >/dev/null; then
      if version=$("$cmd" --version 2>/dev/null) && [ -n "$version" ]; then
        printf 'OK   %-12s %s (%s)\n' "$label" "${version%%$'\n'*}" "$(command -v "$cmd")"
        return
      fi
    fi
  done
  printf '%-4s %-12s 누락 또는 실행 실패\n' "$level" "$label"
  if [ "$level" = FAIL ]; then bad=1; fi
}
config() {
  if [ ! -r "$HOME/$2" ]; then
    printf 'FAIL ~/%s 누락 또는 읽기 불가\n' "$2"; bad=1
  elif cmp -s "$1" "$HOME/$2"; then printf 'OK   ~/%s\n' "$2"
  else printf 'DIFF ~/%s 저장소와 다름\n' "$2"; fi
}
for name in zsh starship dok3ax jq python3 curl unzip; do
  if [ "$name" = unzip ]; then
    if unzip -v >/dev/null 2>&1; then unzip -v | sed -n '1s/^/OK   /p'; else echo 'FAIL unzip'; bad=1; fi
  else tool FAIL "$name" "$name"; fi
done
for name in eza zoxide fzf rg atuin mise; do tool INFO "$name" "$name"; done
tool INFO fd fd fdfind
tool INFO bat bat batcat
os=linux
if [ "$(uname -s)" = Darwin ]; then os=macos; tool FAIL brew brew; fi
config "zsh/zshrc.$os" .zshrc
config starship/starship.toml .config/starship.toml
config eza/theme.yml .config/eza/theme.yml
config zsh/rc.d/tools.zsh .config/dotfiles/zsh/tools.zsh
config dok3ax/bin/dok3ax .local/share/dotfiles/bin/dok3ax
config claude/statusline-command.sh .claude/statusline-command.sh
# Codex의 공유 설정에서는 관리 대상 항목만 비교한다.
if [ -d "$HOME/.codex" ] || command -v codex >/dev/null; then
  for part in status-line hooks; do
    if python3 "codex/$part.py" status 2>/dev/null; then
      echo "OK   Codex $part"
    else
      echo "FAIL Codex $part 누락, 불일치 또는 읽기 실패"
      bad=1
    fi
  done
  config codex/cost-hook.py .codex/cost-hook.py
fi
exit "$bad"
