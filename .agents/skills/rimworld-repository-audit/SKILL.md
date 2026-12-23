---
name: rimworld-repository-audit
description: Read when using or modifying CheckModsBuild, auditing multiple local RimWorld mods, inspecting build configuration, Git remotes, Steam Workshop metadata, or repository synchronization.
---

# RimWorld 저장소 및 모드 검사 스킬

## 언제 읽는가

RimWorld Mods 폴더의 여러 모드를 일괄 검사하거나 CheckModsBuild.bat, CheckModsBuild.ps1, CheckModsBuild.settings.json을 수정할 때 읽는다. 빌드 스크립트 자체를 변경하면 rimworld-build 스킬도 읽는다.

## 검사기의 가장 중요한 안전 원칙

CheckModsBuild는 검사 전용이며 실제 빌드나 Workshop 업로드를 수행하지 않는다.

- Build.bat을 실행하지 않는다.
- dotnet build를 실행하지 않는다.
- Steam Workshop 항목을 생성·업로드·다운로드·구독·업데이트하지 않는다.
- Git pull, merge, rebase, reset을 실행하지 않는다.
- Git 확인을 위해 허용되는 원격 동기화 동작은 git fetch로 원격 추적 정보만 갱신하는 것이다.
- 검사 도중 모드 파일이나 사용자의 작업 파일을 자동 수정하지 않는다.
- 검사 전용 도구를 수정할 때에도 사용자가 명시적으로 요청하지 않은 자동 수정·빌드 동작을 추가하지 않는다.

검사 결과가 이상하다고 해서 자동으로 빌드하거나 동기화하지 않는다. 판정 결과와 제한을 표시하고 사용자가 직접 다음 작업을 결정할 수 있게 한다.

## 검사 대상 범위

- Mods 폴더 바로 아래의 각 폴더를 검사한다.
- C# 모드 패키지의 프로젝트 설정 검사는 About/About.xml과 실제 Build.bat 및 C# 프로젝트 구조를 기준으로 한다.
- XML 전용 모드, C# 프로젝트가 없는 모드, About/ 및 Assemblies/가 없는 소스 전용 라이브러리·도구 저장소는 C# 모드 패키지 검사에서 제외한다.
- Steam Workshop 등록 및 Git 원격 확인은 프로젝트 설정 검사와 별개로 Mods 바로 아래 폴더에 대해 시도할 수 있다.
- 별도 모드 루트가 Mods 내부에 중첩된 경우 이를 임의로 최상위 모드와 동일하게 처리하지 않는다.
- 검사 대상이 아닌 프로젝트를 자동으로 표준 구조로 변경하지 않는다.

## Build.bat과 프로젝트 설정 검사

검사기는 모드 루트의 Build.bat을 읽어 dotnet build 명령에 지정된 실제 C# 프로젝트 파일을 확인한다.

- 프로젝트 파일명이 Mod.csproj라고 가정하지 않는다.
- Source/ 바로 아래만 검색하지 않는다. 모드 루트 내부의 중첩 폴더나 프로젝트 전용 폴더도 허용한다.
- Build.bat 내의 %~dp0, set 변수, %PROJECT%, %MOD_ROOT% 등 변수 별칭을 해석한다.
- 루트 Build.bat에서 call로 실행하는 하위 Build.bat도 필요한 범위에서 추적한다.
- 프로젝트가 모드 루트 바깥을 참조하면 확인 필요로 표시한다.
- Release 구성이 지정되는지 확인한다.
- TargetFramework가 net10.0인지 확인한다.
- 출력 경로와 AssemblyName을 이용해 Release DLL의 실제 위치를 계산한다. Assemblies/ 외에도 1.7/Assemblies 등 프로젝트별 출력 경로를 허용한다.
- net10.0 폴더가 추가 생성되지 않도록 AppendTargetFrameworkToOutputPath=false 설정 여부를 확인한다.
- Assembly-CSharp.dll HintPath가 유효한지 확인한다. GameRoot, RimWorldDir, GameDir 등 속성 이름에 과도하게 종속되지 않는다.
- Harmony를 참조하는 프로젝트는 Harmony 3.0 / RimWorld 1.7 Workshop 경로의 0Harmony.dll을 사용하는지 확인한다.
- RimWorldWin64_Data/Managed 및 UnityEngine.CoreModule.dll 등 이 템플릿에서 금지한 잘못된 기본 참조와 드라이브 문자 절대경로 하드코딩을 탐지한다.
- .NET SDK 버전 확인 구문이 Build.bat에 반드시 있어야 하는 것은 아니다.

Build.bat은 텍스트로 검사할 뿐 실제 실행하지 않는다. Build.bat에 쓰인 경로가 유효하다는 판정과 실제 컴파일 성공은 다른 결과다.

## 빌드 최신 여부 검사

프로젝트별 Release DLL 출력 파일과 C# 프로젝트 입력 파일의 마지막 수정 시각을 비교한다.

- DLL이 없거나 확인 대상 입력 파일 중 DLL보다 나중에 수정된 파일이 있으면 BUILD REQUIRED.
- DLL이 확인 대상 입력 파일보다 최신이면 BUILD UP TO DATE.
- 출력 경로나 DLL 이름을 계산할 수 없으면 BUILD STATUS UNKNOWN.
- 입력 파일에는 프로젝트의 .cs, .csproj, .props, .targets, .resx 및 관련 상위 Directory.Build.props, Directory.Build.targets가 포함될 수 있다.
- 프로젝트에서 외부 Compile Include를 지정했다면 해당 파일도 확인한다.
- bin, obj, .git, packages, node_modules 등은 입력 검색에서 제외한다.

이 판정은 파일 수정 시각을 이용한 추정이다. 실제 컴파일 결과를 증명하지 않는다. 파일 내용이 바뀌어도 수정 시각이 과거로 유지될 수 있고, 반대로 복사 시각 때문에 불필요하게 BUILD REQUIRED가 나올 수 있다. 결과 문구에서 이 한계를 명확히 한다.

## Git 원격 변경 확인

프로젝트 설정 검사 통과 여부와 무관하게 Mods 바로 아래 폴더의 Git 상태를 검사할 수 있다.

1. 폴더가 Git 작업 트리인지 확인한다.
2. origin 원격이 있으면 git fetch --quiet origin으로 원격 추적 정보만 갱신한다.
3. 현재 브랜치의 upstream을 기준으로 로컬 HEAD와 원격 브랜치의 커밋 차이를 비교한다.
4. 원격에만 존재하는 커밋이 있으면 GIT PULL AVAILABLE과 커밋 개수를 표시한다. 없으면 GIT UP TO DATE를 표시한다.

git pull, merge, rebase, reset은 실행하지 않는다. 로컬 전용 커밋을 업로드하거나 사용자의 변경을 덮어쓰지 않는다.

Git이 없거나 폴더가 Git 저장소가 아닌 경우, origin/upstream이 없는 경우 또는 인증·네트워크 오류가 발생한 경우에는 확인 불가 상태를 표시한다. ZIP 또는 Workshop 설치 폴더는 일반적으로 Git 작업 트리가 아니므로 원격 커밋 비교를 할 수 없다.

## Steam Workshop 등록 및 최신 여부 검사

- Mods 바로 아래에서 About/About.xml을 가진 모드의 PublishedFileId.txt를 확인할 수 있다. 템플릿 저장소 자신은 검사 대상 목록에서 제외한다.
- PublishedFileId.txt가 없으면 게시 ID 파일 누락으로 표시한다. 이를 실제 미등록이라고 단정하지 않는다. 다른 PC에서 업로드했거나 ID 파일이 Git에서 제외되었을 수 있으므로 사용자가 확인해야 한다.
- ID가 있으면 Steam 공개 ISteamRemoteStorage/GetPublishedFileDetails API로 게시물 존재 여부와 time_updated를 확인한다.
- Workshop 구독 사본을 요구하지 않는다.
- 로컬 Git 저장소에서 origin을 fetch하고 로컬 HEAD 및 upstream 커밋 시각을 Workshop의 마지막 갱신 시각과 비교해 GitHub 반영 지연 또는 업로드 누락 가능성을 추정한다.
- 기본 Workshop/GitHub 비교 유예 시간은 CheckModsBuild.settings.json의 WorkshopGitHubGracePeriodHours 값이며 기본값은 72시간이다. 0이면 유예 없이 비교하고 허용 범위는 0~8760시간이다. 파일이 없거나 값이 잘못되면 기본값을 사용한다.
- 로컬 전용 커밋 또는 배포 대상 미커밋 변경이 있으면 GitHub에 아직 반영되지 않았을 수 있음을 별도로 표시한다.
- API 오류, 비공개·접근 제한 게시물, 갱신 시각 누락, Git remote 오류는 미업로드 확정과 구분한다.
- Steam 공개 API의 갱신 시각과 Git 커밋 시각 비교는 휴리스틱이다. 여러 파일로 구성된 Workshop 모드 원격 파일 전체를 해시 비교하지 않으므로 파일의 완전한 동일성을 증명하지 않는다.
- 유예 시간 내 상태는 오류 확정이 아니라 GitHub 반영 대기 안내다.

## PowerShell 인코딩과 병렬 검사

CheckModsBuild.ps1에는 한글 로그 문자열이 포함되어 있으므로 Windows PowerShell 5.1 호환성을 위해 UTF-8 BOM으로 저장한다. 편집 후에도 BOM을 유지한다.

여러 폴더의 Git 원격 검사를 병렬 실행할 때는 작업 디렉터리와 각 저장소가 독립적으로 처리되는지 확인한다. 현재 구현은 PowerShell Runspace Pool을 사용해 최대 8개 폴더를 동시에 확인하며 동시 작업 수 설정은 스크립트의 maxParallelGitChecks 값에 있다. 결과 출력 순서가 일관적인지 확인한다.

## 완료 확인

- [ ] 검사기는 읽기 전용 검사 범위를 유지한다.
- [ ] Build.bat과 dotnet build를 실행하지 않는다.
- [ ] Workshop 업로드·다운로드·구독·업데이트를 수행하지 않는다.
- [ ] Git pull, merge, rebase, reset을 수행하지 않는다.
- [ ] 모드 루트와 검사 대상 범위를 명확히 유지한다.
- [ ] 프로젝트 파일 경로, 변수 별칭, 하위 빌드 스크립트 및 출력 경로를 실제 구조에 맞게 해석한다.
- [ ] 프로젝트 설정 통과와 DLL 최신 여부를 서로 다른 결과로 표시한다.
- [ ] Git 및 Steam API의 확인 불가·오류·유예 상태를 미업로드 확정과 구분한다.
- [ ] Workshop과 Git 시각 비교가 파일 해시 기반 동일성 검사가 아님을 표시한다.
- [ ] 검사 결과와 함께 수행하지 않은 작업을 명확히 설명한다.
- [ ] PowerShell 스크립트의 UTF-8 BOM을 유지한다.
