#!/usr/bin/env bash
# 실제 네트워크와 패키지 관리자 대신 가짜 릴리스·빌드 도구를 쓰는 설치 시험.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import errno
import hashlib
import io
import json
import os
from pathlib import Path
import pty
import select
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time

root = Path.cwd()
starship, zsh = "9.8.7", "5.99.2"
star_cmd = f"#!/bin/sh\nprintf 'starship {starship}\\n'\n"
zsh_cmd = f"#!/bin/sh\n[ \"$1\" != --version ] || printf 'zsh {zsh}\\n'\n"


def executable(path, contents):
    path.write_text(contents, encoding="utf-8")
    path.chmod(0o755)


class Fixture:
    def __init__(self, path, os_name="Darwin", online=True, bad_checksum=False):
        self.home = path / "home"
        self.bin = path / "bin"
        self.home.mkdir(parents=True)
        self.bin.mkdir()
        self.calls = path / "calls"
        fonts = self.home / "Library/Fonts"
        fonts.mkdir(parents=True)
        for name in ("JetBrainsMono", "D2Coding"):
            (fonts / f".nerd-font-{name}-installed").touch()
        proc = path / "proc-version"
        proc.write_text("Linux microsoft test\n")
        self.env = dict(os.environ, HOME=str(self.home), PATH=f"{self.bin}:{os.defpath}",
                        DOTFILES_SKIP_SKILLS="1", DOTFILES_PROC_VERSION=str(proc))
        self.env.update(FIXTURE=str(path), ONLINE=str(int(online)), OS_NAME=os_name)
        self.env.update(STAR_VERSION=starship, ZSH_RELEASE=zsh)
        releases = tuple(
            (f"{name}.tar.gz", f"release/bin/{name}", script)
            for name, script in (
                ("rg", "#!/bin/sh\nexit 0\n"),
                ("fd", "#!/bin/sh\nexit 0\n"),
                ("bat", "#!/bin/sh\nexit 0\n"),
                ("atuin", "#!/bin/sh\n[ \"$1\" = init ] && printf 'bindkey \"^R\" atuin-search\\n'\n"),
                ("mise", "#!/bin/sh\n[ \"$1\" = activate ] && printf 'export FIXTURE_MISE_ACTIVE=1\\n'\n"),
            )
        )
        for archive, name, script in (
            ("starship.tar.gz", "starship", star_cmd),
            ("zsh.tar.xz", f"zsh-{zsh}/configure", '#!/bin/sh\nprintf "%s" "${1#--prefix=}" > prefix\n'),
            *releases,
        ):
            target = path / archive
            with tarfile.open(target, "w:" + archive.rsplit(".", 1)[1]) as tar:
                data = script.encode()
                member = tarfile.TarInfo(name)
                member.mode, member.size = 0o755, len(data)
                tar.addfile(member, io.BytesIO(data))
            self.env["SHA_" + archive.split(".")[0].upper()] = hashlib.sha256(target.read_bytes()).hexdigest()
        if bad_checksum:
            self.env["SHA_STARSHIP"] = "0" * 64
        for tool in ("uname", "curl", "brew", "make", "sudo"):
            executable(self.bin / tool, f"#!{sys.executable}\n" + dispatch)
        for tool in ("apt-get", "dpkg-query", "cc", "jq", "zoxide", "fzf", "eza", "rg", "fdfind", "batcat"):
            executable(self.bin / tool, "#!/bin/sh\nprintf installed\n")
        for tool in ("python3", "xz"):
            (self.bin / tool).symlink_to(shutil.which(tool))
        sha256sum = shutil.which("sha256sum")
        if sha256sum:
            (self.bin / "sha256sum").symlink_to(sha256sum)
        else:
            executable(self.bin / "sha256sum", "#!/bin/sh\nexec shasum -a 256 \"$@\"\n")
        executable(self.bin / "starship", "#!/bin/sh\nprintf 'starship 1.0.0\\n'\n")
        executable(self.bin / "zsh", "#!/bin/sh\nprintf 'zsh 5.0\\n'\n")
        (path / "zsh-program").write_text(zsh_cmd)

    def run(self, args=(), answer=None, command="./install.sh", expected=0):
        if answer is None:
            proc = subprocess.run([command, *args], env=self.env, capture_output=True, text=True, timeout=30)
            output, status = proc.stdout + proc.stderr, proc.returncode
        else:
            master, slave = pty.openpty()
            with subprocess.Popen([command, *args], env=self.env, stdin=slave, stdout=slave, stderr=slave) as proc:
                os.close(slave)
                try:
                    os.write(master, answer.encode())
                    output = bytearray()
                    deadline = time.monotonic() + 30
                    while select.select([master], [], [], max(0, deadline - time.monotonic()))[0]:
                        try:
                            chunk = os.read(master, 4096)
                        except OSError as exc:
                            if exc.errno != errno.EIO:
                                raise
                            break
                        if not chunk:
                            break
                        output.extend(chunk)
                    status = proc.wait(timeout=2)
                finally:
                    os.close(master)
                    if proc.poll() is None:
                        proc.kill()
                output = output.decode()
        assert status == expected, output
        return output

    def log(self):
        return self.calls.read_text() if self.calls.exists() else ""


dispatch = '''
import json, os, shutil, sys
from pathlib import Path

tool = Path(sys.argv[0]).name
args = sys.argv[1:]
base = Path(os.environ["FIXTURE"])
version = os.environ["ZSH_RELEASE"]
star = os.environ["STAR_VERSION"]
if tool == "uname":
    print(os.environ["OS_NAME"] if args == ["-s"] else "x86_64")
elif tool == "sudo":
    sys.exit(1)
elif tool == "brew":
    with (base / "calls").open("a") as log:
        print("brew", *args, file=log)
    if args == ["--prefix"]:
        print(base)
    elif args[0] == "upgrade":
        binary = base / "bin" / args[1]
        binary.write_text(f"#!/bin/sh\\nprintf '{args[1]} {star if args[1] == 'starship' else version}\\\\n'\\n")
elif tool == "make":
    if args[-1] == "install":
        target = Path(args[0].split("=", 1)[1] + Path("prefix").read_text()) / "bin"
        target.mkdir(parents=True)
        shutil.copyfile(base / "zsh-program", target / "zsh")
        (target / "zsh").chmod(0o755)
elif tool == "curl":
    url = args[-1]
    with (base / "calls").open("a") as log:
        print("curl", url, file=log)
    if os.environ["ONLINE"] == "0":
        sys.exit(7)
    archive = f"https://downloads.sourceforge.net/project/zsh/zsh/{version}/zsh-{version}.tar.xz"
    if url.endswith("/starship/starship/releases/latest"):
        print(json.dumps({"tag_name": f"v{star}", "assets": [{"name": "starship-x86_64-unknown-linux-musl.tar.gz",
                          "digest": "sha256:" + os.environ["SHA_STARSHIP"]}]}))
    elif url.endswith("/releases/latest"):
        repo = url.split("/repos/")[1].split("/releases/")[0]
        target = "x86_64-unknown-linux-musl"
        tag, asset, binary = {
            "BurntSushi/ripgrep": ("1.2.3", f"ripgrep-1.2.3-{target}.tar.gz", "rg"),
            "sharkdp/fd": ("v1.2.3", f"fd-v1.2.3-{target}.tar.gz", "fd"),
            "sharkdp/bat": ("v1.2.3", f"bat-v1.2.3-{target}.tar.gz", "bat"),
            "atuinsh/atuin": ("v1.2.3", f"atuin-{target}.tar.gz", "atuin"),
            "jdx/mise": ("v1.2.3", "mise-v1.2.3-linux-x64-musl.tar.gz", "mise"),
        }[repo]
        print(json.dumps({"tag_name": tag, "assets": [{"name": asset,
              "browser_download_url": f"https://github.com/{repo}/releases/download/{tag}/{asset}",
              "digest": "sha256:" + os.environ["SHA_" + binary.upper()]}]}))
    elif url.endswith("/Arc/source.html"):
        print(f'<a href="{archive.replace("downloads.sourceforge.net/project/", "sourceforge.net/projects/zsh/files/", 1).replace("/zsh/zsh/", "/zsh/", 1)}/download">source</a>')
    elif url.endswith("/formula/zsh.json"):
        print(json.dumps({"versions": {"stable": version}, "urls": {"stable": {
            "url": archive, "checksum": os.environ["SHA_ZSH"]}}}))
    elif "-o" in args:
        name = url.rsplit("/", 1)[1].split("-", 1)[0]
        name = "rg" if name == "ripgrep" else name
        shutil.copyfile(base / ("zsh.tar.xz" if url == archive else f"{name}.tar.gz"), args[args.index("-o") + 1])
    else:
        sys.exit(1)
'''

with tempfile.TemporaryDirectory(prefix="dotfiles-latest-") as temp:
    base = Path(temp)
    for mode, online, answer, args in (
        ("yes", True, "y\n", ()),
        ("no", True, "\n", ()),
        ("offline", False, "\n", ()),
        ("batch", True, None, ()),
        ("skip", True, "y\n", ("--no-latest-shell-tools",)),
        ("force", True, None, ("--latest-shell-tools",)),
    ):
        f = Fixture(base / mode, online=online)
        output = f.run(args, answer)
        assert ("[y/N]" in output) == (mode in ("yes", "no")), output
        assert ("brew upgrade starship" in f.log()) == (mode in ("yes", "force")), f.log()
        assert ("brew upgrade zsh" in f.log()) == (mode in ("yes", "force")), f.log()
        assert ("curl " in f.log()) == (mode not in ("batch", "skip")), f.log()
        print(f"ok {mode}")

    f = Fixture(base / "forced-offline", online=False)
    f.run(("--latest-shell-tools",), expected=1)
    assert not (f.home / ".config").exists()

    f = Fixture(base / "linux", "Linux")
    f.run(("--latest-shell-tools",))
    bundle = f.home / ".local/share/dotfiles/shell-tools"
    current = bundle / "current"
    assert current.is_symlink() and (current / "bin/zsh").is_file()
    before = f.log().count("/download/")
    f.run(("--latest-shell-tools",))
    assert f.log().count("/download/") == before, f.log()
    f.run(("--purge",), command="./uninstall.sh")
    assert not bundle.exists()
    bundle.mkdir(parents=True)
    f.run(("--purge",), command="./uninstall.sh")
    assert bundle.is_dir()

    f = Fixture(base / "checksum", "Linux", bad_checksum=True)
    f.run(("--latest-shell-tools",), expected=1)
    assert not (f.home / ".local/share/dotfiles/shell-tools/current").exists()
    print("ok Linux 번들, 재실행, purge 소유권, 체크섬 불일치")

    f = Fixture(base / "development-tools", "Linux")
    for name in ("rg", "fdfind", "batcat"):
        (f.bin / name).unlink()
    f.run(("--no-latest-shell-tools", "--with-atuin", "--with-mise"))
    local_bin = f.home / ".local/bin"
    config = f.home / ".config/dotfiles/zsh"
    assert {p.name for p in local_bin.iterdir()} == {"rg", "fd", "bat", "atuin", "mise"}
    assert {p.name for p in config.iterdir()} == {"tools.zsh", "atuin.zsh", "mise.zsh"}
    before = f.log()
    f.run(("--no-latest-shell-tools", "--with-atuin", "--with-mise"))
    assert f.log() == before, f.log()
    executable(f.bin / "zoxide", "#!/bin/sh\nexit 0\n")
    executable(f.bin / "fzf", "#!/bin/sh\nprintf 'bindkey \"^R\" fzf-history-widget\\n'\n")
    actual_zsh = shutil.which("zsh")
    assert actual_zsh
    output = subprocess.check_output(
        [actual_zsh, "-fic", """source "$HOME/.config/dotfiles/zsh/mise.zsh"
        source "$HOME/.config/dotfiles/zsh/tools.zsh"
        print -r -- "$FZF_CTRL_T_COMMAND" "$FZF_CTRL_T_OPTS" "$ATUIN_AUTO_SYNC" "$FIXTURE_MISE_ACTIVE"
        bindkey '^R'"""],
        env=dict(f.env, PATH=f"{local_bin}:{f.env['PATH']}"), text=True,
    )
    assert "fd --type f" in output and "-- {}" in output, output
    assert "false 1" in output and "atuin-search" in output, output
    f.run(("--purge",), command="./uninstall.sh")
    assert not any(local_bin.iterdir()) and not config.exists()
    print("ok 검색 도구, 선택 도구, Ctrl-R·미리보기, 재실행·purge")
PY
