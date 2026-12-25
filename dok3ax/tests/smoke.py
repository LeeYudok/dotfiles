"""가상 터미널과 모의 CLI로 메뉴를 검증한다."""
import fcntl
import os
from pathlib import Path
import pty
import select
import struct
import subprocess
import tempfile
import termios
import time

ROOT = Path(__file__).resolve().parents[1]
STUB_VERSION = "9.8.7"
COMMANDS = [
    "codex --dangerously-bypass-approvals-and-sandbox",
    "opencode --auto", "pi --approve", "omp --auto-approve",
    "kilo --auto", "hermes --yolo",
    "claude --dangerously-skip-permissions",
    "agy --dangerously-skip-permissions",
    "codex-onprem --dangerously-bypass-approvals-and-sandbox",
    "ollama",
]
CASES = [(b"\033[B" * i + b"\r", command) for i, command in enumerate(COMMANDS)]
CASES += [(b"\033[A\r", "ollama"), (b"q", ""), (b"\033", "")]


def check(binary, env, keys, expected, cols, shown=(STUB_VERSION, "미등록"),
          args=(), ready="종료"):
    master, slave = pty.openpty()
    try:
        size = struct.pack("HHHH", 24, cols, 0, 0)
        fcntl.ioctl(slave, termios.TIOCSWINSZ, size)
        proc = subprocess.Popen([binary, *args], stdin=slave, stdout=slave,
                                stderr=slave, env=env)
        data = b""
        sent = False
        deadline = time.monotonic() + 5
        try:
            while time.monotonic() < deadline:
                if select.select([master], [], [], 0.1)[0]:
                    data += os.read(master, 8192)
                    ready_marks = [ready.encode(), *(t.encode() for t in shown)]
                    if not sent and all(t in data for t in ready_marks):
                        os.write(master, keys)
                        sent = True
                elif proc.poll() is not None:
                    break
            assert sent and proc.poll() == 0, data[-180:]
            assert ("v" + (ROOT / "VERSION").read_text().strip()).encode() in data
            assert data.split(b"\033[?1049l")[-1].strip() == expected.encode()
        finally:
            if proc.poll() is None:
                proc.kill()
            proc.wait()
    finally:
        os.close(master)
        os.close(slave)


with tempfile.TemporaryDirectory() as tmp:
    folder = Path(tmp) / "bin"
    folder.mkdir()
    for command in COMMANDS:
        stub = folder / command.split()[0]
        stub.write_text(
            '#!/bin/sh\n'
            f'[ "$1" = --version ] && {{ echo "${{0##*/}} v{STUB_VERSION}"; exit; }}\n'
            'env > "$HOME/launched.env"\n'
            'printf "%s %s\\n" "${0##*/}" "$*"\n')
        stub.chmod(0o755)
    env = dict(HOME=tmp, PREFIX=tmp, PATH=f"{folder}:/bin:/usr/bin",
               TERM="xterm-256color", DOK3AX_LOGO="text", LANG="en_US.UTF-8")
    binary = ROOT / "bin/dok3ax"
    for keys, command in CASES[:len(COMMANDS)]:
        check(binary, env, keys, command.split()[0], 80,
              (STUB_VERSION, "dok3ax", "기본 설정", "▀", "Claude Code", "Antigravity", "Codex On-prem", "Ollama"))
    for term, mark in [("kitty", "_Ga=T"), ("iTerm.app", "1337;File=")]:
        check(binary, dict(env, TERM_PROGRAM=term, DOK3AX_LOGO="auto"), b"q", "", 80, (STUB_VERSION, mark))
    assert subprocess.run([binary, "1"], env=env, capture_output=True).returncode == 2
    assert subprocess.run([binary, "--lang=fr"], env=env, capture_output=True).returncode == 2
    for keys, expected in CASES:
        check(binary, env, keys, expected, 80, args=["--yolo"])
    # 실행한 에이전트에 정보 전송 끄기 환경변수가 넘어간다.
    launched = (Path(tmp) / "launched.env").read_text().splitlines()
    for line in ("DO_NOT_TRACK=1", "KILO_TELEMETRY_LEVEL=off",
                 "PI_SKIP_VERSION_CHECK=1", "OPENCODE_DISABLE_AUTOUPDATE=1"):
        assert line in launched, line
    check(binary, env, b"y\r", COMMANDS[0], 40, (STUB_VERSION, "y YOLO OFF"), ready="Esc")
    check(binary, env, b"Y\r", "codex", 80, ("y YOLO ON",), ["--yolo"])
    check(binary, env, b"y\033[A\r", "ollama", 80)
    check(binary, env, b"\033[B\r", "opencode --auto", 80,
          (STUB_VERSION, "unlisted", "Choose agent", "Released"), ["--lang=en","--yolo"], "Quit")
    check(binary, env, b"q", "", 80, (STUB_VERSION, "에이전트 선택"), ["--lang=ko"])
    # 설치되지 않은 도구는 실행하지 않는다.
    (folder / "omp").unlink()
    check(binary, env, b"q", "", 80, (STUB_VERSION, "미등록", "없음"))
    print("OK")
