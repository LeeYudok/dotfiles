#!/usr/bin/env bash
# 온라인 Linux에서 현재 커밋과 의존성을 묶는다. 반입지에서는 신뢰한 SHA-256을 먼저 확인한다.
set -euo pipefail
die() { echo "$*" >&2; exit 1; }
[[ $(uname -s) == Linux ]] || die 'Linux에서 실행하세요.'
source /etc/os-release
platform="$ID-${VERSION_ID:?}-$(uname -m)"
OS=Linux
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
repo="$tmp/offline"
packages=(zsh jq curl unzip python3 git)
if command -v dnf >/dev/null; then
  pm=dnf
  # 최소 이미지의 curl-minimal과 전체 curl은 서로 충돌한다.
  if rpm -q curl-minimal >/dev/null; then packages[2]=curl-minimal; fi
  if rpm -q libcurl-minimal >/dev/null; then packages+=(libcurl-minimal); fi
else
  pm=apt
  command -v apt-get >/dev/null || die 'apt 또는 dnf가 필요합니다.'
  packages+=(zsh-autosuggestions zsh-syntax-highlighting ripgrep fd-find bat fzf)
fi
case ${1:-} in
  build)
    [[ $# == 2 && ! -e $2 ]] || die 'build <새 번들.tar.gz>'
    out=$(realpath -m "$2")
    source "$root/lib/install/releases.sh"
    source "$root/lib/install/latest-shell-tools.sh"
    resolve_starship_release
    download_verified_archive "$STARSHIP_URL" "$STARSHIP_SHA" "$tmp/starship.tar.gz"
    mkdir -p "$repo/pkgs"
    tar -xzf "$tmp/starship.tar.gz" -C "$repo" starship
    rm "$tmp/starship.tar.gz"
    "$repo/starship" --version
    git -C "$root" archive HEAD | tar -x -C "$tmp"
    echo "$platform-$pm" > "$repo/platform"
    printf '%s\n' "${packages[@]}" > "$repo/packages"
    cd "$repo/pkgs"
    if [[ $pm == apt ]]; then
      mkdir partial
      touch "$tmp/empty"
      apt-get -o Dir::State::status="$tmp/empty" -o Dir::Cache::archives="$PWD" \
        -o Debug::NoLocking=1 --download-only --no-install-recommends -y install "${packages[@]}"
      rm "$tmp/empty"
      apt-ftparchive packages . > Packages
      test -s Packages
    else
      dnf download --setopt=install_weak_deps=False --resolve --alldeps "${packages[@]}"
      createrepo_c .
    fi
    tar -czf "$tmp.tar.gz" -C "$tmp" .
    mv -n "$tmp.tar.gz" "$out"
    sha256sum "$out"
    ;;
  verify|install)
    [[ $# == 3 && $3 =~ ^[0-9a-f]{64}$ ]] || die 'verify 또는 install <번들.tar.gz> <SHA-256>'
    archive=$(realpath "$2")
    [[ $(sha256sum < "$archive") == "$3  -" ]] || die '번들 SHA-256 불일치'
    tar -xzf "$archive" -C "$tmp"
    [[ $(cat "$repo/platform") == "$platform-$pm" ]] || die '배포판, 버전 또는 CPU가 다릅니다.'
    mapfile -t packages < "$repo/packages"
    "$repo/starship" --version
    [[ $1 == install ]] || exit 0
    admin=()
    if (( EUID != 0 )); then sudo -n true || die '패키지 설치에 sudo -n 권한이 필요합니다.'; admin=(sudo -n); fi
    if [[ $pm == apt ]]; then
      mkdir -p "$repo/lists/partial"
      echo "deb [trusted=yes] file:$repo/pkgs ./" > "$repo/local.list"
      apt=(apt-get -o Dir::Etc::sourcelist="$repo/local.list" -o Dir::Etc::sourceparts=-
           -o Dir::State::lists="$repo/lists" -o Dir::Cache::pkgcache= -o Dir::Cache::srcpkgcache=)
      "${admin[@]}" "${apt[@]}" update
      "${admin[@]}" "${apt[@]}" --no-install-recommends --no-remove --no-upgrade -y install "${packages[@]}"
    else
      missing=()
      for pkg in "${packages[@]}"; do
        rpm -q "$pkg" >/dev/null || missing+=("$pkg")
      done
      if (( ${#missing[@]} )); then
        "${admin[@]}" dnf --disablerepo='*' --repofrompath="bundle,file://$repo/pkgs" \
          --enablerepo=bundle --setopt=bundle.gpgcheck=1 --setopt=install_weak_deps=False install -y "${missing[@]}"
      fi
    fi
    bash "$tmp/install.sh" --offline-config
    ;;
  *) die '사용법: linux-bundle.sh build <파일> | verify|install <파일> <SHA-256>' ;;
esac
