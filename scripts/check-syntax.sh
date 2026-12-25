#!/usr/bin/env bash
# bash·zsh는 파일마다 문법을 검사하고, Python은 컴파일로 확인한다.
# bash -n에 여러 경로를 넘기면 첫 파일만 검사하므로 각각 실행한다.
set -euo pipefail
cd "$(dirname "$0")/.."

for file in dok3ax/bin/dok3ax *.sh lib/install/*.sh scripts/*.sh claude/*.sh agy/*.sh yolo/*.sh gitbash/bashrc gitbash/bash_profile; do
  bash -n "$file"
done
for file in zsh/zshrc.* zsh/rc.d/*.zsh; do
  zsh -n "$file"
done
python3 -m py_compile dok3ax/tests/smoke.py codex/*.py agy/*.py
echo '문법 검사 통과'
