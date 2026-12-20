# RimWorld 모드 템플릿 사용법 (AI 작업 지침)

이 저장소는 **RimWorld 1.7용 C# 모드의 시작 템플릿**이다. AI가 이 저장소를 기반으로 모드를 제작하거나 수정할 때는 아래 지침을 따른다.

> **필수 규칙 — Build.bat 누락 금지**
>
> RimWorld C# 모드 저장소에는 사용자가 바로 실행할 수 있는 빌드 스크립트가 반드시 포함되어야 한다. 별도 요청이 없어도 `Build.bat`은 선택 사항이 아니다. 새 모드를 만들거나 기존 모드를 정리·이전·수정할 때 저장소 루트에 `Build.bat`이 존재하는지 먼저 확인한다. 파일이 없다면 해당 프로젝트 구조와 출력 경로에 맞는 파일을 새로 작성해 저장소에 추가한다. 빌드 명령을 문서에 적는 것만으로 대체할 수 없다.

## 0. GitHub 소스 링크를 AI에 전달하고 읽는 방법

**저장소 루트 URL과 개별 파일 URL을 구분한다.** 다음과 같은 주소는 저장소의 위치만 알려 준다.

    https://github.com/RimWorldLilly/RimMoreMinerals

이 주소만으로 AI가 저장소의 모든 파일 목록과 소스 내용을 자동으로 가져온다고 가정하지 않는다. AI 제품과 연결 도구마다 GitHub 탐색·인덱싱·권한 지원이 다르며, 저장소 루트 페이지를 열었다는 사실은 실제 C# 소스를 읽었다는 뜻이 아니다.

### 작업 대상 파일을 지정할 때

저장소 주소와 함께 **실제 파일의 blob URL**을 제공한다. URL에 브랜치와 저장소 내부 파일 경로가 포함되어 있어 어떤 소스를 확인해야 하는지 명확하다.

예시:

    저장소:
    https://github.com/RimWorldLilly/RimMoreMinerals

    C# 소스 파일:
    https://github.com/RimWorldLilly/RimMoreMinerals/blob/main/Source/MineraisMod.cs

    같은 기능의 다른 소스 파일:
    https://github.com/RimWorldLilly/RimMoreMinerals/blob/main/Source/HarmonyPatches.cs

XML, 설정, 번역 및 프로젝트 파일도 같은 형식으로 각각 연결한다.

    https://github.com/<소유자>/<저장소>/blob/<브랜치>/<저장소 내부 파일 경로>

저장소 전체가 관련된 작업이라면 저장소 URL은 전체 맥락을 알려 주는 보조 링크로 사용하고, 핵심 진입점·호출 대상·관련 Def·XML 패치·프로젝트 파일을 개별 blob 링크로 함께 지정한다. 파일 경로를 모르면 AI가 저장소 트리 또는 코드 검색으로 먼저 찾은 뒤 해당 파일을 열어 확인한다.

### AI가 링크를 받은 뒤 지킬 순서

1. blob URL에서 소유자, 저장소, 브랜치(또는 태그/커밋), 파일 경로를 확인한다.
2. GitHub 파일 페이지를 열거나 GitHub 연결 도구/API를 사용해 **파일의 실제 내용**을 가져온다.
3. 파일 페이지를 읽지 못하거나 HTML 페이지 때문에 소스 내용이 전달되지 않으면 아래 Raw URL 또는 GitHub Contents API로 다시 가져온다.
4. 수정 대상 파일뿐 아니라 호출하는 코드, 호출되는 코드, 관련 XML/Def, 프로젝트 참조 등 작업에 필요한 연결 파일도 각각 열어 확인한다.
5. 실제 내용을 가져오지 못했다면 코드를 읽었다고 주장하지 않는다. 접근 권한, 잘못된 브랜치/경로, 삭제된 파일, 도구 제한 등 확인된 원인을 알린다.

### Raw URL 및 API 대체 주소

blob URL은 사람이 GitHub 웹 화면에서 파일을 확인하기 좋은 주소다. 자동화 도구가 웹 화면 대신 파일 원문을 요구하거나 blob 페이지를 정상적으로 읽지 못하면 GitHub의 **Raw URL**을 사용한다.

    https://raw.githubusercontent.com/RimWorldLilly/RimMoreMinerals/main/Source/MineraisMod.cs

변환 규칙은 호스트를 raw.githubusercontent.com으로 바꾸고 /blob/ 구간을 제거하는 것이다. 소유자, 저장소, 브랜치 및 파일 경로는 그대로 유지한다.

또 다른 방법은 GitHub Contents API에서 파일 경로를 직접 지정하는 것이다.

    https://api.github.com/repos/RimWorldLilly/RimMoreMinerals/contents/Source/MineraisMod.cs?ref=main

GitHub 공식 문서:
- [REST API — Get repository content](https://docs.github.com/en/rest/repos/contents#get-repository-content)
- [Git Trees API — 저장소 트리 조회](https://docs.github.com/en/rest/git/trees)

Contents API 응답에는 파일 내용과 웹 화면 주소(html_url), 원문 다운로드 주소(download_url)가 구분되어 있다. 디렉터리 전체를 재귀 조회하는 것과 파일 한 개의 원문을 가져오는 것은 별도 작업이므로, 링크를 받은 도구가 어떤 내용을 반환했는지 확인한다.

**요약:** 저장소 링크만으로 소스 확인을 끝내지 않는다. 작업 파일을 가리키는 blob 링크를 우선 사용하고, 도구가 원문을 요구하면 raw.githubusercontent.com 주소 또는 Contents API로 파일 내용을 직접 가져온다.

## 1. 기본 환경과 경로 규칙

- 대상 게임: RimWorld 1.7
- 빌드 도구: .NET SDK 10
- 프로젝트: `Source/<프로젝트명>.csproj`
- 빌드 스크립트: 저장소 루트의 `Build.bat`
- 빌드 결과: `Assemblies/MyMod.dll`
- 모드 폴더는 RimWorld 설치 폴더의 `Mods` 아래에 둔다.
- **절대경로를 소스나 빌드 스크립트에 하드코딩하지 않는다.** 게임 및 참조 DLL 경로는 프로젝트 기준 상대경로로 계산한다.

템플릿의 기본 배치는 다음과 같다.

```text
RimWorld/
└─ Mods/
   └─ MyMod/                 <- 이 저장소의 루트
      ├─ About/
      ├─ Assemblies/
      ├─ Source/             <- C# 프로젝트 및 소스 코드 폴더 (게임에 설치되는 모드 파일 폴더가 아님)
      │  ├─ Mod.csproj
      │  └─ *.cs
      └─ Build.bat
```

`Source/`는 빌드용 C# 프로젝트와 소스 코드를 담는 개발 폴더다. 실제 모드 루트는 저장소 루트(`MyMod/`)이며, 게임에서 읽는 `About/`와 `Assemblies/`는 그 아래에 둔다.

현재 `Build.bat`와 `Source/<프로젝트명>.csproj`는 **서로 다른 기준 디렉터리**에서 상대경로를 계산한다. 이 차이를 혼동하면 게임 DLL과 Harmony DLL을 모두 찾지 못하는 빌드 오류가 발생한다. 아래의 [상대경로 기준 디렉터리와 MSBuild 주의사항](#상대경로-기준-디렉터리와-msbuild-주의사항)을 반드시 확인한다.

Harmony는 기본적으로 Steam Workshop의 Harmony 3.0 / RimWorld 1.7 경로를 사용한다. 게임이나 Harmony 설치 위치가 다르면 경로 기준을 먼저 확인하고, 필요할 때만 상대경로 설정을 조정한다. 개인 PC의 드라이브 문자나 사용자 경로를 소스·프로젝트·빌드 스크립트에 하드코딩하지 않는다.

### RimWorld 1.7 DLL 위치 주의

이 템플릿이 대상으로 하는 설치 구조에서는 `Assembly-CSharp.dll`이 **RimWorld 게임 루트 바로 아래**에 있다. 아래 경로를 기준으로 한다.

```text
RimWorld/
├─ Assembly-CSharp.dll
├─ RimWorldWin64_Data/
└─ Mods/
   └─ MyMod/
```

- `RimWorldWin64_Data/Managed/Assembly-CSharp.dll`을 기본 경로로 쓰지 않는다. 다른 Unity 게임이나 다른 버전에서 본 경로를 이 프로젝트에 그대로 적용하지 않는다.
- `Source/<프로젝트명>.csproj`와 `Build.bat`의 `Assembly-CSharp.dll` 참조는 현재 템플릿의 상대경로 설정을 유지한다. DLL을 찾지 못하면 먼저 실제 설치 폴더와 실행 기준 디렉터리를 확인한다.
- 사용자의 설치 경로에서 DLL 위치가 다르다는 증거가 확인된 경우에만, 사용자에게 확인한 뒤 상대경로 설정을 조정한다. 빌드 오류만으로 `Managed` 경로로 옮기지 않는다.

### 상대경로 기준 디렉터리와 MSBuild 주의사항

**중요: `Build.bat`에서 계산한 상대경로를 그대로 `dotnet build /p:GameRoot=..` 또는 `/p:HarmonyPath=..`로 넘기지 않는다.** 이것은 반복해서 발생하기 쉬운 경로 오류다.

동일한 `..\..` 문자열이어도 기준 디렉터리가 다르면 전혀 다른 위치를 가리킨다.

| 위치 | 상대경로 기준 |
|---|---|
| `Build.bat` 안의 `GAME_ROOT=..\..` | `cd /d "%~dp0"`로 이동한 **모드 루트** |
| `Source/<프로젝트명>.csproj`의 `HintPath` | 기본적으로 **프로젝트 파일이 있는 Source 폴더** |
| `$(MSBuildProjectDirectory)` | `Source/<프로젝트명>.csproj`가 있는 디렉터리의 절대경로 |

예를 들어 모드가 `RimWorld/Mods/MyMod/`에 설치된 경우:

- `Build.bat`의 작업 디렉터리는 `RimWorld/Mods/MyMod/`이고, 여기서 `..\..`는 `RimWorld/`를 가리킨다.
- 프로젝트 디렉터리는 `RimWorld/Mods/MyMod/Source/`다. 여기서 `..\..`는 `RimWorld/Mods/`를 가리킬 뿐, 게임 루트가 아니다.
- 따라서 배치 파일에서 사용하는 `GAME_ROOT=..\..` 값을 프로젝트에 그대로 넘기면 `Assembly-CSharp.dll`을 `RimWorld/Mods/Assembly-CSharp.dll`에서 찾는 식으로 경로가 잘못 계산될 수 있다.

**권장 구성**

`Source/<프로젝트명>.csproj`에서 프로젝트 디렉터리를 기준으로 게임 루트를 계산한다.

```xml
<GameRoot Condition="'$(GameRoot)' == ''">$(MSBuildProjectDirectory)\..\..\..</GameRoot>
<HarmonyPath Condition="'$(HarmonyPath)' == ''">$(GameRoot)\..\..\workshop\content\294100\2009463077\1.7\Assemblies\0Harmony.dll</HarmonyPath>
```

위 경로는 프로젝트가 `MyMod/Source/Mod.csproj`에 있다는 템플릿 폴더 구조를 전제로 한다. `GameRoot`는 RimWorld 게임 루트이며, `Assembly-CSharp.dll`과 `UnityStubs.dll`을 그 아래에서 찾는다.

`Build.bat`은 모드 루트 기준 상대경로로 파일 존재 여부를 검사한 다음, **상대경로 속성을 다시 전달하지 않고** 빌드를 실행한다.

```bat
cd /d "%~dp0"
set "GAME_ROOT=..\.."
set "HARMONY_PATH=%GAME_ROOT%\..\..\workshop\content\294100\2009463077\1.7\Assemblies\0Harmony.dll"

if not exist "%GAME_ROOT%\Assembly-CSharp.dll" exit /b 1
if not exist "%GAME_ROOT%\UnityStubs.dll" exit /b 1
if not exist "%HARMONY_PATH%" exit /b 1

dotnet build "Source\Mod.csproj" --configuration Release --nologo
```

위 명령에서 중요한 점은 `dotnet build`에 `/p:GameRoot="%GAME_ROOT%"`나 `/p:HarmonyPath="%HARMONY_PATH%"`를 붙이지 않는 것이다. 프로젝트가 자체 기준으로 계산한 기본 경로를 사용한다.

**빌드 명령에서 속성을 반드시 덮어써야 하는 특별한 경우**

배치 파일의 상대경로 변수를 그대로 전달하지 말고, 배치 파일 작업 디렉터리를 기준으로 먼저 절대경로로 정규화한 후 전달한다. 이 절대경로는 실행 중 계산되는 값이어야 하며 저장소에 개인 PC 경로를 기록하면 안 된다.

```bat
for %%I in ("%GAME_ROOT%") do set "GAME_ROOT_ABS=%%~fI"
for %%I in ("%HARMONY_PATH%") do set "HARMONY_PATH_ABS=%%~fI"

dotnet build "Source\Mod.csproj" --configuration Release --nologo /p:GameRoot="%GAME_ROOT_ABS%" /p:HarmonyPath="%HARMONY_PATH_ABS%"
```

**잘못된 예시 — 사용 금지**

```bat
rem 잘못됨: ..\.. 는 Build.bat 기준인데 MSBuild 속성으로 넘긴 뒤에는
rem HintPath가 Source 프로젝트 디렉터리를 기준으로 평가될 수 있다.
dotnet build "Source\Mod.csproj" /p:GameRoot="..\.." /p:HarmonyPath="..\..\..\..\workshop\..."
```

**참조 오류 진단 순서**

- `MSB3245`가 `Assembly-CSharp`, `UnityStubs`, `0Harmony`에 동시에 발생하면 우선 세 파일이 실제로 있는지와 각 경로의 기준 디렉터리를 확인한다. 세 참조가 한꺼번에 누락된 경우, C# `using` 구문이나 네임스페이스 문제로 단정하지 않는다.
- `CS0246`의 `UnityEngine`, `Verse`, `RimWorld`, `ModSettings`, `ModContentPack` 오류는 위 참조 DLL을 찾지 못해서 연쇄적으로 발생한 결과일 수 있다. 참조 경로를 바로잡기 전에 `using`을 삭제하거나 임의 DLL/NuGet 패키지를 추가하지 않는다.
- 먼저 `Build.bat`에서 검사하는 `%GAME_ROOT%\Assembly-CSharp.dll`, `%GAME_ROOT%\UnityStubs.dll`, `%HARMONY_PATH%`가 모두 존재하는지 확인한다.
- 이어서 MSBuild에 상대경로 속성을 잘못 전달하고 있지 않은지 확인한다. 프로젝트의 `HintPath`가 최종적으로 어느 절대경로를 가리키는지 확인한 다음에만 코드 문제를 조사한다.
- RimWorld 1.7 템플릿은 게임 루트의 `Assembly-CSharp.dll`과 `UnityStubs.dll`, Harmony 3.0의 `0Harmony.dll`을 참조한다. 근거 없이 `RimWorldWin64_Data/Managed`나 `UnityEngine.CoreModule.dll` 참조를 추가하지 않는다.

### 상대경로 변경 금지 및 변경 절차

**템플릿에 이미 설정된 상대경로는 의도된 기준값이며, AI가 임의로 수정해서는 안 된다.** 특히 `Build.bat`, `Source/<프로젝트명>.csproj`의 게임 경로·Harmony 경로·빌드 출력 경로를 다른 형태로 바꾸지 않는다.

- 사용자가 명시적으로 경로 변경을 요청하지 않았다면 기존 상대경로를 그대로 유지한다.
- 빌드 오류가 발생해도 경로를 즉시 변경하지 않는다. 먼저 명령이 실행되는 작업 디렉터리, 모드 폴더의 실제 위치, 상대경로가 계산되는 기준 위치, 대상 파일의 존재 여부를 확인한다.
- 현재 템플릿의 폴더 구조와 실행 위치가 유지되고 있다면, 경로를 바꾸는 대신 오류 원인을 찾아 수정한다.
- 경로 변경이 꼭 필요해 보이면 변경 전에 근거를 제시하고 사용자에게 확인한다. 사용자 승인 없이 절대경로로 전환하거나 경로 기준점을 바꾸지 않는다.
- 승인된 경로 변경을 수행할 때도 가능한 한 상대경로를 유지하고, 관련된 모든 설정과 빌드 스크립트가 같은 기준을 사용하는지 함께 확인한다.
- 변경 후에는 수정한 경로, 변경 이유, 확인한 기준 디렉터리와 검증 결과를 보고한다. 실제로 빌드하지 않았다면 성공했다고 말하지 않는다.

## 2. 새 모드로 사용할 때

1. 저장소를 다운로드하거나 복제하고, RimWorld의 `Mods` 폴더 안에 모드 폴더로 둔다.
2. 모드 폴더 이름을 정한다.
3. `Source/` 안의 프로젝트 파일에서 `AssemblyName`과 `RootNamespace`를 실제 모드에 맞게 변경한다. 프로젝트 파일명은 자유롭게 정할 수 있으며, `Build.bat`의 `dotnet build` 명령이 해당 파일을 가리키도록 한다.
4. 코드의 네임스페이스, 모드 클래스, Harmony ID, About 정보와 패키지 ID도 같은 모드 이름/ID에 맞춘다. 서로 다른 모드의 ID를 복사해 사용하지 않는다.
5. C# 파일은 `Source/` 프로젝트 폴더에 추가한다. SDK 스타일 프로젝트이므로 하위 폴더의 `.cs` 파일을 자동 포함하며, 별도 Compile 항목을 나열할 필요가 없다.
6. 저장소 루트에 `Build.bat`이 있는지 확인한다. **없으면 반드시 새로 만든다.** 프로젝트 파일 위치, 솔루션/프로젝트 이름, 실제 DLL 출력 경로, 참조 DLL 경로를 확인해 현재 모드 구조에 맞게 작성한다. 템플릿 예제를 그대로 복사해 경로가 맞지 않는 상태로 두지 않는다.
7. `Build.bat`을 실행해 Release 빌드가 되도록 한다. 성공하면 해당 프로젝트에서 지정한 모드의 `Assemblies/` 출력 위치에 DLL이 생성되어야 한다.
8. 빌드 실패 시 오류를 확인하고 필요한 코드나 상대경로만 수정한다. 빌드 성공 여부를 실제 실행 결과 없이 단정하지 않는다.

## 3. 빌드

Windows에서 모드 루트의 `Build.bat`를 실행한다. 스크립트는 .NET SDK 10을 확인하고, 게임 DLL과 Harmony DLL이 있는지 검사한 다음 Release 빌드를 수행한다.

명령 프롬프트에서 직접 빌드할 경우:

```bat
dotnet build "Source\Mod.csproj" --configuration Release --nologo
```


직접 실행할 때도 현재 디렉터리를 모드 루트로 둔다. **이 명령에 `/p:GameRoot="..\.."` 또는 상대경로 형태의 `/p:HarmonyPath=...`를 추가하지 않는다.** 프로젝트 파일의 `$(MSBuildProjectDirectory)` 기준 기본값을 사용한다. 경로 속성을 직접 지정해야 하는 상황은 위의 [상대경로 기준 디렉터리와 MSBuild 주의사항](#상대경로-기준-디렉터리와-msbuild-주의사항)을 따른다.

## 4. 여러 모드 프로젝트 설정 및 Git 원격 변경 확인

이 저장소에는 RimWorld의 \`Mods\` 폴더 바로 아래에 설치된 여러 모드를 한 번에 **검사만** 하는 \`CheckModsBuild.bat\` 및 \`CheckModsBuild.ps1\`가 포함되어 있다.

**검사기는 실제 빌드나 Steam Workshop 업로드를 수행하지 않는다.** `Build.bat`를 실행하지 않으며 `dotnet build` 명령도 실행하지 않는다. `Build.bat`의 내용은 텍스트로 읽어 프로젝트 파일 경로와 Release 빌드 설정을 확인한다. Steam Workshop 공개 API에서 게시 ID와 갱신 시각을 조회하고, GitHub upstream의 최신 커밋 시각과 비교한다. 업로드 직후 GitHub에 변경 사항을 늦게 반영하는 상황을 고려해 비교 유예 시간을 `CheckModsBuild.settings.json`에서 조절할 수 있다. 여러 파일로 구성된 Workshop 모드의 원격 파일 바이트 자체를 직접 해시 비교하는 도구는 아니다.

### 실행 방법

1. \`RimWorldModBase\` 저장소를 RimWorld의 \`Mods\` 폴더 바로 아래에 둔다. 예: \`RimWorld/Mods/RimWorldModBase/\`
2. \`RimWorldModBase\` 폴더 안의 \`CheckModsBuild.bat\`을 실행한다.
3. 검사기가 상위 \`Mods\` 폴더의 각 모드 폴더를 순회하고, 표준 프로젝트 구조 및 빌드 설정을 확인한다.
4. 마지막 결과에서 모든 모드 폴더의 Git 원격 확인 결과와, 별도로 프로젝트 설정 검사 통과/제외 목록을 확인한다.

### 창작마당 등록 및 최신 여부 확인

프로젝트 검사와 별도로 **Mods 바로 아래에서 About/About.xml이 있는 모드 전체**의 Steam Workshop 등록 상태를 확인한다. C# 프로젝트가 없는 XML 전용 모드도 대상이다. 검사기 저장소 자신은 도구용 템플릿이므로 이 목록에서 제외한다.

- About/PublishedFileId.txt가 없으면 PUBLISHED ID FILE MISSING으로 표시한다. 이는 이 로컬 폴더에 게시 ID가 없다는 뜻이며, 다른 PC에서 업로드했거나 파일을 Git에서 제외했다면 실제 게시물이 있어도 ID가 없을 수 있으므로 미등록 여부를 확인해야 한다.
- ID가 있으면 Steam의 공개 ISteamRemoteStorage/GetPublishedFileDetails API로 게시물 존재 여부와 마지막 갱신 시각을 조회한다.
- Steam Workshop 설치 사본을 요구하지 않는다. 로컬 Mods 폴더의 Git 저장소에서 origin을 fetch한 뒤 로컬 HEAD 및 upstream 커밋 시각을 Steam 게시물의 time_updated와 비교한다.
- GitHub upstream 커밋이 Workshop 갱신보다 늦더라도 설정된 유예 시간 안이면 GITHUB SYNC GRACE PERIOD로 표시하고 업로드 누락 경고를 보류한다. 유예 시간을 초과하면 업로드 누락 의심으로 표시한다.
- 로컬 커밋만 최신이거나 배포 대상 파일에 미커밋 변경이 있으면 GitHub에 아직 반영되지 않은 변경일 수 있으므로 별도로 경고한다.
- 유예 시간은 검사 스크립트와 같은 폴더의 `CheckModsBuild.settings.json`에서 설정한다. `WorkshopGitHubGracePeriodHours` 기본값은 72(3일)이며, 0으로 설정하면 유예 없이 즉시 비교한다. 허용 범위는 0~8760시간이다. 설정 파일이 없거나 값이 잘못되면 기본값 72시간을 사용한다.
- 설정 파일은 로컬 사용자 설정이므로 미커밋 배포 파일 검사에서 제외한다.
- .gitattributes, .gitignore, README, CHANGELOG, AI_WORK_GUIDE, Build.bat, 검사 스크립트, Source, bin, obj, packages, node_modules 및 About/PublishedFileId.txt 같은 개발용 파일은 미커밋 배포 변경 검사에서 제외한다.
- Git 저장소가 아니거나 origin/upstream을 확인할 수 없으면 최신 여부를 판정하지 않는다. Steam API 오류, 게시물 접근 제한, 갱신 시각 누락도 별도 상태로 표시한다.
- 이 검사는 읽기 전용이다. Workshop 항목 생성·업로드·다운로드·구독·업데이트를 수행하지 않는다.

**판정 한계:** Git 커밋 시각과 Workshop 갱신 시각의 비교 및 유예 시간은 업로드 누락 가능성을 추정하는 휴리스틱이다. 유예 기간 내 상태는 오류가 확정된 것이 아니라 GitHub 반영을 기다리는 안내다. Steam 공개 API는 게시물 메타데이터와 갱신 시각을 제공하지만, 여러 파일로 구성된 Workshop 모드의 원격 파일 전체를 직접 해시 비교하지 않으므로 실제 파일 동일성을 증명하지 않는다.

Steam API 참고: https://partner.steamgames.com/doc/webapi/ISteamRemoteStorage#GetPublishedFileDetails


### 프로젝트 파일 경로 확인

프로젝트 파일 이름과 폴더 위치는 고정하지 않는다. 검사기는 각 모드 루트의 **Build.bat**을 읽어 **dotnet build** 명령의 C# 프로젝트 경로를 확인한다. **%~dp0**, **set**으로 선언한 변수, **%PROJECT%**, **%MOD_ROOT%** 같은 변수 별칭을 해석하며, 루트 Build.bat에서 **call**로 실행하는 하위 Build.bat도 따라가서 검사한다.

다음과 같은 경로 지정 방식을 인정한다.

    dotnet build "Source\LillyExample.csproj" --configuration Release
    set "MOD_ROOT=%~dp0"
    set "PROJECT=%MOD_ROOT%Mod\LillyExample.csproj"
    dotnet build "%PROJECT%" -c Release

프로젝트 파일은 모드 루트 안에 있으면 되며 **Source/** 바로 아래로 제한하지 않는다. Source 내부의 중첩 폴더, Mod 폴더, 프로젝트 전용 하위 폴더, 모드 루트의 프로젝트 파일을 허용한다. 단, Build.bat이 지정하는 실제 파일이 존재해야 하고 모드 루트 바깥을 가리키면 안 된다.

### 검사 항목

- C# 프로젝트가 포함된 실제 모드 패키지의 루트 Build.bat 및 About/About.xml 존재 여부
- 루트 Build.bat이 지정한 프로젝트와 call로 연결한 하위 빌드 스크립트의 프로젝트 경로
- 프로젝트 경로의 변수 별칭, %~dp0, 중첩 폴더 및 실제 csproj 파일 존재 여부
- dotnet build 명령의 Release 구성 지정 여부
- 프로젝트의 TargetFramework가 net10.0인지 여부
- 프로젝트 출력 경로가 루트 또는 버전별 Assemblies 폴더를 가리키는지 여부. Assemblies 폴더가 모드 루트에 반드시 있어야 하는 것은 아니다.
- net10.0 빌드 결과에 net10.0 폴더가 추가되지 않도록 AppendTargetFrameworkToOutputPath=false가 지정되어 있는지 여부
- Assembly-CSharp.dll의 HintPath 존재 여부. GameRoot, RimWorldDir, GameDir 등 MSBuild 속성 이름은 제한하지 않는다.
- 프로젝트가 Harmony를 참조하는 경우 Harmony 3.0 / RimWorld 1.7의 2009463077/1.7/Assemblies/0Harmony.dll 경로 사용 여부
- 금지된 RimWorldWin64_Data/Managed, UnityEngine.CoreModule.dll 참조 및 드라이브 문자 절대경로 하드코딩 여부

**.NET SDK 버전 확인 구문은 검사 필수 항목이 아니다.** dotnet --list-sdks 또는 findstr를 Build.bat에 작성하지 않아도 SDK 검사 때문에 제외되지 않는다. Build.bat은 실제 실행하지 않으며 dotnet build도 호출하지 않는다.

### 빌드 결과 최신 여부 확인

프로젝트 설정 검사가 끝나면 Build.bat에 지정된 각 프로젝트의 Release DLL 출력 경로를 확인하고, DLL과 프로젝트 입력 파일의 마지막 수정 시각을 비교한다. DLL이 없거나 입력 파일이 DLL보다 나중에 수정되었다면 빌드하지 않은 상태로 판단한다.

- DLL 출력 경로는 프로젝트의 Release OutputPath 및 AssemblyName을 사용해 계산한다. 프로젝트의 1.7/Assemblies 같은 버전별 출력 경로도 대상이 된다.
- 비교 입력에는 프로젝트 폴더의 .cs, .csproj, .props, .targets, .resx 파일과 상위 폴더의 Directory.Build.props, Directory.Build.targets를 포함한다. Compile Include로 프로젝트 폴더 밖의 파일을 직접 지정한 경우에도 해당 파일을 확인한다.
- bin, obj, .git, packages, node_modules 폴더는 입력 파일 검색에서 제외한다.
- 출력 상태는 프로젝트별로 표시한다.
  - BUILD REQUIRED: Release DLL이 없거나, 확인 대상 입력 파일 중 DLL보다 최근에 수정된 파일이 있음
  - BUILD UP TO DATE: Release DLL이 모든 확인 대상 입력 파일보다 최신임
  - BUILD STATUS UNKNOWN: 출력 경로나 DLL 이름을 계산할 수 없어 비교할 수 없음

**이 검사는 파일 수정 시각을 이용한 추정 검사이며 실제 컴파일 결과를 증명하지 않는다.** 파일 내용이 바뀌어도 수정 시각이 과거로 유지되거나, 프로젝트 폴더 밖의 와일드카드/외부 빌드 스크립트가 입력을 추가하는 경우에는 변경을 놓칠 수 있다. 반대로 빌드 후 소스 파일을 복사하면서 수정 시각이 갱신되면 다시 빌드가 필요하다고 표시될 수 있다. 실제 빌드 여부는 사용자가 Build.bat을 실행해 확인해야 한다.

XML 전용 모드, 빌드 대상 C# 프로젝트가 없는 모드, About/ 및 Assemblies/가 없는 소스 전용 라이브러리·도구 저장소는 C# 모드 패키지 검사 대상에서 제외한다. C# 프로젝트가 포함된 모드 패키지는 기준과 맞지 않는 항목이 있으면 확인 필요 목록에 이유를 표시한다.

검사기는 Build.bat 또는 dotnet build를 실행하지 않으며 실제 C# 컴파일 성공 여부나 게임 실행 여부를 확인하지 않는다. 프로젝트 설정 통과와 BUILD UP TO DATE는 서로 다른 결과다. Git 확인은 프로젝트 설정 검사와 무관하게 Mods 바로 아래 모든 폴더에 대해 시도하며, 실제 커밋 비교는 Git 저장소로 복제된 폴더에 대해서만 가능하다.

### Git 원격 저장소 변경 확인

프로젝트 설정 검사 통과 여부와 관계없이 Mods 바로 아래의 **모든 폴더**에서 Git 명령을 사용해 원격 변경 사항을 확인한다. 이 검사는 프로젝트 파일이나 Build.bat의 존재 여부보다 먼저 실행한다.

1. 해당 모드 폴더가 Git 작업 트리인지 확인한다.
2. `origin` 원격에 `git fetch --quiet origin`을 실행해 원격 추적 정보만 갱신한다.
3. 현재 브랜치의 upstream을 기준으로 로컬 HEAD와 원격 브랜치의 커밋 차이를 비교한다.
4. 원격에만 존재하는 커밋이 있으면 `GIT PULL AVAILABLE`과 함께 개수를 표시한다. 없으면 `GIT UP TO DATE`를 표시한다.

**중요:** `git pull`, merge, rebase, reset은 실행하지 않는다. 작업 파일은 변경하지 않으며, `fetch`로 `.git` 내부의 원격 추적 정보만 갱신한다. 사용자가 결과를 확인한 뒤 직접 pull 여부를 결정한다.

- Git이 없거나 폴더가 Git 저장소가 아니면 `GIT CHECK UNAVAILABLE`로 표시한다. ZIP 또는 Steam 창작마당으로 설치한 폴더는 일반적으로 Git 저장소가 아니므로 비교할 수 없다. 해당 폴더도 프로젝트 설정 검사에서 제외되더라도 Git 확인은 항상 시도한다.
- `origin` 또는 upstream 추적 브랜치가 없으면 확인 불가로 표시한다.
- 네트워크/인증 오류로 `git fetch`가 실패하면 원격 변경 여부를 판단하지 않는다.
- 로컬 전용 커밋이 있어도 원격에 뒤처진 커밋이 있는지는 별도로 계산한다. 로컬 변경을 덮어쓰거나 업로드하지 않는다.
- 여러 폴더는 Windows PowerShell Runspace Pool을 사용해 최대 8개씩 병렬 검사한다. 콘솔 결과는 이름순으로 출력하며, 동시 실행 개수는 `CheckModsBuild.ps1`의 `$maxParallelGitChecks` 값으로 조정할 수 있다.

### Windows PowerShell 5.1 인코딩 주의

\`CheckModsBuild.ps1\`에는 한글 로그 문자열이 포함되어 있으므로 **UTF-8 BOM 형식**으로 저장해야 한다. Windows PowerShell 5.1은 BOM이 없는 UTF-8 스크립트를 시스템 ANSI 코드 페이지로 해석할 수 있어 한글이 깨질 수 있다. 인코딩을 변경하거나 편집기로 다시 저장할 때는 UTF-8 BOM을 유지한다.

### 검사 범위 및 제한

- 검사 대상 모드 루트는 Mods 폴더 바로 아래의 폴더다. 각 모드 안에서는 csproj 파일을 하위 폴더까지 검색하고, 루트 Build.bat에서 호출하는 하위 빌드 스크립트도 추적한다. Mods 아래에 있는 별도 모드 루트만 재귀적으로 검사하지 않는다.
- README의 표준 구조와 빌드 규칙에 맞지 않는 프로젝트는 의도적으로 제외한다. 제외된 프로젝트는 자동 수정하지 않는다.
- 검사기는 Git fetch와 커밋 비교를 통해 원격에 당겨올 커밋이 있는지만 확인한다. 실제 pull이나 작업 파일 변경은 하지 않는다.
- **컴파일 및 빌드는 의도적으로 수행하지 않는다.** 실제 빌드가 필요한 경우 각 모드의 \`Build.bat\`을 사용자가 별도로 실행한다.

## 5. AI가 코드를 수정할 때 지킬 사항

- 먼저 기존 파일과 프로젝트 구조를 확인하고, 현재 구현을 보존하면서 필요한 부분만 수정한다.
- RimWorld 1.7의 실제 API 및 참조 DLL에 맞춰 작성한다. 존재 여부가 확인되지 않은 클래스, 메서드, 필드, DLL을 지어내지 않는다.
- 빌드 관련 경로는 상대경로를 유지한다. 개인 PC의 드라이브 문자나 사용자별 설치 경로를 커밋하지 않는다.
- 프로젝트의 `AssemblyName`, `RootNamespace`, Harmony ID, About의 패키지 ID가 서로 일관적인지 확인한다.
- 새 파일을 만들거나 파일을 이동하면 프로젝트에서 자동 포함되는 위치인지 확인한다.
- `Build.bat`은 모든 C# 모드 저장소에 포함해야 하는 필수 파일이다. 기존 프로젝트에 파일이 없으면 코드 수정과 함께 반드시 추가하며, "요청하지 않았다"는 이유로 생략하지 않는다.
- 기존 `Build.bat`이 있다면 먼저 내용을 확인한다. 프로젝트 구조와 경로가 유효한 경우 불필요하게 덮어쓰지 말고 유지한다. 없거나 현재 프로젝트와 맞지 않는 경우에만 실제 구조에 맞춰 작성·수정한다.
- 스크립트는 저장소 루트에 두고, 사용자가 별도로 요청하지 않는 한 개인 PC의 드라이브 문자나 계정 경로를 하드코딩하지 않는다. 빌드 대상 프로젝트, 구성(Release), 출력 DLL 경로와 사전 참조 검사를 실제 프로젝트 설정에 맞춘다.
- 수정 후 가능한 경우 반드시 저장소 루트의 `Build.bat`을 실행해 빌드하고, 실행하지 못했다면 그 사실과 미검증 항목을 명시한다. 명령줄 빌드만 성공했더라도 `Build.bat` 누락을 정당화하지 않는다.
- 요청하지 않은 기능, 의존성, 파일 삭제, 대규모 구조 변경을 추가하지 않는다.
- 코드 변경과 함께 필요한 번역, About 정보, 빌드 설정도 확인한다.

### About.xml 설명 작성 및 GitHub README 안내

- `About/About.xml`의 **`<description>...</description>` 안의 설명 내용은 UTF-8 기준 8,000바이트 이하**로 작성한다. 제한 대상은 About.xml 파일 전체가 아니라 시작·종료 태그 사이의 텍스트다.
- 한글, 영문, 공백, 줄바꿈, URL 등 설명 안의 모든 문자를 UTF-8 바이트로 계산한다. 한글은 글자 수와 바이트 수가 다르므로 글자 수로 제한을 판단하지 않는다.
- 설명을 짧은 소개 몇 줄로만 축약하지 않는다. **8,000바이트 한도 안에서 모드가 제공하는 기능을 가능한 한 자세하고 구체적으로 설명한다.** 공간이 남는다면 사용자가 알아야 할 기능을 누락하지 말고 설명에 포함한다.
- 실제 구현과 저장소 문서에서 확인되는 내용을 바탕으로 작성한다. 모드의 목적, 주요 기능, 기능별 동작 방식, 사용자 조작 방법, 설정 항목과 효과, 자동 처리 조건, 적용 대상과 제외 대상, 호환성·의존성, 주의사항 및 알려진 제한을 해당 모드에 맞게 구체적으로 설명한다. 존재하지 않는 기능이나 확인되지 않은 동작을 추측해 쓰지 않는다.
- 8,000바이트 안에 모든 세부사항을 담기 어렵다면 사용자가 모드를 이해하고 기본 기능을 사용하는 데 필요한 설명을 About에 우선 작성한다. **8,000바이트를 초과하는 추가 세부 설명, 자세한 예시, 전체 설정 설명 및 보충 문서는 해당 모드의 GitHub README에 작성하고 About에서 README를 읽도록 안내한다.** README를 안내한다는 이유로 About 설명에 넣을 수 있는 주요 기능 설명까지 불필요하게 생략하지 않는다.
- README 안내와 소스 저장소 링크는 **하나의 링크로 통합해 한 번만** 작성한다. 형식은 `More details &amp; source code: https://github.com/<소유자>/<저장소>#readme`이다. 이 링크 하나로 상세 README와 해당 모드의 GitHub 소스 저장소에 접근할 수 있다.
- `More details:`와 `Source code:`를 각각 별도 줄에 작성하거나 같은 저장소 URL을 중복해서 넣지 않는다. `<url>` 태그가 있더라도 설명 안의 통합 링크를 생략하지 않는다.
- 링크에는 현재 작업 중인 모드의 실제 GitHub 저장소 주소를 사용한다. 템플릿 저장소나 다른 모드의 주소를 복사하지 않는다. 저장소 주소를 확인할 수 없으면 추측하지 말고 실제 저장소를 먼저 확인한다.
- 설명을 작성하거나 수정한 후에는 `<description>` 내부 텍스트만 UTF-8 기준으로 계산해 8,000바이트 이하인지 검증한다. 한도를 초과하면 핵심 설명을 무작정 삭제하지 말고, 보충 내용 중 상세 예시·부가 설명을 README로 옮긴 뒤 다시 측정한다.
- 한도 내에서 실제 기능 설명이 충분히 구체적인지도 검토한다. 단순히 바이트 제한을 통과했다는 이유만으로 설명이 완성되었다고 판단하지 않는다.

예시:

```xml
<description>모드의 목적과 주요 기능을 구체적으로 설명합니다.
기능별 동작, 사용 방법, 설정 항목과 적용 조건을 설명합니다.
추가 세부 설명과 전체 사용법은 README를 참고하세요.
More details &amp; source code: https://github.com/RimWorldLilly/MyMod#readme</description>
```

### 모드 옵션 메뉴 항목의 아이콘

- RimWorld의 **Options > Mod Settings(모드 옵션)** 목록에 새 모드 옵션 항목을 추가할 때는 모드 이름 앞에 표시되는 아이콘으로 [`Textures/Lilly_64.png`](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Textures/Lilly_64.png)를 반드시 사용한다.
- 아이콘 원본은 위 링크의 이미지를 그대로 사용한다. 임의로 다른 아이콘을 선택하거나 별도 디자인으로 대체하지 않는다.
- 게임은 GitHub URL에서 이미지를 직접 불러오지 않으므로, 해당 이미지 파일을 작업 대상 모드 저장소의 `Textures/Lilly_64.png`에 포함하고 모드의 로컬 텍스처 경로로 참조한다. 템플릿 저장소에 대한 런타임 의존성을 추가하지 않는다.
- 작업 대상 모드에 동일한 이미지가 이미 있다면 중복 복사하지 말고 기존 파일을 재사용한다. 경로의 대소문자와 폴더 구조를 유지한다.
- 모드 옵션 메뉴 항목을 실제로 추가하거나 UI 코드를 수정한 뒤에는 옵션 목록에서 아이콘이 모드 이름 왼쪽에 정상 표시되는지 확인한다. 아이콘을 표시할 수 없는 별도 제약이 있다면 임의의 대체 이미지를 쓰지 말고 원인을 보고한다.

### 게임 소스 코드 참고

- 게임 내부 동작을 확인하거나 패치 대상을 분석하는 등 **게임 소스 코드가 필요하면** [RimWorldLib의 Assembly-CSharp 소스](https://github.com/RimWorldLilly/RimWorldLib/tree/main/Assembly-CSharp)를 참고한다.
- 소스에서 확인한 타입·메서드·필드와 실제 RimWorld 1.7 참조 DLL의 API가 일치하는지 확인한다. 소스 코드만으로 현재 빌드 환경에 존재한다고 단정하지 않는다.


## 6. About.xml 버전 관리 — 반드시 버전 갱신

**모드의 내용을 변경하는 모든 작업에서는 `About/About.xml`의 `<modVersion>`을 반드시 갱신한다.** 코드만 수정했더라도, XML/번역/설정/문서/빌드 파일만 수정했더라도 예외가 없다. 사용자가 별도로 요청하지 않았다는 이유로 버전 갱신을 생략하지 않는다.

### 버전 형식과 누적 커밋 수 규칙

- 버전 형식은 `주버전.부버전.패치버전`의 3단계 숫자 형식(`MAJOR.MINOR.PATCH`)을 사용한다.
- **패치 버전(`PATCH`)은 해당 모드 저장소의 기본 브랜치에 누적된 전체 커밋 수와 반드시 일치시킨다.** 임의의 숫자, 날짜, 빌드 번호 또는 이번 작업에서 추가한 커밋 수만 사용하지 않는다.
- 누적 커밋 수는 저장소의 최초 커밋부터 현재 기본 브랜치 HEAD까지 도달 가능한 전체 커밋 수다. 병합 커밋도 포함한다. 로컬 저장소에서는 다음 명령으로 확인한다.

```bash
git rev-list --count HEAD
```

- 버전 값을 정할 때는 **이번 변경을 커밋한 뒤의 최종 누적 커밋 수**를 사용한다. 아직 커밋 전이라면 현재 수에 이번 작업에서 생성할 커밋 수를 더해 계산하고, 커밋 후 다시 확인한다.
- 한 작업에서 여러 커밋을 만들었다면 마지막 커밋까지 포함한 최종 누적 수로 `PATCH`를 맞춘다. 버전 갱신 이후 추가 커밋으로 숫자가 달라졌다면 `About.xml`을 다시 수정해 일치시킨다.
- 기본 브랜치의 전체 이력을 확인할 수 없는 얕은 복제(shallow clone) 상태라면 그 상태의 숫자를 최종값으로 사용하지 않는다. 전체 이력을 가져오거나 GitHub 저장소의 전체 커밋 수를 확인한다.
- **기능을 추가하거나 제거하면 `MINOR`를 반드시 1 증가시킨다.** 사용자에게 제공되는 게임 내 기능, 옵션, 명령, 동작 등을 새로 추가하거나 제거하는 변경이 대상이다. 기능의 단순 버그 수정·내부 리팩터링·문서 정리는 기능 추가/제거로 보지 않는다.
- `MAJOR`는 호환성을 깨는 대규모 변경 등 기존 버전 정책에 따라 관리한다. `MINOR`는 기능 추가·제거가 있을 때 증가시키며, 그 외 변경에서는 기존 값을 유지한다. 버전을 임의로 초기화하거나 낮추지 않는다. 어떤 경우에도 `PATCH`는 누적 커밋 수 규칙을 우선한다.

예를 들어 최종 누적 커밋 수가 137이고 기존 주·부 버전이 `1.4`라면 다음과 같이 작성한다.

```xml
<modVersion IgnoreIfNoMatchingField="True">1.4.137</modVersion>
```

### 작업 완료 전 버전 확인

- [ ] 수정 대상 모드의 `About/About.xml`이 존재하는지 확인했다.
- [ ] `<description>` 내부 설명 내용만 UTF-8 기준으로 계산해 8,000바이트 이하인지 확인했다. (파일 전체 크기가 아님)
- [ ] About 설명이 한도 안에서 주요 기능, 동작 방식, 사용법 및 해당 모드의 설정·주의사항을 충분히 자세히 설명하는지 검토했다.
- [ ] 8,000바이트를 넘는 보충 세부사항은 해당 모드의 GitHub README에 작성하고 About에서 README를 안내했다.
- [ ] `<description>`에 README와 소스 저장소를 함께 가리키는 통합 링크가 한 번만 포함되어 있는지 확인했다. (중복 링크 없음)
- [ ] 모드 옵션 메뉴 항목을 추가했다면 `Textures/Lilly_64.png` 아이콘이 모드 이름 앞에 표시되는지 확인했다.
- [ ] `<modVersion>`을 기존 주·부 버전을 유지한 채 갱신했다.
- [ ] 기본 브랜치의 전체 누적 커밋 수를 확인했다.
- [ ] `PATCH`가 이번 작업의 최종 커밋까지 포함한 누적 커밋 수와 정확히 일치한다.
- [ ] 커밋 후 누적 커밋 수와 `About.xml`의 패치 버전을 다시 대조했다.

**이 항목은 Build.bat 확인과 동일한 필수 완료 조건이다.** About 버전을 갱신하지 않았거나 패치 버전이 누적 커밋 수와 다르면 작업 완료로 보고하지 않는다.


## 7. CHANGELOG.txt — 모든 커밋에서 반드시 갱신

**저장소에 변경 사항을 커밋할 때마다 루트의 `CHANGELOG.txt`를 같은 커밋에 반드시 포함한다.** README나 코드만 커밋하고 변경 내역을 다음 커밋으로 미루지 않는다. 커밋 하나에는 그 커밋에서 실제로 반영한 변경 사항을 기록한다.

- `CHANGELOG.txt`가 없으면 반드시 생성한다. 기존 파일이 있으면 기존 기록을 보존하고 최신 항목을 파일 상단에 추가한다.
- 각 항목에는 해당 변경이 반영된 모드 버전과 핵심 변경 내용을 기록한다. 기능 추가, 기능 제거, 개선, 수정, 문서/빌드/설정 변경을 구분해 간결하게 작성한다.
- 여러 변경 사항을 한 커밋에 묶었다면 빠뜨리지 말고 하나의 버전 항목 아래 모두 기록한다. 여러 커밋을 만들었다면 각 커밋마다 해당 커밋의 변경 내용을 각각 기록한다.
- 변경 사항이 문서나 빌드 스크립트뿐이어도 기록한다. 사용자에게 보이는 기능 변경이 없다는 이유로 CHANGELOG 갱신을 생략하지 않는다.
- 변경 내역을 기록하지 않은 커밋은 작업 완료로 간주하지 않는다. About 버전 갱신 및 PATCH 누적 커밋 수 확인과 함께 커밋 전후 체크한다.

권장 형식:

```text
v1.2.35
- [추가] 새로운 게임 내 기능
- [제거] 더 이상 제공하지 않는 기능
- [수정] 기존 기능의 오류 수정
- [문서] README 및 작업 지침 갱신

v1.2.34
- 이전 변경 내역
```

### 작업 완료 전 CHANGELOG 확인

- [ ] 모든 커밋에 해당 커밋의 변경 내역이 `CHANGELOG.txt`에 함께 포함되어 있다.
- [ ] 기존 변경 기록을 삭제하거나 덮어쓰지 않았다.
- [ ] 최신 버전 항목이 파일 상단에 있고 About의 `<modVersion>`과 일치한다.
- [ ] 기능 추가 또는 제거가 있었다면 MINOR가 1 증가했는지 확인했다.

## 8. AI_WORK_GUIDE.md — 프로젝트별 AI 안내 문서

**모든 모드 저장소에는 루트에 `AI_WORK_GUIDE.md`를 두는 것을 기본으로 한다.** 다른 AI가 프로젝트를 이어서 작업할 때 이 문서를 통해 모드 고유의 구조와 구현 상태를 빠르게 파악할 수 있어야 한다.

- AI는 작업 시작 전에 `AI_WORK_GUIDE.md`와 이 베이스 프로젝트의 `README.MD`를 모두 읽는다. 베이스 공통 규칙의 원본은 [RimWorldModBase README.MD](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/README.MD)다.
- `README.MD`에는 모든 모드에 공통인 환경·경로·빌드·버전·CHANGELOG 규칙을 둔다. `AI_WORK_GUIDE.md`에는 프로젝트 개요, PackageId, 실제 폴더 및 핵심 파일, 주요 기능의 구현 위치, 프로젝트 고유 주의사항, 알려진 문제와 작업 상태를 기록한다.
- 공통 규칙을 `AI_WORK_GUIDE.md`에 복사해 중복 관리하지 않는다. 공통 규칙이 변경되면 베이스 README를 다시 확인한다.
- 새 모드를 만들거나 기존 모드를 인수할 때 파일이 없다면 프로젝트 구조와 코드를 확인한 뒤 작성한다. 예시나 추측을 실제 구현 사실처럼 기재하지 않는다.
- 기능·구조·의존성·알려진 문제·사용자 확정 설계가 바뀌면 가이드도 같은 작업에서 갱신한다.
- `AI_WORK_GUIDE.md`도 저장소의 관리 대상 문서다. 커밋별 CHANGELOG 기록 및 About 버전 갱신은 이 README의 공통 규칙을 그대로 따른다.

권장 기본 양식은 저장소 루트의 `AI_WORK_GUIDE.md`를 참고한다.

## 9. 참고

- RimWorld 모드 폴더: `RimWorld/Mods/<모드 폴더>/`
- C# 프로젝트 및 소스 코드: `Source/` (개발용 폴더, 게임에 설치되는 모드 폴더가 아님)
- DLL 출력 폴더: `Assemblies/`
- 프로젝트 설정: `Source/<프로젝트명>.csproj`
- 빌드 스크립트: `Build.bat`

