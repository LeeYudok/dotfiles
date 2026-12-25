# 폐쇄망 Windows용 글꼴

이 폴더 전체를 라이선스와 함께 PuTTY를 실행할 Windows PC로 옮긴다. 서버에 설치할 필요는 없다.

1. 한글을 쓰면 D2Coding을 권장한다. 해당 폴더에서 Regular와 Bold 두 TTF 파일을 선택하고 마우스 오른쪽 버튼으로 **설치**를 누른다.
2. PuTTY를 다시 열고 저장된 세션을 불러온다. **Window → Appearance → Change**에서 아래 글꼴을 선택한다.
3. **Window → Translation**을 UTF-8로 설정하고 **Session → Save**로 저장한다.
4. 접속한 셸에서 `printf '한글  main ❯\n'`을 실행해 표시를 확인한다.

| 폴더 | 글꼴 선택 목록의 이름 | 용도 |
|---|---|---|
| D2Coding | D2KodingLigature Nerd Font Mono | 한글과 영문 |
| JetBrainsMono | JetBrainsMono NFM | 영문 위주. 한글은 다른 글꼴에 의존한다. |

## 출처와 검증

[Nerd Fonts v3.5.1](https://github.com/ryanoasis/nerd-fonts/releases/tag/v3.5.1)의 D2Coding.zip과 JetBrainsMono.zip에서 고정폭 Regular·Bold와 각 OFL.txt를 추출했다. 글꼴은 수정하지 않았다. 재배포 시 각 폴더의 SIL Open Font License 1.1을 함께 제공한다.

반입 후 이 폴더에서 Git Bash로 `sha256sum -c SHA256SUMS`를 실행하면 네 파일을 검사할 수 있다. PowerShell에서는 다음 결과를 SHA256SUMS와 비교한다.

```powershell
Get-ChildItem -Recurse -Filter *.ttf | Get-FileHash -Algorithm SHA256 | Format-List Path, Hash
```
