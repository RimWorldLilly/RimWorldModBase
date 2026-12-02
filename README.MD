# RimWorld 모드 템플릿 사용법 (AI 작업 지침)

이 저장소는 **RimWorld 1.7용 C# 모드의 시작 템플릿**이다. AI가 이 저장소를 기반으로 모드를 제작하거나 수정할 때는 아래 지침을 따른다.

## 1. 기본 환경과 경로 규칙

- 대상 게임: RimWorld 1.7
- 빌드 도구: .NET SDK 10
- 프로젝트: `Mod/Mod.csproj`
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
      ├─ Mod/
      │  ├─ Mod.csproj
      │  └─ Source/          <- C# 소스 파일을 두는 위치
      └─ Build.bat
```

현재 `Build.bat`는 모드 루트에서 `..\.. `를 RimWorld 설치 폴더로 사용한다. Harmony는 기본적으로 Steam Workshop의 Harmony 3.0 / RimWorld 1.7 경로를 상대경로로 참조한다. 게임이나 Harmony 설치 위치가 다르면 빌드 전에 스크립트와 프로젝트의 해당 상대경로를 환경에 맞게 수정한다. 경로를 임의의 절대경로로 바꾸지 않는다.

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
- `Mod/Mod.csproj`와 `Build.bat`의 `Assembly-CSharp.dll` 참조는 현재 템플릿의 상대경로 설정을 유지한다. DLL을 찾지 못하면 먼저 실제 설치 폴더와 실행 기준 디렉터리를 확인한다.
- 사용자의 설치 경로에서 DLL 위치가 다르다는 증거가 확인된 경우에만, 사용자에게 확인한 뒤 상대경로 설정을 조정한다. 빌드 오류만으로 `Managed` 경로로 옮기지 않는다.


### 상대경로 변경 금지 및 변경 절차

**템플릿에 이미 설정된 상대경로는 의도된 기준값이며, AI가 임의로 수정해서는 안 된다.** 특히 `Build.bat`, `Mod/Mod.csproj`의 게임 경로·Harmony 경로·빌드 출력 경로를 다른 형태로 바꾸지 않는다.

- 사용자가 명시적으로 경로 변경을 요청하지 않았다면 기존 상대경로를 그대로 유지한다.
- 빌드 오류가 발생해도 경로를 즉시 변경하지 않는다. 먼저 명령이 실행되는 작업 디렉터리, 모드 폴더의 실제 위치, 상대경로가 계산되는 기준 위치, 대상 파일의 존재 여부를 확인한다.
- 현재 템플릿의 폴더 구조와 실행 위치가 유지되고 있다면, 경로를 바꾸는 대신 오류 원인을 찾아 수정한다.
- 경로 변경이 꼭 필요해 보이면 변경 전에 근거를 제시하고 사용자에게 확인한다. 사용자 승인 없이 절대경로로 전환하거나 경로 기준점을 바꾸지 않는다.
- 승인된 경로 변경을 수행할 때도 가능한 한 상대경로를 유지하고, 관련된 모든 설정과 빌드 스크립트가 같은 기준을 사용하는지 함께 확인한다.
- 변경 후에는 수정한 경로, 변경 이유, 확인한 기준 디렉터리와 검증 결과를 보고한다. 실제로 빌드하지 않았다면 성공했다고 말하지 않는다.

## 2. 새 모드로 사용할 때

1. 저장소를 다운로드하거나 복제하고, RimWorld의 `Mods` 폴더 안에 모드 폴더로 둔다.
2. 모드 폴더 이름을 정한다.
3. `Mod/Mod.csproj`에서 `AssemblyName`과 `RootNamespace`를 실제 모드에 맞게 변경한다.
4. 코드의 네임스페이스, 모드 클래스, Harmony ID, About 정보와 패키지 ID도 같은 모드 이름/ID에 맞춘다. 서로 다른 모드의 ID를 복사해 사용하지 않는다.
5. C# 파일을 `Mod` 프로젝트 폴더 안에 추가한다(예: `Mod/Source/`). SDK 스타일 프로젝트이므로 하위 폴더의 `.cs` 파일을 자동 포함하며, 별도 Compile 항목을 나열할 필요가 없다.
6. `Build.bat`를 실행한다. 성공하면 DLL이 `Assemblies`에 생성된다.
7. 빌드 실패 시 오류를 확인하고 필요한 코드나 상대경로만 수정한다. 빌드 성공 여부를 실제 실행 결과 없이 단정하지 않는다.

## 3. 빌드

Windows에서 모드 루트의 `Build.bat`를 실행한다. 스크립트는 .NET SDK 10을 확인하고, 게임 DLL과 Harmony DLL이 있는지 검사한 다음 Release 빌드를 수행한다.

명령 프롬프트에서 직접 빌드할 경우:

```bat
dotnet build "Mod\Mod.csproj" --configuration Release --nologo /p:GameRoot="..\.." /p:HarmonyPath="..\..\..\..\workshop\content\294100\2009463077\1.7\Assemblies\0Harmony.dll"
```

직접 실행할 때도 현재 디렉터리를 모드 루트로 둔다. 일반적으로는 경로 검사와 종료 코드 처리가 포함된 `Build.bat` 사용을 권장한다.

## 4. AI가 코드를 수정할 때 지킬 사항

- 먼저 기존 파일과 프로젝트 구조를 확인하고, 현재 구현을 보존하면서 필요한 부분만 수정한다.
- RimWorld 1.7의 실제 API 및 참조 DLL에 맞춰 작성한다. 존재 여부가 확인되지 않은 클래스, 메서드, 필드, DLL을 지어내지 않는다.
- 빌드 관련 경로는 상대경로를 유지한다. 개인 PC의 드라이브 문자나 사용자별 설치 경로를 커밋하지 않는다.
- 프로젝트의 `AssemblyName`, `RootNamespace`, Harmony ID, About의 패키지 ID가 서로 일관적인지 확인한다.
- 새 파일을 만들거나 파일을 이동하면 프로젝트에서 자동 포함되는 위치인지 확인한다.
- 수정 후 가능한 경우 `Build.bat`으로 빌드하고, 실행하지 못했다면 그 사실과 미검증 항목을 명시한다.
- 요청하지 않은 기능, 의존성, 파일 삭제, 대규모 구조 변경을 추가하지 않는다.
- 코드 변경과 함께 필요한 번역, About 정보, 빌드 설정도 확인한다.

### 게임 소스 코드 참고

- 게임 내부 동작을 확인하거나 패치 대상을 분석하는 등 **게임 소스 코드가 필요하면** [RimWorldLib의 Assembly-CSharp 소스](https://github.com/RimWorldLilly/RimWorldLib/tree/main/Assembly-CSharp)를 참고한다.
- 소스에서 확인한 타입·메서드·필드와 실제 RimWorld 1.7 참조 DLL의 API가 일치하는지 확인한다. 소스 코드만으로 현재 빌드 환경에 존재한다고 단정하지 않는다.

## 5. 참고

- RimWorld 모드 폴더: `RimWorld/Mods/<모드 폴더>/`
- DLL 출력 폴더: `Assemblies/`
- 프로젝트 설정: `Mod/Mod.csproj`
- 빌드 스크립트: `Build.bat`

이 문서는 AI 작업을 위한 템플릿 사용 지침이다. 실제 모드의 기능 명세나 게임 API 문서를 대신하지 않는다.
