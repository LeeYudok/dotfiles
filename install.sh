#!/usr/bin/env bash
# dotfiles install — zsh + starship 표준 셸 환경 부트스트랩
#
# 사용법:
#   git clone https://github.com/LeeYudok/dotfiles.git && cd dotfiles && ./install.sh
#   ./install.sh --latest-shell-tools      # 비대화형 실행에서도 Starship·zsh 최신판 설치
#   ./install.sh --no-latest-shell-tools   # 최신판 조회·질문 생략
#   ./install.sh --with-atuin --with-mise   # 선택 도구 설치 (각각 지정 가능)
#
#   ./install.sh --offline-config   # 반입 패키지 설치 후 네트워크 없이 설정만 배치
# 동작 (섹션 번호 = 아래 주석 번호 = README 단계 표):
#   0.   의존성·설정 사전 검사 — 누락·잘못된 설정은 홈 변경 전에 종료. Claude JSON은 객체만 허용. Git Bash/MSYS/Cygwin 미지원
#   1.   zsh / starship / 플러그인 / jq 설치 (없을 때만; macOS 는 eza·bat·zoxide 포함)
#        온라인 대화형 실행에서는 Starship·zsh 최신판 설치 여부를 묻는다. macOS 는 Homebrew,
#        Linux 는 검증한 Starship 바이너리와 zsh 소스 빌드를 사용자 홈에 설치한다.
#        Linux 는 zoxide·fzf·eza 를 GitHub 릴리스에서 ~/.local/bin 에 설치 (sudo 불필요)
#        ripgrep(rg), fd, bat 은 공통 도구다. Atuin·mise 는 플래그를 지정할 때만 설치한다.
#        Linux 플러그인은 패키지별로 설치 여부를 확인해 새로 설치한 것만 기록.
#        sudo 를 비밀번호 없이 쓸 수 없거나 패키지 설치에 실패하면 GitHub 태그 tarball 을 ~/.local/share/zsh/plugins 에 설치
#   2.   starship.toml 배치 (~/.config/starship.toml) + eza 아이콘 테마 배치 (~/.config/eza/theme.yml)
#   2.5. Nerd Fonts 설치 (JetBrainsMono, D2Coding; 마커 파일로 재설치 방지)
#        WSL 에서는 건너뛰고 안내만 — 글리프는 Windows 쪽 터미널이 그리므로 폰트도 Windows 에 설치해야 한다
#   3.   OS 에 맞는 zshrc 배치 (~/.zshrc). 머신별 alias/함수는 ~/.zshrc.local (미추적, 이 스크립트가 만들지 않음)
#        공통·선택 도구의 초기화 파일은 ~/.config/dotfiles/zsh/ 에 배치한다.
#   3.5. dok3ax 에이전트 선택기와 yolo 래퍼 배치 (~/.local/share/dotfiles/bin/claude·agy) — `--yolo` 를 `--dangerously-skip-permissions` 로 바꿔 실행.
#        PATH 에 있는 명령만. zshrc 가 이 디렉터리를 PATH 맨 앞에 둔다
#   4.   Claude Code statusline 스크립트 배치 (~/.claude/statusline-command.sh)
#        + settings.json 의 statusLine 키만 merge (python3, 원자적 쓰기)
#   5.   Codex CLI status line — ~/.codex/config.toml 의 [tui] status_line 키만 merge (codex/status-line.py)
#        + 비용 훅 배치 (~/.codex/cost-hook.py) 와 ~/.codex/hooks.json Stop 항목 하나만 merge (codex/hooks.py)
#        Codex 를 쓰는 머신(codex 명령 또는 ~/.codex 존재)에서만. 없으면 건너뜀
#   6.   Antigravity CLI(agy) statusline 스크립트 배치 (~/.gemini/antigravity-cli/statusline-command.sh)
#        + settings.json 의 statusLine 키만 merge (agy/settings.py). agy 명령 또는 ~/.gemini/antigravity-cli 가 있을 때만
#   6.5. 에이전트 스킬 — LeeYudok/skills 를 ~/.local/share/skills 에 clone(있으면 pull --ff-only) 후
#        scripts/install-skills.sh --with-agent 실행. Claude Code·Codex·agy·Pi·Hermes·OpenCode 가 같은 스킬을 읽는다
#        DOTFILES_SKILLS_DIR(위치) · DOTFILES_SKILLS_PERSONAL=1(--personal) · DOTFILES_SKIP_SKILLS=1(건너뜀)
#        실패해도 나머지 설치는 계속한다. git 이 없으면 건너뜀
#   7.   기본 셸이 zsh 가 아니면 chsh 안내
#
# 런타임 의존성: curl, unzip, python3 (0 단계에서 검사). macOS는 Homebrew, Linux는 rpm 또는 dpkg-query도 필요.
#   jq 는 statusline 스크립트(Claude·Antigravity) 런타임 전용 — 1 단계에서 brew/dnf/apt 로 자동 설치 (sudo 불가 시 경고만).
# 멱등(idempotent): 재실행해도 안전하다. 배치 대상은 내용이 다를 때만 .bak 백업 후 덮어쓴다.
#
# 되돌리기: ./uninstall.sh — 최초 실행 시 ~/.config/dotfiles/backup/ 에 보관한 원본과 manifest 를 기준으로 복원한다.
#   - <name>.orig     : 덮어쓰기 전 원본 (최초 1회만 기록, 이후 실행은 갱신하지 않음)
#   - <name>.absent   : 원래 그 파일이 없었다는 표시
#   - brew-installed.txt / pkg-installed.txt / bin-installed.txt / plugin-installed.txt : 이 스크립트가 새로 설치한 것만 기록
#   - settings.json.orig : settings.json 설치 전 전체 내용 (없었으면 settings.json.absent)
#   - codex-config.toml.orig : ~/.codex/config.toml 설치 전 전체 내용 (없었으면 codex-config.toml.absent)
#   - codex-hooks.json.absent / .present : ~/.codex/hooks.json 설치 전 유무 (다른 도구와 공유하는 파일이라 내용은 기록하지 않음)
#   - agy-settings.json.orig : ~/.gemini/antigravity-cli/settings.json 설치 전 전체 내용 (없었으면 agy-settings.json.absent)
#   - skills-cloned.txt : 6.5 단계가 새로 clone 한 skills 폴더 (uninstall 이 이 폴더만 지운다)

set -euo pipefail
cd "$(dirname "$0")"

OS="$(uname -s)"
info() { printf '\033[1;34m[install]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[install] 오류:\033[0m %s\n' "$*" >&2; exit 1; }

offline=0
latest_mode=ask
with_atuin=0
with_mise=0
for arg in "$@"; do
  case "$arg" in
    --latest-shell-tools|--no-latest-shell-tools)
      [ "$latest_mode" = ask ] || die "최신판 설치 옵션은 하나만 지정하라."
      if [ "$arg" = --latest-shell-tools ]; then latest_mode=yes; else latest_mode=no; fi ;;
    --offline-config) offline=1 ;;
    --with-atuin) with_atuin=1 ;;
    --with-mise) with_mise=1 ;;
    -h|--help) sed -n '4,10p' "$0"; exit 0 ;;
    *) die "알 수 없는 옵션: $arg (./install.sh --help)" ;;
  esac
done

# ── 0. 의존성 사전 검사 (홈 파일 변경 전) ────────────────────
# 여기서 실패하면 ~/.config/dotfiles/backup 을 포함해 아무것도 만들거나 바꾸지 않는다.
case "$OS" in
  MINGW*|MSYS*|CYGWIN*)
    die "Git Bash/MSYS/Cygwin 은 지원하지 않음 (zsh·패키지 매니저 없음) — WSL2 를 설치(wsl --install)하고 그 안에서 실행. WSL2 를 쓸 수 없는 폐쇄망은 windows\\install-git.cmd 로 Git Bash 환경만 구성 (홈 파일은 변경하지 않았음)" ;;
esac
if [ "$offline" = 1 ]; then
  [ "$OS" = Linux ] && [ "$latest_mode" != yes ] && [ "$with_atuin$with_mise" = 00 ] || die "오프라인 설정은 Linux 기본 설치에서만 지원한다."
  latest_mode=no
  DOTFILES_SKIP_SKILLS=1
  export PATH="$HOME/.local/bin:$PATH"
  if ! command -v starship >/dev/null; then
    [ -x offline/starship ] && offline/starship --version >/dev/null || die "반입 Starship 누락 또는 실행 불가"
  fi
  for cmd in zsh jq; do command -v "$cmd" >/dev/null || die "반입 패키지 누락: $cmd"; done
fi
missing=()
for cmd in curl unzip python3; do command -v "$cmd" >/dev/null || missing+=("$cmd"); done
if [ "$OS" = "Darwin" ]; then
  command -v brew >/dev/null || missing+=("brew (https://brew.sh)")
else
  if command -v dnf >/dev/null; then
    command -v rpm >/dev/null || missing+=("rpm")
  elif command -v apt-get >/dev/null; then
    command -v dpkg-query >/dev/null || missing+=("dpkg-query")
  else
    missing+=("dnf 또는 apt-get")
  fi
fi
if [ "${#missing[@]}" -gt 0 ]; then
  die "필수 명령 누락: ${missing[*]} — 설치 후 다시 실행 (홈 파일은 변경하지 않았음)"
fi
# settings.json이 깨진 JSON이거나 최상위 객체가 아니면 4 단계에서 실패하므로 시작 전에 막는다
if [ -f "$HOME/.claude/settings.json" ]; then
  python3 -c 'import json,sys; sys.exit(0 if isinstance(json.load(open(sys.argv[1])), dict) else 1)' "$HOME/.claude/settings.json" 2>/dev/null \
    || die "$HOME/.claude/settings.json 이 올바른 JSON 객체가 아님 — 수동으로 고친 뒤 다시 실행 (홈 파일은 변경하지 않았음)"
fi
# ~/.codex/config.toml 이 깨진 TOML 이거나 [tui] 표기가 아니면 5 단계에서 손댈 수 없으므로 시작 전에 막는다
if [ -f "$HOME/.codex/config.toml" ]; then
  python3 codex/status-line.py check || die "$HOME/.codex/config.toml 을 편집할 수 없음 — 수동으로 고친 뒤 다시 실행 (홈 파일은 변경하지 않았음)"
fi
if [ -f "$HOME/.codex/hooks.json" ]; then
  python3 codex/hooks.py check || die "$HOME/.codex/hooks.json 을 편집할 수 없음 — 수동으로 고친 뒤 다시 실행 (홈 파일은 변경하지 않았음)"
fi
if [ -f "$HOME/.gemini/antigravity-cli/settings.json" ]; then
  python3 agy/settings.py check || die "$HOME/.gemini/antigravity-cli/settings.json 을 편집할 수 없음 — 수동으로 고친 뒤 다시 실행 (홈 파일은 변경하지 않았음)"
fi

# WSL 여부 — 커널 버전 문자열에 microsoft 가 들어 있다. DOTFILES_PROC_VERSION 은 시험용(다른 파일을 읽게 한다)
is_wsl() {
  local f="${DOTFILES_PROC_VERSION:-/proc/version}"
  [ "$OS" != "Darwin" ] && [ -r "$f" ] && grep -qi microsoft "$f"
}

# 최신판 조회에 성공한 대화형 실행만 묻는다. 자동 실행은 명시적으로 동의한 경우에만 조회한다.
source lib/install/releases.sh
source lib/install/latest-shell-tools.sh
source lib/install/packages.sh
latest_selected=0
install_failed=0
if [ "$latest_mode" = yes ] || { [ "$latest_mode" = ask ] && [ -t 0 ] && [ -t 2 ]; }; then
  if resolve_latest_shell_tools; then
    if [ "$latest_mode" = yes ]; then
      latest_selected=1
    else
      printf 'Starship %s, zsh %s 최신 안정판으로 설치할까요? [y/N] ' "$STARSHIP_VERSION" "$ZSH_VERSION_LATEST" >&2
      answer=""
      read -r answer || true
      case "$answer" in [yY]|[yY][eE][sS]|예) latest_selected=1 ;; esac
    fi
  elif [ "$latest_mode" = yes ]; then
    die "최신판을 확인할 수 없다. 네트워크와 지원 아키텍처를 확인하라."
  else
    info "최신판 조회 불가 — 기본 설치 경로를 사용한다."
  fi
fi

BACKUP_DIR="$HOME/.config/dotfiles/backup"
# 이전 버전이 쓰던 ~/.dotfiles-backup 이 남아 있으면 새 위치로 옮긴다 (설치 전 원본 기록을 잃지 않도록)
if [ -d "$HOME/.dotfiles-backup" ] && [ ! -e "$BACKUP_DIR" ]; then
  mkdir -p "$(dirname "$BACKUP_DIR")" && mv "$HOME/.dotfiles-backup" "$BACKUP_DIR"
  info "~/.dotfiles-backup → $BACKUP_DIR 이동"
fi
mkdir -p "$BACKUP_DIR"

# 최초 실행 시에만 원본 상태를 기록 (있으면 .orig 로 복사, 없으면 .absent 마커)
preserve_original() {   # preserve_original <대상 경로> <기록 이름>
  local target="$1" name="$2"
  [ -e "$BACKUP_DIR/$name.orig" ] || [ -e "$BACKUP_DIR/$name.absent" ] && return 0
  if [ -f "$target" ]; then cp "$target" "$BACKUP_DIR/$name.orig"; else touch "$BACKUP_DIR/$name.absent"; fi
}

# 파일 배치: 원본 기록 → 내용 다르면 .bak 1세대 백업 → 복사
deploy_file() {         # deploy_file <원본(레포)> <대상(홈)> <기록 이름>
  local src="$1" dst="$2" name="$3"
  mkdir -p "$(dirname "$dst")"
  preserve_original "$dst" "$name"
  if [ -f "$dst" ] && ! cmp -s "$src" "$dst"; then
    cp "$dst" "$dst.bak"
    info "기존 $(basename "$dst") → .bak 백업"
  fi
  cp "$src" "$dst"
}

# manifest 에 한 줄 추가 (중복 없이)
record() {              # record <manifest 파일명> <값>
  grep -qxF -- "$2" "$BACKUP_DIR/$1" 2>/dev/null || printf '%s\n' "$2" >> "$BACKUP_DIR/$1"
}

# ── 1. 패키지 설치 ──────────────────────────────────────────
if [ "$latest_selected" = 1 ]; then
  if { [ "$OS" = Darwin ] && install_latest_brew_shell_tools; } ||
     { [ "$OS" != Darwin ] && install_latest_linux_shell_tools; }; then
    info "최신 안정판 확인: Starship $STARSHIP_VERSION · zsh $ZSH_VERSION_LATEST"
  else
    info "경고: 최신판 설치를 완료하지 못했다. 사용 가능한 도구로 기본 설치를 계속한다." >&2
    install_failed=1
  fi
fi
if [ "$OS" != Darwin ] && [ -x "$HOME/.local/share/dotfiles/shell-tools/current/bin/zsh" ]; then
  export PATH="$HOME/.local/share/dotfiles/shell-tools/current/bin:$PATH"
fi
if [ "$offline" = 0 ]; then
  install_base_packages
elif ! command -v starship >/dev/null; then
  deploy_file offline/starship "$HOME/.local/share/dotfiles/bin/starship" offline-starship
  chmod +x "$HOME/.local/share/dotfiles/bin/starship"
fi
for extra in mise atuin; do
  case "$extra" in
    atuin) [ "$with_atuin" = 1 ] || continue ;;
    mise) [ "$with_mise" = 1 ] || continue ;;
  esac
  if ! install_optional_cli "$extra"; then
    info "경고: $extra 선택 설치를 완료하지 못했다." >&2
    install_failed=1
    if [ "$extra" = atuin ]; then with_atuin=0; else with_mise=0; fi
  fi
done

# ── 2. starship.toml · eza theme.yml ───────────────────────
deploy_file starship/starship.toml "$HOME/.config/starship.toml" starship.toml
# eza 기본 아이콘 중 Nerd Font v3 전용 코드를 v2·v3 공통 글리프로 덮어쓴다 (eza 가 없어도 배치 — 나중에 설치해도 적용)
deploy_file eza/theme.yml "$HOME/.config/eza/theme.yml" eza-theme.yml
info "starship.toml · eza theme.yml 배치 완료"

# ── 2.5. Nerd Fonts (JetBrainsMono, D2Coding) ──────────────
if [ "$OS" = "Darwin" ]; then FONT_DIR="$HOME/Library/Fonts"; else FONT_DIR="$HOME/.local/share/fonts"; fi
install_nerd_font() {
  local name="$1"
  local marker="$FONT_DIR/.nerd-font-${name}-installed"
  if [ -f "$marker" ]; then
    return
  fi
  info "Nerd Font 설치: $name"
  local tmp; tmp="$(mktemp -d)"
  # 폰트는 부가 요소 — 다운로드/압축해제 실패 시 경고만 남기고 다음 단계로 진행 (마커 미생성 → 재실행 시 재시도).
  # trap RETURN 은 함수 밖으로 새어 이후 모든 함수 리턴에 발화하므로 쓰지 않고, 정리는 단일 지점에서 한 번만.
  # 설치한 파일명을 manifest(.nerd-font-<name>-files.txt) 에 남겨 uninstall.sh 가 정확히 그 파일만 지운다.
  local ok=1
  { curl -fsSL -o "$tmp/$name.zip" "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$name.zip" \
      && unzip -oq "$tmp/$name.zip" -d "$tmp/$name" \
      && find "$tmp/$name" \( -iname "*.ttf" -o -iname "*.otf" \) -exec basename {} \; > "$FONT_DIR/.nerd-font-${name}-files.txt" \
      && find "$tmp/$name" \( -iname "*.ttf" -o -iname "*.otf" \) -exec cp {} "$FONT_DIR/" \; \
      && touch "$marker"; } || ok=0
  rm -rf "$tmp"
  [ "$ok" = 1 ] || info "경고: Nerd Font $name 다운로드/압축해제 실패 — 건너뜀 (네트워크·GitHub 릴리스 확인 후 재실행)"
}
if [ "$offline" = 1 ]; then
  info "오프라인 설정 — 글꼴은 터미널 PC에서 fonts/ 안내에 따라 설치"
elif is_wsl; then
  # 글리프를 그리는 것은 Windows 쪽 터미널이다. WSL 안에 설치해도 효과가 없고, Windows 사용자 프로필은 $HOME 밖이라 자동 설치하지 않는다.
  info "WSL 감지 — Nerd Font 설치 건너뜀. Windows 에 JetBrainsMono Nerd Font(또는 D2Coding Nerd Font)를 설치하고 터미널 프로필의 글꼴로 지정 (README 'Windows (WSL2)' 절)"
else
  mkdir -p "$FONT_DIR"
  for font in JetBrainsMono D2Coding; do
    install_nerd_font "$font"
  done
  if [ "$OS" = "Darwin" ]; then
    info "Nerd Font 설치 완료 (Font Book 자동 등록)"
  else
    command -v fc-cache >/dev/null && fc-cache -f "$FONT_DIR" >/dev/null
    info "Nerd Font 설치 완료 (fc-cache 반영)"
  fi
fi

# ── 3. zshrc ───────────────────────────────────────────────
if [ "$OS" = "Darwin" ]; then SRC=zsh/zshrc.macos; else SRC=zsh/zshrc.linux; fi
deploy_file "$SRC" "$HOME/.zshrc" zshrc
zsh_config_dir="$HOME/.config/dotfiles/zsh"
deploy_file zsh/rc.d/tools.zsh "$zsh_config_dir/tools.zsh" zsh-tools.zsh
if [ "$with_atuin" = 1 ]; then
  deploy_file zsh/rc.d/atuin.zsh "$zsh_config_dir/atuin.zsh" zsh-atuin.zsh
fi
if [ "$with_mise" = 1 ]; then
  deploy_file zsh/rc.d/mise.zsh "$zsh_config_dir/mise.zsh" zsh-mise.zsh
fi
info ".zshrc 배치 완료 ($SRC)"
[ -f "$HOME/.zshrc.local" ] || info "참고: 머신별 alias/함수는 ~/.zshrc.local 에 (템플릿: zsh/zshrc.local.example). 없으면 건너뜀"

# ── 3.5. yolo 래퍼 (claude·agy) ────────────────────────────
# `--yolo` 를 `--dangerously-skip-permissions` 로 바꿔 실제 CLI 를 실행하는 파일 (#109). zshrc 가 YOLO_BIN 을 PATH 맨 앞에 둔다.
# 셸 함수와 달리 비대화형 셸·bash·스크립트에서도 동작한다. 지금 PATH 에 있는 명령만 배치한다 —
# 없는 명령의 래퍼를 두면 `command -v` 가 설치된 것으로 잘못 판단한다(6 단계의 agy 판단 포함).
YOLO_BIN="$HOME/.local/share/dotfiles/bin"
path_without() {        # path_without <디렉터리> — PATH 에서 그 디렉터리를 뺀 값
  local out="" d IFS=:
  for d in $PATH; do [ "$d" = "$1" ] || out="${out:+$out:}$d"; done
  printf '%s' "$out"
}
deploy_file dok3ax/bin/dok3ax "$YOLO_BIN/dok3ax" dok3ax
chmod +x "$YOLO_BIN/dok3ax"
for name in claude agy; do
  if [ -e "$YOLO_BIN/$name" ] || (PATH="$(path_without "$YOLO_BIN")"; command -v "$name" >/dev/null); then
    deploy_file yolo/wrapper.sh "$YOLO_BIN/$name" "yolo-$name"
    chmod +x "$YOLO_BIN/$name"
    info "yolo 래퍼 배치: $name --yolo → --dangerously-skip-permissions"
  fi
done

# ── 4. Claude Code statusline ──────────────────────────────
# 스크립트 복사 + settings.json 에 statusLine 키만 merge (다른 키는 건드리지 않음)
deploy_file claude/statusline-command.sh "$HOME/.claude/statusline-command.sh" statusline-command.sh
chmod +x "$HOME/.claude/statusline-command.sh"
command -v jq >/dev/null || info "경고: statusline 스크립트는 jq 필요 — 설치 권장 (brew/dnf/apt install jq)"
python3 - <<'PYEOF'
import json, os, sys, tempfile
home = os.path.expanduser("~")
p = os.path.join(home, ".claude", "settings.json")
backup = os.path.join(home, ".config", "dotfiles", "backup")

def atomic_write_json(path, obj):
    """같은 디렉터리의 임시 파일에 쓰고 os.replace 로 교체 — 중단돼도 원본은 온전. 기존 mode 보존."""
    d = os.path.dirname(path)
    os.makedirs(d, exist_ok=True)
    mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else 0o600
    fd, tmp = tempfile.mkstemp(prefix=".settings.", suffix=".tmp", dir=d)
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(obj, f, ensure_ascii=False, indent=2); f.write("\n")
            f.flush(); os.fsync(f.fileno())
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try: os.unlink(tmp)
        except OSError: pass
        raise

d = {}
existed = os.path.exists(p)
if existed:
    try:
        with open(p) as f:
            d = json.load(f)
    except ValueError as e:
        print(f"[install] 오류: {p} 이 올바른 JSON 이 아님 ({e}) — 원본을 건드리지 않고 중단", file=sys.stderr)
        sys.exit(1)
    if not isinstance(d, dict):
        print(f"[install] 오류: {p} 최상위가 객체가 아님 — 원본을 건드리지 않고 중단", file=sys.stderr)
        sys.exit(1)
# 최초 1회: settings.json 자체 유무와 이전 내용을 기록 (uninstall 복원용)
if not os.path.exists(os.path.join(backup, "settings.json.orig")) and not os.path.exists(os.path.join(backup, "settings.json.absent")):
    if existed:
        atomic_write_json(os.path.join(backup, "settings.json.orig"), d)
    else:
        open(os.path.join(backup, "settings.json.absent"), "w").close()
want = {"type": "command", "command": f"bash {home}/.claude/statusline-command.sh"}
if d.get("statusLine") != want:
    d["statusLine"] = want
    atomic_write_json(p, d)
    print("[install] settings.json statusLine 키 갱신")
else:
    print("[install] settings.json statusLine 이미 최신")
PYEOF
info "Claude statusline 배치 완료"

# ── 5. Codex CLI status line ───────────────────────────────
# Codex 는 외부 명령 status line 이 없어 스크립트 대신 config.toml 의 [tui] status_line 키만 merge (다른 키는 건드리지 않음)
# 내장 비용 항목(estimated-thread-cost)은 Enterprise 전용이라, API 환산 비용은 Stop 훅이 턴마다 한 줄로 보여준다
if command -v codex >/dev/null || [ -d "$HOME/.codex" ]; then
  python3 codex/status-line.py apply
  deploy_file codex/cost-hook.py "$HOME/.codex/cost-hook.py" codex-cost-hook.py
  python3 codex/hooks.py apply
  info "Codex status line 배치 완료"
fi

# ── 6. Antigravity CLI statusline ──────────────────────────
# Claude 와 같은 방식(외부 명령이 stdin JSON 을 받아 출력) — 스크립트 복사 + settings.json 의 statusLine 키만 merge
# Antigravity CLI 를 쓰는 머신에서만. 없으면 ~/.gemini 를 만들지 않고 건너뜀
if command -v agy >/dev/null || [ -d "$HOME/.gemini/antigravity-cli" ]; then
  deploy_file agy/statusline-command.sh "$HOME/.gemini/antigravity-cli/statusline-command.sh" agy-statusline-command.sh
  chmod +x "$HOME/.gemini/antigravity-cli/statusline-command.sh"
  python3 agy/settings.py apply
  command -v jq >/dev/null || info "경고: Antigravity statusline 스크립트는 jq 필요 — 설치 권장 (brew/dnf/apt install jq)"
  info "Antigravity CLI statusline 배치 완료"
fi

# ── 6.5. 에이전트 스킬 (LeeYudok/skills) ───────────────────
# 스킬 원본은 별도 리포다. 받아서 그 리포의 설치 스크립트로 각 런타임 스킬 경로에 심링크를 건다.
# 이미 다른 곳(예: agents-scaffold 사본)을 가리키는 링크가 있으면 install-skills.sh 가 덮어쓰지 않고
# conflict 로 알린다 — 그때는 안내대로 --force 로 다시 돌린다.
SKILLS_URL="https://github.com/LeeYudok/skills.git"
SKILLS_DIR="${DOTFILES_SKILLS_DIR:-$HOME/.local/share/skills}"
if [ "${DOTFILES_SKIP_SKILLS:-0}" = 1 ]; then
  info "에이전트 스킬 건너뜀 (DOTFILES_SKIP_SKILLS=1)"
elif ! command -v git >/dev/null; then
  info "경고: git 이 없어 에이전트 스킬 설치를 건너뜀"
else
  skills_ok=1
  if [ -d "$SKILLS_DIR/.git" ]; then
    git -C "$SKILLS_DIR" pull -q --ff-only || { info "경고: $SKILLS_DIR pull 실패 — 로컬 변경을 확인할 것"; }
  elif [ -e "$SKILLS_DIR" ]; then
    info "경고: $SKILLS_DIR 가 git 클론이 아니라 에이전트 스킬 설치를 건너뜀"
    skills_ok=0
  elif git clone -q --depth 1 "$SKILLS_URL" "$SKILLS_DIR"; then
    echo "$SKILLS_DIR" >> "$BACKUP_DIR/skills-cloned.txt"
  else
    info "경고: $SKILLS_URL clone 실패 — 네트워크 확인 후 다시 실행"
    skills_ok=0
  fi
  if [ "$skills_ok" = 1 ]; then
    skills_args=(--with-agent)
    [ "${DOTFILES_SKILLS_PERSONAL:-0}" = 1 ] && skills_args=(--personal --with-agent)
    if "$SKILLS_DIR/scripts/install-skills.sh" "${skills_args[@]}" >/dev/null; then
      info "에이전트 스킬 설치 완료 ($SKILLS_DIR)"
    else
      info "경고: 에이전트 스킬 설치에 충돌·실패가 있다 — '$SKILLS_DIR/scripts/install-skills.sh ${skills_args[*]}' 로 확인 (기존 링크 교체는 --force)"
    fi
  fi
fi

# ── 7. 기본 셸 ─────────────────────────────────────────────
ZSH_PATH="$(command -v zsh)"
if [ "$ZSH_PATH" = "$HOME/.local/share/dotfiles/shell-tools/current/bin/zsh" ]; then
  info "최신 zsh 시작: exec \"\$HOME/.local/share/dotfiles/shell-tools/current/bin/zsh\""
elif [ "${SHELL:-}" != "$ZSH_PATH" ]; then
  info "기본 셸이 zsh 가 아님 → 변경하려면: chsh -s $ZSH_PATH"
fi

info "완료. 새 셸을 열거나 'exec zsh' 로 적용."
exit "$install_failed"
