#!/usr/bin/env bash
# macOS와 Linux의 기본 패키지와 zsh 플러그인 설치.

install_base_packages() {
  local pkg
  if [ "$OS" = "Darwin" ]; then
    for pkg in starship eza bat zoxide fzf fd ripgrep jq zsh-autosuggestions zsh-syntax-highlighting; do
      brew list "$pkg" >/dev/null 2>&1 || { info "brew install $pkg"; brew install "$pkg"; record brew-installed.txt "$pkg"; }
    done
  else
    # 이전 실행이 배치한 사용자 바이너리도 로그인 셸에 의존하지 않고 찾는다.
    export PATH="$PATH:$HOME/.local/bin"
    # Linux (RHEL/Rocky/Debian 계열 공통)
    command -v zsh >/dev/null || {
      info "zsh 설치"
      if command -v dnf >/dev/null; then sudo dnf install -y zsh
      elif command -v apt-get >/dev/null; then sudo apt-get install -y zsh
      else echo "지원하지 않는 패키지 매니저 — zsh 수동 설치 필요"; exit 1; fi
      record pkg-installed.txt zsh
    }
    command -v starship >/dev/null || {
      info "starship 설치 (공식 스크립트 → /usr/local/bin, sudo 불가 시 ~/.local/bin)"
      if sudo -n true 2>/dev/null; then
        curl -sS https://starship.rs/install.sh | sh -s -- -y
        record bin-installed.txt /usr/local/bin/starship
      else
        mkdir -p "$HOME/.local/bin"
        curl -sS https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"
        record bin-installed.txt "$HOME/.local/bin/starship"
      fi
    }
    # sudo 없이 쓸 수 있는 폴백: GitHub 태그 tarball(버전 고정)을 ~/.local/share/zsh/plugins/<name> 에 푼다.
    # 두 저장소 모두 GitHub Release 가 없어 releases/latest 로 최신 태그를 알 수 없으므로 태그를 고정한다.
    PLUGIN_DIR="$HOME/.local/share/zsh/plugins"
    install_plugin_tarball() {   # install_plugin_tarball <이름> <태그>
      local name="$1" tag="$2" tmp src
      # 설치 스크립트가 만들지 않은 같은 이름의 경로가 있으면 그 안에 풀거나 기록하지 않는다 (purge 가 지우게 되므로)
      if [ -e "$PLUGIN_DIR/$name" ] || [ -L "$PLUGIN_DIR/$name" ]; then
        info "경고: $PLUGIN_DIR/$name 이 이미 있음 (구조가 다름) — $name 설치 건너뜀"
        return 0
      fi
      tmp="$(mktemp -d)"
      if curl -fsSL -o "$tmp/src.tar.gz" "https://github.com/zsh-users/$name/archive/refs/tags/$tag.tar.gz" \
         && tar -xzf "$tmp/src.tar.gz" -C "$tmp" \
         && src="$(find "$tmp" -mindepth 2 -maxdepth 2 -type f -name "$name.zsh" | head -n1)" && [ -n "$src" ]; then
        mkdir -p "$PLUGIN_DIR"
        mv "$(dirname "$src")" "$PLUGIN_DIR/$name"
        record plugin-installed.txt "$PLUGIN_DIR/$name"
        info "$name $tag 설치 → ~/.local/share/zsh/plugins (sudo 없이)"
      else
        info "경고: $name 설치 실패 — 패키지(sudo)·tarball 모두 불가"
      fi
      rm -rf "$tmp"
    }
    # 파일 경로는 배포판마다 다르므로 패키지 DB로 확인한다. 기존 패키지는 manifest에 넣지 않는다.
    # 패키지 설치는 sudo 를 비밀번호 없이 쓸 수 있을 때만 시도한다 (프롬프트로 무인 설치가 멈추지 않게).
    # 도중에 sudo 자격 캐시가 만료돼도 프롬프트가 뜨지 않도록 각 호출에도 -n 을 붙인다.
    if sudo -n true 2>/dev/null; then can_sudo=1; else can_sudo=0; fi
    for spec in zsh-autosuggestions:v0.7.1 zsh-syntax-highlighting:0.8.0; do
      pkg="${spec%%:*}"
      if command -v dnf >/dev/null; then
        rpm -q "$pkg" >/dev/null 2>&1 && continue
      elif command -v apt-get >/dev/null; then
        [ "$(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null)" = 'installed' ] && continue
      fi
      [ -f "$PLUGIN_DIR/$pkg/$pkg.zsh" ] && continue   # 이전 실행에서 tarball 로 설치함
      if [ "$can_sudo" = 1 ]; then
        if command -v dnf >/dev/null; then
          rpm -q epel-release >/dev/null 2>&1 \
            || { sudo -n dnf install -y epel-release && record pkg-installed.txt epel-release; } || true
          sudo -n dnf install -y "$pkg" && { record pkg-installed.txt "$pkg"; continue; }
        else
          sudo -n apt-get install -y "$pkg" && { record pkg-installed.txt "$pkg"; continue; }
        fi
        info "경고: $pkg 패키지 설치 실패 — tarball 로 대신 설치"
      fi
      install_plugin_tarball "$pkg" "${spec#*:}"
    done
    # jq — statusline 런타임 전용. sudo 가 없으면 설치를 건너뛰고 경고만 (셸 환경 자체는 jq 없이도 동작)
    command -v jq >/dev/null || {
      if command -v dnf >/dev/null; then pm=dnf; else pm=apt-get; fi
      if ! sudo -n true 2>/dev/null; then
        info "경고: jq 없음 + sudo 불가 — Claude statusline 은 jq 설치 전까지 동작하지 않음 (dnf/apt install jq)"
      elif info "jq 설치" && sudo -n "$pm" install -y jq; then
        record pkg-installed.txt jq
      else
        info "경고: jq 설치 실패 — Claude statusline 은 jq 설치 전까지 동작하지 않음 ($pm install jq)"
      fi
    }
    # zoxide / fzf / eza — 배포판 저장소에 없거나 낡은 경우가 많아 GitHub 릴리스 바이너리를 ~/.local/bin 에 둔다 (sudo 불필요)
    latest_tag() { curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$1/releases/latest" | sed 's#.*/tag/##'; }
    install_release_bin() {   # install_release_bin <명령> <tar.gz URL>
      local name="$1" url="$2" tmp src
      tmp="$(mktemp -d)"
      if curl -fsSL -o "$tmp/pkg.tar.gz" "$url" && tar -xzf "$tmp/pkg.tar.gz" -C "$tmp" \
         && src="$(find "$tmp" -type f -name "$name" | head -n1)" && [ -n "$src" ]; then
        mkdir -p "$HOME/.local/bin"
        install -m 755 "$src" "$HOME/.local/bin/$name"
        record bin-installed.txt "$HOME/.local/bin/$name"
        info "$name 설치 → ~/.local/bin"
      else
        info "경고: $name 설치 실패 ($url)"
      fi
      rm -rf "$tmp"
    }
    case "$(uname -m)" in
      x86_64|amd64)  arch_rust=x86_64;  arch_go=amd64; eza_libc=musl ;;
      aarch64|arm64) arch_rust=aarch64; arch_go=arm64; eza_libc=gnu ;;   # eza 는 aarch64 musl 빌드가 없다
      *)             arch_rust="" ;;
    esac
    if [ -z "$arch_rust" ]; then
      info "경고: $(uname -m) 용 zoxide/fzf/eza 바이너리 없음 — 건너뜀"
    else
      command -v zoxide >/dev/null || {
        if tag="$(latest_tag ajeetdsouza/zoxide)" && [ -n "$tag" ]; then
          install_release_bin zoxide "https://github.com/ajeetdsouza/zoxide/releases/download/$tag/zoxide-${tag#v}-$arch_rust-unknown-linux-musl.tar.gz"
        else info "경고: zoxide 최신 버전 확인 실패 — 건너뜀"; fi
      }
      command -v fzf >/dev/null || {
        if tag="$(latest_tag junegunn/fzf)" && [ -n "$tag" ]; then
          install_release_bin fzf "https://github.com/junegunn/fzf/releases/download/$tag/fzf-${tag#v}-linux_$arch_go.tar.gz"
        else info "경고: fzf 최신 버전 확인 실패 — 건너뜀"; fi
      }
      command -v eza >/dev/null || \
        install_release_bin eza "https://github.com/eza-community/eza/releases/latest/download/eza_$arch_rust-unknown-linux-$eza_libc.tar.gz"
    fi
    for pkg in rg fd bat; do
      install_linux_cli "$pkg" || info "경고: $pkg 설치 실패 — 사용 가능한 기본 도구로 계속한다."
    done
  fi
}

install_linux_cli() {
  local name="$1" arch mise_arch
  command -v "$name" >/dev/null && return 0
  # Debian/Ubuntu 는 네이티브 패키지의 실행 파일 이름을 바꾼다.
  case "$name" in
    fd) command -v fdfind >/dev/null && return 0 ;;
    bat) command -v batcat >/dev/null && return 0 ;;
  esac
  case "$(uname -m)" in
    x86_64|amd64) arch=x86_64; mise_arch=x64 ;;
    aarch64|arm64) arch=aarch64; mise_arch=arm64 ;;
    *) return 1 ;;
  esac
  case "$name" in
    rg) install_verified_release_bin BurntSushi/ripgrep "ripgrep-{tag}-$arch-unknown-linux-musl.tar.gz" rg ;;
    fd|bat) install_verified_release_bin "sharkdp/$name" "$name-{tag}-$arch-unknown-linux-musl.tar.gz" "$name" ;;
    atuin) install_verified_release_bin atuinsh/atuin "atuin-$arch-unknown-linux-musl.tar.gz" atuin ;;
    mise) install_verified_release_bin jdx/mise "mise-{tag}-linux-$mise_arch-musl.tar.gz" mise ;;
    *) return 1 ;;
  esac
}

install_optional_cli() {
  local name="$1"
  command -v "$name" >/dev/null && return 0
  if [ "$OS" != Darwin ]; then
    install_linux_cli "$name"
  elif brew list "$name" >/dev/null 2>&1; then
    # 이미 설치됐지만 PATH 에 없다면 재설치하지 않는다.
    return 0
  else
    brew install "$name" && record brew-installed.txt "$name"
  fi
}
