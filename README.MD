# RimWorld 모드 템플릿 사용법 (AI 작업 지침)

이 저장소는 **RimWorld 1.7용 C# 모드의 시작 템플릿**이다. AI가 이 저장소를 기반으로 모드를 제작하거나 수정할 때는 아래 지침을 따른다.

> **필수 규칙 — Build.bat 누락 금지**
>
> RimWorld C# 모드 저장소에는 사용자가 바로 실행할 수 있는 빌드 스크립트가 반드시 포함되어야 한다. 별도 요청이 없어도 `Build.bat`은 선택 사항이 아니다. 새 모드를 만들거나 기존 모드를 정리·이전·수정할 때 저장소 루트에 `Build.bat`이 존재하는지 먼저 확인한다. 파일이 없다면 해당 프로젝트 구조와 출력 경로에 맞는 파일을 새로 작성해 저장소에 추가한다. 빌드 명령을 문서에 적는 것만으로 대체할 수 없다.

## 1. 기본 환경과 경로 규칙

- 대상 게임: RimWorld 1.7
- 빌드 도구: .NET SDK 10
- 프로젝트: `Source/Mod.csproj`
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

현재 `Build.bat`와 `Source/Mod.csproj`는 **서로 다른 기준 디렉터리**에서 상대경로를 계산한다. 이 차이를 혼동하면 게임 DLL과 Harmony DLL을 모두 찾지 못하는 빌드 오류가 발생한다. 아래의 [상대경로 기준 디렉터리와 MSBuild 주의사항](#상대경로-기준-디렉터리와-msbuild-주의사항)을 반드시 확인한다.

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
- `Source/Mod.csproj`와 `Build.bat`의 `Assembly-CSharp.dll` 참조는 현재 템플릿의 상대경로 설정을 유지한다. DLL을 찾지 못하면 먼저 실제 설치 폴더와 실행 기준 디렉터리를 확인한다.
- 사용자의 설치 경로에서 DLL 위치가 다르다는 증거가 확인된 경우에만, 사용자에게 확인한 뒤 상대경로 설정을 조정한다. 빌드 오류만으로 `Managed` 경로로 옮기지 않는다.

### 상대경로 기준 디렉터리와 MSBuild 주의사항

**중요: `Build.bat`에서 계산한 상대경로를 그대로 `dotnet build /p:GameRoot=..` 또는 `/p:HarmonyPath=..`로 넘기지 않는다.** 이것은 반복해서 발생하기 쉬운 경로 오류다.

동일한 `..\..` 문자열이어도 기준 디렉터리가 다르면 전혀 다른 위치를 가리킨다.

| 위치 | 상대경로 기준 |
|---|---|
| `Build.bat` 안의 `GAME_ROOT=..\..` | `cd /d "%~dp0"`로 이동한 **모드 루트** |
| `Source/Mod.csproj`의 `HintPath` | 기본적으로 **프로젝트 파일이 있는 Source 폴더** |
| `$(MSBuildProjectDirectory)` | `Source/Mod.csproj`가 있는 디렉터리의 절대경로 |

예를 들어 모드가 `RimWorld/Mods/MyMod/`에 설치된 경우:

- `Build.bat`의 작업 디렉터리는 `RimWorld/Mods/MyMod/`이고, 여기서 `..\..`는 `RimWorld/`를 가리킨다.
- 프로젝트 디렉터리는 `RimWorld/Mods/MyMod/Source/`다. 여기서 `..\..`는 `RimWorld/Mods/`를 가리킬 뿐, 게임 루트가 아니다.
- 따라서 배치 파일에서 사용하는 `GAME_ROOT=..\..` 값을 프로젝트에 그대로 넘기면 `Assembly-CSharp.dll`을 `RimWorld/Mods/Assembly-CSharp.dll`에서 찾는 식으로 경로가 잘못 계산될 수 있다.

**권장 구성**

`Source/Mod.csproj`에서 프로젝트 디렉터리를 기준으로 게임 루트를 계산한다.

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

**템플릿에 이미 설정된 상대경로는 의도된 기준값이며, AI가 임의로 수정해서는 안 된다.** 특히 `Build.bat`, `Source/Mod.csproj`의 게임 경로·Harmony 경로·빌드 출력 경로를 다른 형태로 바꾸지 않는다.

- 사용자가 명시적으로 경로 변경을 요청하지 않았다면 기존 상대경로를 그대로 유지한다.
- 빌드 오류가 발생해도 경로를 즉시 변경하지 않는다. 먼저 명령이 실행되는 작업 디렉터리, 모드 폴더의 실제 위치, 상대경로가 계산되는 기준 위치, 대상 파일의 존재 여부를 확인한다.
- 현재 템플릿의 폴더 구조와 실행 위치가 유지되고 있다면, 경로를 바꾸는 대신 오류 원인을 찾아 수정한다.
- 경로 변경이 꼭 필요해 보이면 변경 전에 근거를 제시하고 사용자에게 확인한다. 사용자 승인 없이 절대경로로 전환하거나 경로 기준점을 바꾸지 않는다.
- 승인된 경로 변경을 수행할 때도 가능한 한 상대경로를 유지하고, 관련된 모든 설정과 빌드 스크립트가 같은 기준을 사용하는지 함께 확인한다.
- 변경 후에는 수정한 경로, 변경 이유, 확인한 기준 디렉터리와 검증 결과를 보고한다. 실제로 빌드하지 않았다면 성공했다고 말하지 않는다.

## 2. 새 모드로 사용할 때

1. 저장소를 다운로드하거나 복제하고, RimWorld의 `Mods` 폴더 안에 모드 폴더로 둔다.
2. 모드 폴더 이름을 정한다.
3. `Source/Mod.csproj`에서 `AssemblyName`과 `RootNamespace`를 실제 모드에 맞게 변경한다.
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

## 4. AI가 코드를 수정할 때 지킬 사항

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

### 게임 소스 코드 참고

- 게임 내부 동작을 확인하거나 패치 대상을 분석하는 등 **게임 소스 코드가 필요하면** [RimWorldLib의 Assembly-CSharp 소스](https://github.com/RimWorldLilly/RimWorldLib/tree/main/Assembly-CSharp)를 참고한다.
- 소스에서 확인한 타입·메서드·필드와 실제 RimWorld 1.7 참조 DLL의 API가 일치하는지 확인한다. 소스 코드만으로 현재 빌드 환경에 존재한다고 단정하지 않는다.


## 5. About.xml 버전 관리 — 반드시 버전 갱신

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
- [ ] `<modVersion>`을 기존 주·부 버전을 유지한 채 갱신했다.
- [ ] 기본 브랜치의 전체 누적 커밋 수를 확인했다.
- [ ] `PATCH`가 이번 작업의 최종 커밋까지 포함한 누적 커밋 수와 정확히 일치한다.
- [ ] 커밋 후 누적 커밋 수와 `About.xml`의 패치 버전을 다시 대조했다.

**이 항목은 Build.bat 확인과 동일한 필수 완료 조건이다.** About 버전을 갱신하지 않았거나 패치 버전이 누적 커밋 수와 다르면 작업 완료로 보고하지 않는다.


## 6. CHANGELOG.txt — 모든 커밋에서 반드시 갱신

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

## 7. AI_WORK_GUIDE.md — 프로젝트별 AI 안내 문서

**모든 모드 저장소에는 루트에 `AI_WORK_GUIDE.md`를 두는 것을 기본으로 한다.** 다른 AI가 프로젝트를 이어서 작업할 때 이 문서를 통해 모드 고유의 구조와 구현 상태를 빠르게 파악할 수 있어야 한다.

- AI는 작업 시작 전에 `AI_WORK_GUIDE.md`와 이 베이스 프로젝트의 `README.MD`를 모두 읽는다. 베이스 공통 규칙의 원본은 [RimWorldModBase README.MD](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/README.MD)다.
- `README.MD`에는 모든 모드에 공통인 환경·경로·빌드·버전·CHANGELOG 규칙을 둔다. `AI_WORK_GUIDE.md`에는 프로젝트 개요, PackageId, 실제 폴더 및 핵심 파일, 주요 기능의 구현 위치, 프로젝트 고유 주의사항, 알려진 문제와 작업 상태를 기록한다.
- 공통 규칙을 `AI_WORK_GUIDE.md`에 복사해 중복 관리하지 않는다. 공통 규칙이 변경되면 베이스 README를 다시 확인한다.
- 새 모드를 만들거나 기존 모드를 인수할 때 파일이 없다면 프로젝트 구조와 코드를 확인한 뒤 작성한다. 예시나 추측을 실제 구현 사실처럼 기재하지 않는다.
- 기능·구조·의존성·알려진 문제·사용자 확정 설계가 바뀌면 가이드도 같은 작업에서 갱신한다.
- `AI_WORK_GUIDE.md`도 저장소의 관리 대상 문서다. 커밋별 CHANGELOG 기록 및 About 버전 갱신은 이 README의 공통 규칙을 그대로 따른다.

권장 기본 양식은 저장소 루트의 `AI_WORK_GUIDE.md`를 참고한다.

## 8. 참고

- RimWorld 모드 폴더: `RimWorld/Mods/<모드 폴더>/`
- C# 프로젝트 및 소스 코드: `Source/` (개발용 폴더, 게임에 설치되는 모드 폴더가 아님)
- DLL 출력 폴더: `Assemblies/`
- 프로젝트 설정: `Source/Mod.csproj`
- 빌드 스크립트: `Build.bat`

