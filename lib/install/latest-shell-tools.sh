#!/usr/bin/env bash
# install.sh 에서 읽는다. 온라인 안정판 조회와 수동 동의 후 설치를 맡는다.

resolve_starship_release_web() {
  local target="$1" eff tag name url sha
  eff="$(release_curl --max-time 8 -o /dev/null -w '%{url_effective}' https://github.com/starship/starship/releases/latest)" || return 1
  if [[ "$eff" =~ ^https://github\.com/starship/starship/releases/tag/(v[0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
    tag="${BASH_REMATCH[1]}"
  else
    return 1
  fi
  if [ -z "$target" ]; then
    printf '%s - -\n' "${tag#v}"
  else
    name="starship-${target}.tar.gz"
    url="https://github.com/starship/starship/releases/download/${tag}/${name}"
    sha="$(release_curl --max-time 8 "${url}.sha256" | tr -d '[:space:]')" || return 1
    [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || return 1
    printf '%s %s %s\n' "${tag#v}" "$url" "$sha"
  fi
}

resolve_starship_release() {
  local target="" starship
  if [ "$OS" != Darwin ]; then
    case "$(uname -m)" in
      x86_64|amd64) target=x86_64-unknown-linux-musl ;;
      aarch64|arm64) target=aarch64-unknown-linux-musl ;;
      armv7l) target=arm-unknown-linux-musleabihf ;;
      i?86) target=i686-unknown-linux-musl ;;
      riscv64) target=riscv64gc-unknown-linux-musl ;;
      *) return 1 ;;
    esac
  fi
  starship="$(github_api_curl --max-time 8 https://api.github.com/repos/starship/starship/releases/latest |
    python3 -c '
import json, re, sys

release = json.load(sys.stdin)
tag = release["tag_name"]
if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
    raise ValueError("not a stable version")
if not sys.argv[1]:
    print(tag[1:], "-", "-")
else:
    name = "starship-" + sys.argv[1] + ".tar.gz"
    asset = next(asset for asset in release["assets"] if asset["name"] == name)
    digest = asset["digest"]
    if not re.fullmatch(r"sha256:[0-9a-f]{64}", digest):
        raise ValueError("no verified digest")
    print(tag[1:], f"https://github.com/starship/starship/releases/download/{tag}/{name}", digest[7:])
' "$target" 2>/dev/null)" || starship="$(resolve_starship_release_web "$target")" || return 1
  read -r STARSHIP_VERSION STARSHIP_URL STARSHIP_SHA <<< "$starship"
}

resolve_latest_shell_tools() {
  local zsh upstream
  resolve_starship_release || return 1
  upstream="$(release_curl --max-time 8 https://zsh.sourceforge.io/Arc/source.html |
    python3 -c '
import re, sys

match = re.search(r"/projects/zsh/files/zsh/([0-9]+\.[0-9]+(?:\.[0-9]+)?)/zsh-\1\.tar\.xz/download", sys.stdin.read())
if not match:
    raise ValueError("zsh release link not found")
print(match[1])
' 2>/dev/null)" || return 1
  zsh="$(release_curl --max-time 8 https://formulae.brew.sh/api/formula/zsh.json |
    python3 -c '
import json, re, sys

formula = json.load(sys.stdin)
version = formula["versions"]["stable"]
source = formula["urls"]["stable"]
if version != sys.argv[1]:
    raise ValueError("release and checksum metadata disagree")
url = f"https://downloads.sourceforge.net/project/zsh/zsh/{version}/zsh-{version}.tar.xz"
if source["url"] != url or not re.fullmatch(r"[0-9a-f]{64}", source["checksum"]):
    raise ValueError("unexpected source archive metadata")
print(version, url, source["checksum"])
' "$upstream" 2>/dev/null)" || return 1
  read -r ZSH_VERSION_LATEST ZSH_URL ZSH_SHA <<< "$zsh"
}

shell_tool_version() {
  local output name version
  output="$("$1" --version)" || return 1
  read -r name version _ <<< "$output"
  printf '%s\n' "$version"
}

install_latest_brew_shell_tools() {
  local name prefix
  brew update || return 1
  local -x HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK=1
  local -x HOMEBREW_NO_INSTALL_CLEANUP=1
  for name in starship zsh; do
    if brew list "$name" >/dev/null 2>&1; then
      brew upgrade "$name" || return 1
    else
      brew install "$name" || return 1
      record brew-installed.txt "$name" || return 1
    fi
  done
  prefix="$(brew --prefix)" || return 1
  [ "$(shell_tool_version "$prefix/bin/starship")" = "$STARSHIP_VERSION" ] &&
    [ "$(shell_tool_version "$prefix/bin/zsh")" = "$ZSH_VERSION_LATEST" ] || return 1
  export PATH="$prefix/bin:$PATH"
}

linux_shell_build_ready() {
  command -v cc >/dev/null && command -v make >/dev/null &&
    command -v tar >/dev/null && command -v xz >/dev/null &&
    printf '#include <ncurses.h>\n#include <pcre2.h>\n' |
      cc -E -DPCRE2_CODE_UNIT_WIDTH=8 -x c - >/dev/null 2>&1
}

linux_build_package_installed() {
  if [ "$1" = dnf ]; then
    rpm -q "$2" >/dev/null 2>&1
  else
    [ "$(dpkg-query -W -f='${db:Status-Status}' "$2" 2>/dev/null)" = installed ]
  fi
}

prepare_linux_shell_build() {
  local package manager
  local -a packages missing=()
  linux_shell_build_ready && return 0
  if command -v dnf >/dev/null; then
    manager=dnf
    packages=(gcc make ncurses-devel pcre2-devel tar xz coreutils)
  else
    manager=apt-get
    packages=(build-essential libncurses-dev libpcre2-dev tar xz-utils coreutils)
  fi
  for package in "${packages[@]}"; do
    linux_build_package_installed "$manager" "$package" && continue
    missing+=("$package")
  done
  if [ "${#missing[@]}" -gt 0 ] && sudo -n true 2>/dev/null; then
    info "zsh 빌드 의존성 설치 ($manager): ${missing[*]}"
    sudo -n "$manager" install -y "${missing[@]}" || info "경고: zsh 빌드 의존성 설치 중 오류가 발생했다."
    for package in "${missing[@]}"; do
      linux_build_package_installed "$manager" "$package" || continue
      record pkg-installed.txt "$package" || return 1
    done
  fi
  linux_shell_build_ready && return 0
  info "최신 zsh 빌드에 필요한 패키지: ${packages[*]}"
  return 1
}

build_latest_linux_shell_tools() (
  local root="$1" bundle="$2" tmp src
  tmp="$(mktemp -d "$root/.build.XXXXXX")" || return 1
  trap 'rm -rf "$tmp"' EXIT
  src="$tmp/zsh-$ZSH_VERSION_LATEST"
  download_verified_archive "$STARSHIP_URL" "$STARSHIP_SHA" "$tmp/starship.tar.gz" &&
    download_verified_archive "$ZSH_URL" "$ZSH_SHA" "$tmp/zsh.tar.xz" &&
    tar -xzf "$tmp/starship.tar.gz" -C "$tmp" starship &&
    tar -xJf "$tmp/zsh.tar.xz" -C "$tmp" &&
    (
      cd "$src" &&
        ./configure --prefix="$bundle" &&
        make -j2 &&
        make DESTDIR="$tmp/stage" install
    ) >"$tmp/build.log" 2>&1 || {
    if [ -s "$tmp/build.log" ]; then tail -n 20 "$tmp/build.log" >&2; fi
    return 1
  }
  install -m 755 "$tmp/starship" "$tmp/stage$bundle/bin/starship" &&
    [ "$(shell_tool_version "$tmp/stage$bundle/bin/starship")" = "$STARSHIP_VERSION" ] &&
    [ "$(shell_tool_version "$tmp/stage$bundle/bin/zsh")" = "$ZSH_VERSION_LATEST" ] || return 1
  # 같은 버전을 동시에 설치해도 완성된 디렉터리 안에 두 번째 사본을 넣지 않는다.
  python3 - "$tmp/stage$bundle" "$bundle" <<'PY'
import errno
import os
import sys

try:
    os.rename(*sys.argv[1:])
except OSError as exc:
    if exc.errno not in (errno.EEXIST, errno.ENOTEMPTY):
        raise
PY
)

install_latest_linux_shell_tools() {
  local root="$HOME/.local/share/dotfiles/shell-tools" bundle
  if [ "$(shell_tool_version starship 2>/dev/null)" = "$STARSHIP_VERSION" ] &&
    [ "$(shell_tool_version zsh 2>/dev/null)" = "$ZSH_VERSION_LATEST" ]; then
    return 0
  fi
  if [ -e "$root" ] || [ -L "$root" ]; then
    [ ! -L "$root" ] && [ -f "$root/.dotfiles-managed" ] && [ ! -L "$root/.dotfiles-managed" ] || return 1
  else
    mkdir -p "$(dirname "$root")" && mkdir "$root" && touch "$root/.dotfiles-managed" || return 1
  fi
  bundle="$root/starship-$STARSHIP_VERSION-zsh-$ZSH_VERSION_LATEST"
  if [ ! -e "$bundle" ] && [ ! -L "$bundle" ]; then
    prepare_linux_shell_build || return 1
    info "최신 Linux 셸 도구 설치: Starship 다운로드, zsh 소스 빌드"
    build_latest_linux_shell_tools "$root" "$bundle" || return 1
  fi
  [ -d "$bundle" ] && [ ! -L "$bundle" ] &&
    [ "$(shell_tool_version "$bundle/bin/starship")" = "$STARSHIP_VERSION" ] &&
    [ "$(shell_tool_version "$bundle/bin/zsh")" = "$ZSH_VERSION_LATEST" ] &&
    "$bundle/bin/zsh" -fc 'zmodload zsh/parameter' || return 1
  python3 - "$root" "$bundle" <<'PY' || return 1
import os
import sys
import tempfile
from pathlib import Path

root, bundle = map(Path, sys.argv[1:])
with tempfile.TemporaryDirectory(dir=root) as tmp:
    link = Path(tmp) / "current"
    link.symlink_to(bundle.name)
    os.replace(link, root / "current")
PY
  export PATH="$root/current/bin:$PATH"
}
