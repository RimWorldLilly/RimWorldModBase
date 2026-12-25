---
name: rimworld-build
description: Read when creating or changing Build.bat, resolving RimWorld or Harmony DLL references, compiling a mod locally, using repository reference DLLs, or configuring GitHub Actions builds.
---

# RimWorld 빌드 및 DLL 관리 스킬

## 언제 읽는가

Build.bat, csproj 참조 경로, Release 출력 위치, 로컬 컴파일, 저장소 참조 DLL, GitHub Actions 자동 빌드를 만들거나 수정할 때 읽는다. 기본 환경 및 코드 개발 원칙은 rimworld-development 스킬도 참고한다.

## 필수 원칙

- 모든 C# 모드 저장소 루트에 Build.bat을 둔다. 요청이 없더라도 누락 여부를 확인한다.
- 기존 Build.bat이 유효하면 그대로 유지하고 필요한 부분만 수정한다.
- 실제 프로젝트 파일명과 위치를 확인한다. Mod.csproj라는 이름을 가정하지 않는다.
- 빌드 구성은 Release다.
- 게임 및 Harmony 참조 경로는 상대경로로 계산하고 개인 PC의 드라이브 문자나 계정 경로를 하드코딩하지 않는다.
- Build.bat은 모드 루트를 기준으로 실행되도록 구성한다.
- 빌드 결과는 프로젝트의 실제 출력 설정을 따른다. 일반 경로는 Assemblies/지만 1.7/Assemblies 등 버전별 출력 폴더를 쓰는 프로젝트도 허용한다.
- 실제 빌드하지 않았다면 성공으로 보고하지 않는다.

## RimWorld 1.7 DLL 기준

- RimWorld 게임 루트의 Assembly-CSharp.dll
- RimWorld 게임 루트의 UnityStubs.dll
- Steam Workshop Harmony 3.0 / RimWorld 1.7의 workshop/content/294100/2009463077/1.7/Assemblies/0Harmony.dll

RimWorldWin64_Data/Managed/Assembly-CSharp.dll을 기본 경로로 쓰지 않는다. UnityEngine.CoreModule.dll 참조를 근거 없이 추가하지 않는다. 다른 환경에서 실제 위치가 다르다는 증거가 있으면 먼저 설치 폴더와 작업 디렉터리를 확인한다.

## 상대경로와 MSBuild 기준 디렉터리

Build.bat와 csproj의 상대경로는 같은 기준으로 계산되지 않는다.

- Build.bat에서 cd /d "%~dp0"로 모드 루트로 이동한 뒤 사용하는 ..\..는 모드 루트 기준이다.
- csproj의 HintPath는 기본적으로 프로젝트 파일이 있는 디렉터리 기준으로 평가된다.
- MSBuildProjectDirectory는 csproj가 있는 디렉터리의 절대경로다.
- 따라서 Build.bat에서 계산한 상대경로 문자열을 /p:GameRoot 또는 /p:HarmonyPath에 그대로 넘기지 않는다. 프로젝트 파일 기준으로 경로가 잘못 계산될 수 있다.

현재 템플릿의 Source/Mod.csproj 구조 예시는 프로젝트 디렉터리 기준으로 게임 루트를 계산한다.

~~~xml
<GameRoot Condition="'$(GameRoot)' == ''">$(MSBuildProjectDirectory)\..\..\..</GameRoot>
<HarmonyPath Condition="'$(HarmonyPath)' == ''">$(GameRoot)\..\..\workshop\content\294100\2009463077\1.7\Assemblies\0Harmony.dll</HarmonyPath>
~~~

위 예시는 MyMod/Source/Mod.csproj라는 폴더 구조를 전제로 한다. 다른 프로젝트 구조에 그대로 복사하지 말고 실제 위치에 맞춰 계산한다.

Build.bat에서 사전 파일 검사를 수행하고 일반 빌드에서는 프로젝트가 자체 계산한 기본 속성을 쓰는 예시:

~~~bat
cd /d "%~dp0"
set "GAME_ROOT=..\.."
set "HARMONY_PATH=%GAME_ROOT%\..\..\workshop\content\294100\2009463077\1.7\Assemblies\0Harmony.dll"

if not exist "%GAME_ROOT%\Assembly-CSharp.dll" exit /b 1
if not exist "%GAME_ROOT%\UnityStubs.dll" exit /b 1
if not exist "%HARMONY_PATH%" exit /b 1

dotnet build "Source\Mod.csproj" --configuration Release --nologo
~~~

기본 경로 빌드에 /p:GameRoot 또는 /p:HarmonyPath를 임의로 추가하지 않는다. 반드시 속성을 덮어써야 한다면 Build.bat 작업 디렉터리 기준으로 먼저 절대경로로 정규화한 뒤 전달한다. 저장소에 개인 PC의 계산 결과를 기록하지 않는다.

## 참조 오류 진단 순서

MSB3245가 Assembly-CSharp, UnityStubs, 0Harmony에 함께 발생하면 우선 세 파일의 실제 존재 여부와 각 경로의 기준 디렉터리를 확인한다.

CS0246에서 UnityEngine, Verse, RimWorld, ModSettings, ModContentPack 등을 찾지 못하는 오류는 참조 DLL 누락의 연쇄 결과일 수 있다. 참조 경로를 확인하기 전에 using을 삭제하거나 임의 패키지를 추가하지 않는다.

1. Build.bat이 검사하는 게임 DLL, UnityStubs, Harmony DLL의 실제 경로와 존재 여부 확인
2. Build.bat이 실행하는 작업 디렉터리 확인
3. csproj의 HintPath 및 MSBuild 속성의 최종 평가 경로 확인
4. 속성에 잘못된 상대경로를 전달하고 있는지 확인
5. 참조가 정상인 경우에만 C# API와 using 오류 조사

템플릿의 상대경로는 의도된 값이다. 사용자가 명시적으로 요청하지 않았다면 임의로 절대경로로 바꾸거나 기준점을 변경하지 않는다. 경로 변경이 꼭 필요해 보이면 근거를 제시하고 승인된 범위에서 수정한다.

## 실제 RimWorld 설치 환경에서 빌드

Windows에서 모드 루트의 Build.bat을 실행한다. 스크립트가 .NET SDK 10과 필요한 게임·Harmony DLL의 존재를 확인하고 Release 빌드를 수행하도록 한다.

직접 명령을 실행할 때 실제 csproj 경로를 사용한다. 현재 디렉터리와 프로젝트 기준 경로가 올바른지 먼저 확인한다.

~~~bat
dotnet build "Source\Mod.csproj" --configuration Release --nologo
~~~

실제 프로젝트에 맞게 Source/Mod.csproj를 바꾼다.

## RimWorld 설치 없이 저장소의 참조 DLL로 빌드

베이스 저장소의 dll/ 폴더에는 다음 참조 파일이 있다.

- [Assembly-CSharp.dll](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/dll/Assembly-CSharp.dll)
- [UnityStubs.dll](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/dll/UnityStubs.dll)
- [0Harmony.dll](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/dll/0Harmony.dll)

Git clone을 한 경우 로컬 dll/ 폴더의 파일을 사용한다. GitHub 웹 URL을 csproj HintPath에 직접 입력하지 않는다.

먼저 실제 csproj를 읽고 Reference, HintPath, GameRoot, HarmonyPath 등 참조 속성을 확인한다. 프로젝트마다 속성 이름과 구조가 다를 수 있으므로 예시를 무조건 적용하지 않는다. 추가 참조 DLL이 있다면 모두 준비한다.

현재 베이스 템플릿의 Source/Mod.csproj에 맞춘 PowerShell 예시:

~~~powershell
$modRoot = (Get-Location).Path
$referenceRoot = Join-Path $modRoot "dll"
dotnet build "Source\Mod.csproj" --configuration Release --nologo "-p:GameRoot=$referenceRoot" "-p:HarmonyPath=$(Join-Path $referenceRoot '0Harmony.dll')"
~~~

다른 모드에서는 실제 프로젝트 구조와 참조 속성에 맞게 조정한다.

## GitHub Actions 자동 빌드

C# 프로젝트가 포함된 모드 저장소에는 .github/workflows/build.yml을 구성한다. 로컬 Build.bat도 계속 유지한다.

필수 조건:
- 브랜치 push에서 자동 실행하고 필요하면 workflow_dispatch도 지원한다.
- windows-latest 러너를 사용한다.
- actions/setup-dotnet으로 .NET SDK 10을 명시적으로 설치한다.
- RimWorldLilly/RimWorldModBase 저장소를 별도 경로에 체크아웃해 dll/의 참조 DLL 세 개를 사용한다.
- csproj의 실제 참조 설정과 MSBuild 속성을 확인해 전달한다.
- 프로젝트 파일의 Release 출력 경로를 따른다. 프로젝트가 버전별 Assemblies 경로를 쓰면 그 경로를 사용한다.
- 빌드가 성공하고 예상 DLL이 실제 생성된 경우에만 모드의 생성 DLL을 커밋한다.
- 커밋 대상은 모드 산출 DLL뿐이다. 참조 DLL, bin, obj, PDB, 로그 및 임시 파일은 넣지 않는다.
- 실패했거나 DLL이 없으면 커밋하지 않는다. DLL 변경이 없으면 빈 커밋을 만들지 않는다.
- permissions에 contents: write를 지정하고 필요한 최소 권한만 사용한다.
- 현재 브랜치에 push하며 커밋 메시지에 [skip ci]를 넣어 반복 실행을 방지한다.
- 같은 브랜치의 동시 빌드가 충돌하지 않도록 concurrency를 설정한다.
- 전체 이력과 현재 브랜치 push를 고려해 checkout fetch-depth: 0을 사용한다.
- 프로젝트가 여러 개면 각 프로젝트를 빌드하고 실제 출력 DLL을 각각 검증한 뒤 정확한 경로만 추가한다.
- Workflow Artifact 업로드만으로 Assemblies DLL 커밋을 대체하지 않는다.

아래는 단일 프로젝트 Source/Mod.csproj와 결과 Assemblies/MyMod.dll에 맞춘 기본형이다. 실제 모드의 프로젝트 경로, AssemblyName, 출력 DLL 및 MSBuild 속성에 맞게 수정한다.

~~~yaml
name: Build and commit mod DLL

on:
  push:
    branches:
      - "**"
  workflow_dispatch:

permissions:
  contents: write

concurrency:
  group: mod-build-${{ github.ref }}
  cancel-in-progress: false

jobs:
  build:
    runs-on: windows-latest
    steps:
      - name: Check out mod repository
        uses: actions/checkout@v6
        with:
          fetch-depth: 0
          persist-credentials: true

      - name: Check out RimWorldModBase reference DLLs
        uses: actions/checkout@v6
        with:
          repository: RimWorldLilly/RimWorldModBase
          ref: master
          path: .build/RimWorldModBase
          sparse-checkout: dll
          persist-credentials: false

      - name: Set up .NET SDK 10
        uses: actions/setup-dotnet@v6
        with:
          dotnet-version: "10.0.x"

      - name: Build mod
        shell: pwsh
        run: |
          $referenceRoot = Join-Path $env:GITHUB_WORKSPACE ".build/RimWorldModBase/dll"
          dotnet build "Source/Mod.csproj" --configuration Release --nologo "-p:GameRoot=$referenceRoot" "-p:HarmonyPath=$(Join-Path $referenceRoot '0Harmony.dll')"
          if ($LASTEXITCODE -ne 0) {
            exit $LASTEXITCODE
          }
          if (-not (Test-Path "Assemblies/MyMod.dll")) {
            throw "Build succeeded but Assemblies/MyMod.dll was not created."
          }

      - name: Commit built DLL to repository
        shell: pwsh
        run: |
          git config user.name "github-actions[bot]"
          git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
          git add -- "Assemblies/MyMod.dll"
          git diff --cached --quiet
          if ($LASTEXITCODE -eq 0) {
            Write-Host "The built DLL has no changes; no commit is needed."
            exit 0
          }
          git commit -m "Build: update Assemblies/MyMod.dll [skip ci]"
          if ($LASTEXITCODE -ne 0) {
            exit $LASTEXITCODE
          }
          git push origin "HEAD:$env:GITHUB_REF_NAME"

~~~

이 예시는 한 프로젝트와 한 DLL에 대한 기본형이다. 여러 프로젝트이면 모든 프로젝트를 Release로 빌드하고 생성 여부를 각각 확인한 뒤, 실제 DLL만 명시적으로 추가한다. permissions: contents: write, 현재 브랜치 push, 변경 없는 DLL의 빈 커밋 방지, [skip ci], concurrency 설정을 유지한다. 저장소나 조직의 정책 또는 브랜치 보호 규칙이 Actions의 직접 push를 막는지 확인한다. 개인 토큰이나 비밀 값을 소스에 하드코딩하지 않는다.

GitHub Actions는 컴파일 검증과 DLL 자동 반영을 담당한다. 게임 실행 테스트까지 수행한 것으로 간주하지 않는다.

## 빌드 환경을 사용할 수 없는 경우

.NET SDK 10, 로컬 파일 접근 또는 명령 실행 환경이 없어 빌드할 수 없다면 그 사실을 보고한다. 코드 정적 검토, XML 검사 등 실제 수행한 검증과 실행하지 못한 검증을 분리한다.

## 완료 확인

- [ ] 루트 Build.bat이 존재하고 실제 프로젝트를 대상으로 한다.
- [ ] 프로젝트 파일명, Release 구성, 출력 DLL 경로가 실제 설정과 일치한다.
- [ ] 참조 DLL 경로와 기준 디렉터리를 확인했다.
- [ ] 불필요한 절대경로나 잘못된 Managed 경로를 추가하지 않았다.
- [ ] RimWorld 설치 환경 또는 저장소 참조 DLL 환경 중 가능한 빌드 방법을 확인했다.
- [ ] C# 모드 저장소의 GitHub Actions가 .NET SDK 10을 사용한다.
- [ ] 빌드 성공 및 산출 DLL 생성 후 해당 DLL만 기존 출력 위치에 커밋하도록 했다.
- [ ] 실패·산출물 누락·변경 없음 상황에서 잘못된 커밋을 만들지 않는다.
- [ ] Build.bat 실행 여부, 컴파일 결과, 게임 내 테스트를 구분해 보고했다.
