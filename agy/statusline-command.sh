#!/bin/bash
# Antigravity CLI (agy) statusLine script — 네온 모델 배지를 포함한 TrueColor 두 줄 구성
# stdin 으로 상태 JSON 을 받아 두 줄을 출력한다.
#
#   1행: ╭─ 경로  워크트리  │ @브랜치 *변경수 +앞섬 -뒤처짐 │  모델  > 생각중 │ ━━━━────── 42% (입력/창, 출력)
#   2행: ╰─ Gemini 5시간 15% (1시간00분) · 주간 90% (1일1시간) │ 외부 … │ $비용 │ 작업 N · 에이전트 N │ 샌드박스 │ 호스트 · vX.Y.Z
#
# 색 기준: Tokyo Night / Catppuccin 계열 24-bit TrueColor (초록 여유 → 앰버 주의 → 코랄 위험).
# 글자 겹침을 유발하는 특수 기호(↻, ◆, ✦, ⛨ 등)를 배제하고 안전한 1칸 문자만 사용한다.
# 렌더 빈도가 높으므로 jq 는 한 번만 호출하고, 어떤 입력에서도 exit 0 으로 끝난다.

export LC_NUMERIC=C   # printf '%.0f' 가 소수점을 '.' 으로 읽도록 (UTF-8 브랜치명은 건드리지 않는다)

input=$(cat)

# --- palette (24-bit TrueColor, Tokyo Night / Catppuccin Mocha hybrid) ---
RESET=$'\033[0m'
FG_CHROME=$'\033[38;2;86;95;137m'       # 구분자·트리·리셋 시각 (#565f89)
FG_BAR_EMPTY=$'\033[38;2;65;72;104m'    # 프로그레스바 빈 구간 (#414868)
FG_LABEL=$'\033[38;2;154;165;206m'      # 보조 라벨 (#9aa5ce)
FG_PATH=$'\033[1;38;2;122;162;247m'     # 작업 디렉터리 (#7aa2f7)
FG_WT=$'\033[38;2;187;154;247m'         # [wt] 워크트리 배지 (#bb9af7)
FG_GIT_CLEAN=$'\033[38;2;158;206;106m'  # Git clean (#9ece6a)
FG_GIT_DIRTY=$'\033[38;2;224;175;104m'  # Git dirty (#e0af68)
FG_SYNC=$'\033[38;2;125;207;255m'       # ↑ahead ↓behind (#7dcfff)
# 모델명만 반전하며 지정하지 않았거나 지원하지 않는 색상은 네온 그린으로 표시한다.
case ${AGY_MODEL_NEON:-lime} in
  yellow) BG_MODEL=$'\033[48;2;204;255;0m';  FG_MODEL=$'\033[1;38;2;15;20;0m' ;;
  cyan)   BG_MODEL=$'\033[48;2;0;255;225m';  FG_MODEL=$'\033[1;38;2;0;25;25m' ;;
  pink)   BG_MODEL=$'\033[48;2;255;46;151m'; FG_MODEL=$'\033[1;38;2;255;255;255m' ;;
  *)      BG_MODEL=$'\033[48;2;57;255;20m';  FG_MODEL=$'\033[1;38;2;10;20;10m' ;;
esac
FG_STATE=$'\033[38;2;255;158;100m'      # ▸ 에이전트 상태 (#ff9e64)
FG_GEM=$'\033[1;38;2;122;162;247m'      # Gemini 한도 배지 (#7aa2f7)
FG_TP=$'\033[1;38;2;187;154;247m'       # 3P 한도 배지 (#bb9af7)
FG_OK=$'\033[38;2;158;206;106m'         # 여유 (#9ece6a)
FG_WARN=$'\033[38;2;224;175;104m'       # 주의 (#e0af68)
FG_CRIT=$'\033[1;38;2;247;118;142m'     # 위험 (#f7768e)
FG_COST=$'\033[38;2;224;175;104m'       # 비용 (#e0af68)
FG_WORK=$'\033[38;2;115;218;202m'       # 작업/에이전트 (#73daca)
BG_CHIP=$'\033[48;2;36;40;59m'          # 보조 칩 배경 (#24283b)

SEP="${FG_CHROME} │ ${RESET}"
DOT="${FG_CHROME} · ${RESET}"

# --- 한 번의 jq 호출로 전부 읽기 (구분자 US 0x1f, 끝 센티널 END 로 빈 필드 밀림 방지) ---
IFS=$'\x1f' read -r cwd model state vcs_type branch dirty \
  used_pct in_tok out_tok win_size cost \
  g5 g5_reset gw gw_reset p5 p5_reset pw pw_reset \
  tasks artifacts subagents sandbox sandbox_net vim_mode version sentinel <<EOF
$(printf '%s' "$input" | jq -r '
  def s: if . == null then "" else tostring end;
  def n: if type == "number" then tostring else "" end;
  def used: if type == "number" then ((100 - . * 100) | if . < 0 then 0 elif . > 100 then 100 else . end | tostring) else "" end;
  def q($k): (.quota // {})[$k] // {};
  [ ((.workspace.current_dir // .cwd) | s),
    ((.model | if type == "object" then (.display_name // .id) else . end) | s),
    (.agent_state | s),
    (.vcs.type | s),
    (.vcs.branch | s),
    (if .vcs.dirty == true then "1" else "" end),
    (.context_window.used_percentage | n),
    (.context_window.total_input_tokens | n),
    (.context_window.total_output_tokens | n),
    (.context_window.context_window_size | n),
    (.cost | if type == "number" then tostring elif type == "object" then (.total_cost_usd | n) else "" end),
    (q("gemini-5h").remaining_fraction | used),
    (q("gemini-5h").reset_in_seconds | n),
    (q("gemini-weekly").remaining_fraction | used),
    (q("gemini-weekly").reset_in_seconds | n),
    (q("3p-5h").remaining_fraction | used),
    (q("3p-5h").reset_in_seconds | n),
    (q("3p-weekly").remaining_fraction | used),
    (q("3p-weekly").reset_in_seconds | n),
    (.task_count | n),
    (.artifact_count | n),
    (if (.subagents | type) == "array" then (.subagents | length | tostring) else "" end),
    (if .sandbox.enabled == true then "1" else "" end),
    (if .sandbox.allow_network == true then "1" else "" end),
    (.vim.mode | s),
    (.version | s),
    "END" ] | join("\u001f")' 2>/dev/null)
EOF

# --- 헬퍼 ---
int() { [ -n "$1" ] && printf '%.0f' "$1" 2>/dev/null; }
fmt_tok() {                                    # 토큰 수 → 1M / 1.5M / 88k / 512
  local n t
  [ -n "$1" ] || return
  n=$(int "$1"); [ -n "$n" ] || return
  if [ "$n" -ge 1000000 ]; then
    t=$(( n * 10 / 1000000 ))
    if [ $(( t % 10 )) -eq 0 ]; then printf '%dM' $(( t / 10 )); else printf '%d.%dM' $(( t / 10 )) $(( t % 10 )); fi
  elif [ "$n" -ge 1000 ]; then printf '%dk' $(( n / 1000 ))
  else printf '%d' "$n"; fi
}
left() {                                       # 초 → 2일3시간 / 1시간02분 / 12분 / 34초
  local s
  [ -n "$1" ] || return
  s=$(int "$1"); [ -n "$s" ] || return
  if   [ "$s" -ge 86400 ]; then printf '%d일%d시간' $(( s / 86400 )) $(( s % 86400 / 3600 ))
  elif [ "$s" -ge 3600 ];  then printf '%d시간%02d분' $(( s / 3600 )) $(( s % 3600 / 60 ))
  elif [ "$s" -ge 60 ];    then printf '%d분' $(( s / 60 ))
  else printf '%d초' "$s"; fi
}
ko_state() {
  shopt -s nocasematch  # 명령 치환 안에서만 적용한다(macOS Bash 3.2 호환).
  case "$1" in
    thinking)           printf '생각중' ;;
    planning)           printf '계획중' ;;
    working|busy)       printf '작업중' ;;
    running|executing)  printf '실행중' ;;
    responding|writing) printf '응답중' ;;
    waiting|paused)     printf '대기중' ;;
    tool_use|calling_tool|tool) printf '도구실행' ;;
    *)                  printf '%s' "$1" ;;
  esac
}
ko_vim() {
  shopt -s nocasematch  # 명령 치환 안에서만 적용한다(macOS Bash 3.2 호환).
  case "$1" in
    NORMAL)  printf '일반' ;;
    INSERT)  printf '입력' ;;
    VISUAL)  printf '비주얼' ;;
    REPLACE) printf '교체' ;;
    COMMAND) printf '명령' ;;
    *)       printf '%s' "$1" ;;
  esac
}
nz() { [ -n "$1" ] && [ "$(int "$1")" != 0 ]; }

# ── 1행 ─────────────────────────────────────────────────────

# --- 경로 (+ 워크트리 배지) ---
dir_name=$(basename "$cwd" 2>/dev/null)
[ -z "$dir_name" ] && dir_name="?"
path_part="${FG_PATH}${dir_name}${RESET}"
[ -n "$cwd" ] && [ -f "$cwd/.git" ] && path_part="${path_part} ${BG_CHIP}${FG_WT} 워크트리 ${RESET}"

# --- git: 브랜치 · 변경 수 · ahead/behind (git 실패 시 payload 값 사용) ---
git_part=""
ahead=""; behind=""; dirty_cnt=""
if [ -n "$cwd" ] && git_out=$(git -C "$cwd" --no-optional-locks status --porcelain=v1 -b 2>/dev/null); then
  head=${git_out%%$'\n'*}
  head=${head#\#\# }
  if [[ "$head" =~ \[(.*)\]$ ]]; then
    sync=${BASH_REMATCH[1]}
    [[ "$sync" =~ ahead\ ([0-9]+) ]] && ahead=${BASH_REMATCH[1]}
    [[ "$sync" =~ behind\ ([0-9]+) ]] && behind=${BASH_REMATCH[1]}
  fi
  case "$head" in
    "No commits yet on "*) branch=${head#No commits yet on } ;;
    "Initial commit on "*) branch=${head#Initial commit on } ;;
    "HEAD (no branch)"*)   branch=$(git -C "$cwd" --no-optional-locks rev-parse --short HEAD 2>/dev/null) ;;
    *) branch=${head%% \[*}; branch=${branch%%...*} ;;
  esac
  dirty_cnt=$(printf '%s\n' "$git_out" | sed 1d | grep -c .)
  [ "${dirty_cnt:-0}" -gt 0 ] && dirty=1 || dirty=""
fi
if [ -n "$branch" ]; then
  if [ -n "$dirty" ]; then
    git_part="${FG_GIT_DIRTY}@${branch} *${dirty_cnt:+$dirty_cnt}${RESET}"
  else
    git_part="${FG_GIT_CLEAN}@${branch}${RESET}"
  fi
  [ -n "$ahead" ]  && git_part="${git_part} ${FG_SYNC}+${ahead}${RESET}"
  [ -n "$behind" ] && git_part="${git_part} ${FG_SYNC}-${behind}${RESET}"
fi

# --- 모델 필 배지 + 에이전트 상태 (idle 은 생략) ---
model_part=""
if [ -n "$model" ]; then
  model_part="${BG_MODEL}${FG_MODEL} ${model} ${RESET}"
  [ -n "$state" ] && [ "$state" != "idle" ] && model_part="${model_part} ${FG_STATE}> $(ko_state "$state")${RESET}"
fi

# --- 컨텍스트 게이지: 10칸 슬림 라인 바 + 사용률 + (입력/창 ↑출력) ---
ctx_part=""
used_int=$(int "$used_pct")
if [ -n "$used_int" ]; then
  [ "$used_int" -gt 100 ] && used_int=100
  [ "$used_int" -lt 0 ] && used_int=0
  if   [ "$used_int" -ge 75 ]; then ctx_color="$FG_CRIT"
  elif [ "$used_int" -ge 50 ]; then ctx_color="$FG_WARN"
  else ctx_color="$FG_OK"; fi
  bar_width=10
  filled=$(( (used_int * bar_width + 50) / 100 ))
  empty=$(( bar_width - filled ))
  bar_filled=""
  bar_empty=""
  for ((i=0; i<filled; i++)); do bar_filled="${bar_filled}━"; done
  for ((i=0; i<empty; i++)); do bar_empty="${bar_empty}─"; done
  ctx_part="${ctx_color}${bar_filled}${FG_BAR_EMPTY}${bar_empty} ${ctx_color}${used_int}%${RESET}"
  in_s=$(fmt_tok "$in_tok"); win_s=$(fmt_tok "$win_size"); out_s=$(fmt_tok "$out_tok")
  if [ -n "$in_s" ] && [ -n "$win_s" ]; then
    detail="${in_s}/${win_s}"
    [ -n "$out_s" ] && detail="${detail}, 출력 ${out_s}"
    ctx_part="${ctx_part} ${FG_CHROME}(${RESET}${FG_LABEL}${detail}${RESET}${FG_CHROME})${RESET}"
  fi
fi

# ── 2행 ─────────────────────────────────────────────────────

# --- 사용 한도: 배지 5h 사용률 ↻리셋 · 7d … (60% 주의·80% 위험) ---
quota() {      # quota <배지색> <라벨> <5h 사용률> <5h 리셋초> <주간 사용률> <주간 리셋초>
  local out="" seg r u color pair name
  for pair in "5시간:$3:$4" "주간:$5:$6"; do
    IFS=: read -r name u r <<<"$pair"
    [ -n "$u" ] || continue
    u=$(int "$u"); [ -n "$u" ] || continue
    if [ "$u" -ge 80 ]; then color="$FG_CRIT"; elif [ "$u" -ge 60 ]; then color="$FG_WARN"; else color="$FG_OK"; fi
    seg="${FG_LABEL}${name}${RESET} ${color}${u}%${RESET}"
    r=$(left "$r"); [ -n "$r" ] && seg="${seg} ${FG_CHROME}(${r})${RESET}"
    [ -n "$out" ] && out="${out}${DOT}${seg}" || out="$seg"
  done
  [ -n "$out" ] && printf '%s' "${1}${2}${RESET} ${out}"
}
gem_part=$(quota "$FG_GEM" "Gemini" "$g5" "$g5_reset" "$gw" "$gw_reset")
tp_part=$(quota "$FG_TP" "외부" "$p5" "$p5_reset" "$pw" "$pw_reset")

# --- 세션 비용 ---
cost_part=""
if [ -n "$cost" ] && awk -v c="$cost" 'BEGIN{exit !(c>0)}' 2>/dev/null; then
  if awk -v c="$cost" 'BEGIN{exit !(c<0.01)}' 2>/dev/null; then
    cost_part="${FG_COST}\$$(printf '%.3f' "$cost")${RESET}"
  else
    cost_part="${FG_COST}\$$(printf '%.2f' "$cost")${RESET}"
  fi
fi

# --- 작업·서브에이전트·산출물 (0 이면 생략) ---
work_part=""
for pair in "작업:$tasks" "에이전트:$subagents" "산출물:$artifacts"; do
  name=${pair%%:*}; v=${pair#*:}
  nz "$v" || continue
  [ -n "$work_part" ] && work_part="${work_part}${DOT}"
  work_part="${work_part}${FG_WORK}${name} $(int "$v")${RESET}"
done

# --- 샌드박스 · vim ---
sandbox_part=""
if [ -n "$sandbox" ]; then
  sandbox_part="${FG_OK}샌드박스${RESET}"
  [ -n "$sandbox_net" ] && sandbox_part="${sandbox_part}${FG_LABEL}+네트워크${RESET}"
fi
vim_part=""
[ -n "$vim_mode" ] && vim_part="${BG_CHIP}${FG_WARN} VIM:$(ko_vim "$vim_mode") ${RESET}"

# --- 호스트 · 버전 ---
host_name=$(hostname -s 2>/dev/null || uname -n 2>/dev/null); host_name=${host_name%%.*}
tail_part=""
[ -n "$host_name" ] && tail_part="${FG_LABEL}${host_name}${RESET}"
if [ -n "$version" ]; then
  [ -n "$tail_part" ] && tail_part="${tail_part}${DOT}"
  tail_part="${tail_part}${FG_LABEL}v${version}${RESET}"
fi

# 각 행은 값이 있는 구간만 " │ " 로 잇는다
join_segs() {
  local out="" seg
  for seg in "$@"; do
    [ -n "$seg" ] || continue
    [ -n "$out" ] && out="${out}${SEP}${seg}" || out="$seg"
  done
  printf '%s' "$out"
}
line1=$(join_segs "$path_part" "$git_part" "$model_part" "$ctx_part")
line2=$(join_segs "$gem_part" "$tp_part" "$cost_part" "$work_part" "$sandbox_part" "$vim_part" "$tail_part")

if [ -n "$line2" ]; then
  printf '%s%s\n' "${FG_CHROME}╭─ ${RESET}" "$line1"
  printf '%s%s\n' "${FG_CHROME}╰─ ${RESET}" "$line2"
else
  printf '%s\n' "$line1"
fi
exit 0
