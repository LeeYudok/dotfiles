#!/usr/bin/env bash
# 릴리스 메타데이터와 배포 파일을 HTTPS로 가져와 SHA-256을 검증한다.

release_curl() {
  curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 4 --retry 2 --retry-delay 2 --retry-connrefused "$@"
}

github_api_curl() {
  # 토큰이 있으면 표준입력(--config -)으로만 넘겨 프로세스 인자 노출을 피한다.
  if [[ "${GITHUB_TOKEN:-}" =~ ^[A-Za-z0-9_-]+$ ]]; then
    printf 'header = "Authorization: Bearer %s"\n' "$GITHUB_TOKEN" | release_curl --config - "$@"
  else
    release_curl "$@"
  fi
}

download_verified_archive() {
  release_curl --max-time 180 -o "$3" "$1" || return 1
  python3 - "$2" "$3" <<'PY'
import hashlib
import sys

digest = hashlib.sha256()
with open(sys.argv[2], "rb") as archive:
    for block in iter(lambda: archive.read(1024 * 1024), b""):
        digest.update(block)
if digest.hexdigest() != sys.argv[1]:
    sys.exit("릴리스 SHA-256 불일치")
PY
}

install_verified_release_bin() (
  local repo="$1" asset_pattern="$2" name="$3" metadata url checksum tmp target
  target="$HOME/.local/bin/$name"
  if [ -e "$target" ] || [ -L "$target" ]; then
    [ -x "$target" ] && [ -f "$target" ]
    return
  fi
  metadata="$(github_api_curl --max-time 12 "https://api.github.com/repos/$repo/releases/latest" |
    python3 -c '
import json
import re
import sys

release = json.load(sys.stdin)
repo, pattern = sys.argv[1:]
tag = release["tag_name"]
if not re.fullmatch(r"v?[0-9]+(?:\.[0-9]+)+", tag):
    sys.exit("안정판 태그를 해석할 수 없다")
name = pattern.replace("{tag}", tag)
asset = next((item for item in release["assets"] if item["name"] == name), {})
digest = asset.get("digest") or ""
url = f"https://github.com/{repo}/releases/download/{tag}/{name}"
if asset.get("browser_download_url") != url or not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
    sys.exit("릴리스 바이너리 또는 체크섬을 찾을 수 없다")
print(url, digest[7:])
' "$repo" "$asset_pattern")" || return 1
  read -r url checksum <<< "$metadata"
  tmp="$(mktemp -d)" || return 1
  trap 'rm -rf "$tmp"' EXIT
  download_verified_archive "$url" "$checksum" "$tmp/release.tar.gz" || return 1
  mkdir -p "$(dirname "$target")" || return 1
  python3 - "$tmp/release.tar.gz" "$target" <<'PY' || return 1
import os
import shutil
import sys
import tarfile
import tempfile
from pathlib import Path, PurePosixPath

target = Path(sys.argv[2])
with tarfile.open(sys.argv[1], "r:gz") as archive:
    matches = [item for item in archive if item.isfile() and PurePosixPath(item.name).name == target.name]
    if len(matches) != 1:
        sys.exit("압축 파일에서 실행 파일을 한 개로 특정할 수 없다")
    with tempfile.NamedTemporaryFile(dir=target.parent) as staged, archive.extractfile(matches[0]) as source:
        shutil.copyfileobj(source, staged)
        staged.flush()
        os.fchmod(staged.fileno(), 0o755)
        os.link(staged.name, target)
PY
  record bin-installed.txt "$target" || return 1
  info "$name 설치 → ~/.local/bin"
)
