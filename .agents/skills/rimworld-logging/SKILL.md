---
name: rimworld-logging
description: Read when adding, porting, configuring, or debugging logging in a RimWorld 1.7 mod, including MyLog wrappers, caller information, colored output, debug filtering, exception logging, or RimLogging compatibility.
---

# RimWorld 1.7 로깅 스킬

## 언제 읽는가

다음 작업에서 이 스킬 전체를 읽는다.

- 새 모드에 공통 \`MyLog.cs\`를 추가하거나 기존 로그 래퍼를 교체할 때
- Message / Warning / Error / Debug 등 로그 종류와 출력 형식을 정할 때
- 모드명, 실제 호출 클래스·메서드·줄 번호, 색상을 표시하거나 호출별로 제어할 때
- \`Settings.onDebug\` 등 모드 설정과 Debug 출력을 연결할 때
- 예외 및 스택 추적, 반복 로그, 성능 문제를 다룰 때
- RimLogging 프레임워크와의 호환성 또는 직접 연동을 검토할 때

빌드까지 수행하면 \`rimworld-build\`를, 버전·CHANGELOG를 갱신하거나 커밋하면 \`rimworld-release-management\`를 함께 읽는다.

## 기준 구현

공통 표준 예제는 [RimWorldModBase/Source/MyLog.cs](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Source/MyLog.cs)다. 구현 전에 대상 저장소의 실제 \`MyLog.cs\`, 호출 위치, \`Settings\`, \`Mod\` 생성자 및 프로젝트 구조를 먼저 확인한다.

### 새 모드에 적용하는 방법

1. 기준 \`Source/MyLog.cs\`를 대상 모드의 소스 폴더에 복사한다.
2. 대상 프로젝트의 네임스페이스와 기존 로그 클래스 이름에 맞춘다. \`LogDisplay\`도 함께 포함한다.
3. 이 파일은 별도 공용 DLL로 빌드하지 말고 대상 모드의 어셈블리에 포함한다. 기준 구현의 \`AssemblyName\`은 \`typeof(MyLog).Assembly\`에서 가져오며, RimLogging도 호출 어셈블리를 기준으로 모드 채널을 분류하기 때문이다. 별도 로거 어셈블리로 분리하면 로그에 표시되는 어셈블리명과 자동 분류 결과가 로거 DLL을 가리킬 수 있다.
4. 기존 \`MyLog\` 호출을 검색한다. \`print\`, \`color\`, 호출자 정보 인자, \`SUCC\` / \`FAIL\` / \`ST\` / \`ED\`를 사용하는 곳이 있는지 확인하고 호환성을 유지한다.
5. 모드의 \`Mod\` 생성자 또는 설정이 준비되는 시점에 Debug 설정 공급자를 연결한다.
6. 메시지 종류에 맞는 메서드를 사용하고, 상세 호출 위치가 필요한 경우에만 \`SourceLocation\`을 켠다.

예시:

~~~csharp
using Verse;

namespace ExampleMod
{
    public class ExampleModSettings : Mod
    {
        public ExampleModSettings(ModContentPack content) : base(content)
        {
            MyLog.DebugEnabledProvider = () => Settings.onDebug;
            GetSettings<Settings>();
        }
    }
}
~~~

위 코드는 연결 위치를 보여 주는 예시다. 실제 모드의 Settings 클래스와 초기화 순서에 맞춰 적용한다. \`DebugEnabledProvider\`가 지정되지 않으면 기준 구현은 Debug를 활성화하므로, 설정으로 제어하려는 모드는 반드시 공급자를 연결한다.

## 표준 메서드와 로그 심각도

| 메서드 | 용도 | 실제 Verse.Log 출력 |
|---|---|---|
| \`Debug(text)\` | 설정으로 켜고 끄는 상세 진단 | Message |
| \`Message(text)\` | 일반 진행 정보 | Message |
| \`Warning(text)\` | 복구 가능한 문제 또는 주의 | Warning |
| \`Error(text)\` | 오류 | Error |
| \`Error(exception)\` | 예외 메시지와 스택 추적 | Error |
| \`Success(text)\` | 성공 상태 표시 | Message |
| \`Failure(text)\` | 실패 상태 표시 | Error |
| \`Start(text)\` / \`End(text)\` | 작업 구간 시작·종료 | Message |

\`Debug\`는 별도의 게임 로그 심각도가 아니라 \`Message\` 출력에 설정 필터를 적용한 편의 메서드다. 공급자가 없으면 기본적으로 활성화된다. \`Success\`, \`Start\`, \`End\` 역시 \`Message\`로 남고, \`Failure\`는 \`Error\`로 남는다.

기존 코드의 호환성을 위해 기준 구현은 \`SUCC()\`, \`FAIL()\`, \`ST()\`, \`ED()\` 별칭을 제공한다. 새 코드는 의미가 명확한 \`Success()\`, \`Failure()\`, \`Start()\`, \`End()\`를 사용한다. 예전 \`MyText()\` 직접 호출이 남아 있는지 확인하기 전에는 삭제하지 않는다.

\`print: false\`는 해당 로그 한 건만 생략한다. \`color\` 인자는 \`Colors\` 표시 옵션이 켜진 경우 메시지 색상을 지정하며, 지정하지 않으면 해당 로그 종류의 기본 색상을 사용한다. 일반 \`Message\`는 기본 메시지 색상이 없으므로 색상 태그 없이 출력된다.

## 표시 형식

\`LogDisplay\`는 플래그 열거형이다. 여러 옵션을 비트 OR로 조합할 수 있다.

| 값 | 표시 |
|---|---|
| \`None\` | 접두 정보와 색상 없이 메시지만 출력 |
| \`ModName\` | 모드 어셈블리 이름 |
| \`SourceLocation\` | 호출 클래스, 메서드, 줄 번호 |
| \`Colors\` | 모드명·호출 위치·메시지 색상 |
| \`All\` | \`ModName | SourceLocation | Colors\` |

기준 구현의 메서드별 기본값:

| 메서드 | 모드명 | 호출 위치 | 색상 |
|---|---:|---:|---:|
| Debug | 표시 | 표시 | 적용 |
| Message | 표시 | 생략 | 적용 옵션 사용, 기본 메시지 색은 없음 |
| Warning | 표시 | 표시 | 적용 |
| Error | 표시 | 표시 | 적용 |
| Success | 표시 | 생략 | 적용 |
| Failure | 표시 | 표시 | 적용 |
| Start / End | 표시 | 생략 | 적용 |

모드 전체 기본값은 \`MyLog.DebugDisplay\`, \`MessageDisplay\`, \`WarningDisplay\`, \`ErrorDisplay\`, \`SuccessDisplay\`, \`FailureDisplay\`, \`StartEndDisplay\` 속성에서 바꿀 수 있다. 호출별 \`display:\` 인자는 해당 호출에서 전역 기본값을 덮어쓴다.

~~~csharp
// 모드명과 호출 위치는 표시하지만 색상은 사용하지 않음
MyLog.Warning(
    "Def를 찾을 수 없습니다.",
    display: LogDisplay.ModName | LogDisplay.SourceLocation
);

// 메시지 본문만 표시
MyLog.Message("작업이 시작되었습니다.", display: LogDisplay.None);

// 모드명, 호출 위치, 색상 모두 표시
MyLog.Debug("캐시를 갱신합니다.", display: LogDisplay.All);
~~~

## 호출 위치와 성능

호출 메서드와 줄 번호는 \`CallerMemberName\`, \`CallerLineNumber\`로 받고, 파일 경로는 \`CallerFilePath\`로 받는다. 기준 구현은 \`StackTrace\`에서 \`MyLog\` 외부의 첫 호출 타입을 찾아 실제 클래스명을 얻는다. 타입을 찾지 못하면 파일명(확장자 제외)을 대체값으로 사용한다. 전체 파일 경로는 로그에 출력하지 않는다.

호출 위치가 필요할 때는 StackTrace를 만들어야 하므로 \`SourceLocation\`은 비용이 있다.

- 고빈도 루프, 매 틱 실행되는 코드, 대량 목록 처리에서 호출 위치를 무조건 켜지 않는다.
- 그런 영역에서는 Debug를 기본으로 끄고 필요한 순간에만 활성화하거나, 요약 로그·상태 변화 로그를 사용한다.
- 반복 경고를 매 틱 기록하지 않는다. 원인별로 한 번만 기록하거나 빈도를 제한하는 방식을 검토한다.
- 오류 원인을 추적할 때는 \`Error(exception)\`을 사용해 \`exception.ToString()\`의 전체 스택 추적을 남긴다. \`exception.Message\`만 기록하면 호출 스택이 사라진다.

## RimLogging 호환성

### 기본 권장 방식: Verse.Log 브리지

기준 구현은 \`Verse.Log.Message\`, \`Verse.Log.Warning\`, \`Verse.Log.Error\`만 사용한다. 따라서 RimLogging을 필수 의존성으로 추가하지 않아도 바닐라 로그가 동작한다.

RimLogging이 설치되어 있고 지원되는 Harmony 또는 Concord 캡처 백엔드가 실제로 활성화된 경우, 프레임워크가 \`Verse.Log\` 호출을 포착하고 호출 어셈블리 및 PackageId를 바탕으로 모드별 채널에 분류할 수 있다. 단순 호환을 위해 별도 \`ChannelDef\`, RimLogging API 호출 또는 중복 로그를 추가하지 않는다.

RimLogging 사용 환경에서도 같은 이벤트를 \`Verse.Log\`와 RimLogging API 양쪽으로 보내지 않는다. 중복으로 기록된다.

### 직접 API 연동이 필요한 경우

구조화된 템플릿, 명시적인 컨텍스트 또는 RimLogging 전용 기능이 꼭 필요할 때만 직접 API 연동을 별도 설계한다.

- 의존성 및 로드 순서를 의도적으로 추가할지 결정하고 RimLogging의 현재 README와 API 문서를 다시 확인한다.
- 모드별 채널 그룹을 원하면 기본 \`Log.Info()\`가 사용하는 \`default\` 채널에 의존하지 말고, 실제 PackageId를 사용한 명시적 채널 API를 사용한다.
- 직접 API로 전환한 로그를 기존 \`MyLog\`와 동시에 출력하지 않는다.
- 일회성 경고·오류를 직접 API로 기록할 때는 문자열 키를 사용한다. 바닐라 \`Verse.Log.WarningOnce\` / \`ErrorOnce\`의 정수 키를 모드 간 고유하다고 가정하지 않는다.
- 직접 API 연동은 선택 사항이다. 이 표준 예제의 기본 구현에 필수 의존성을 추가하지 않는다.

일반 게임 로그에 \`UnityEngine.Debug.Log\`나 \`HarmonyLib.FileLog\`를 사용하지 않는다. 전자는 별도 Unity 로그 경로이고, 후자는 Harmony 디버깅용 파일 로그이므로 \`Verse.Log\` 기반 게임 로그를 대체하지 않는다.

참고:
- [RimLogging 저장소와 설치 안내](https://github.com/RimWorks/rimworld-logging-framework)
- [RimLogging의 Verse.Log 호출자 탐색](https://github.com/RimWorks/rimworld-logging-framework/blob/main/Source/RimWorks.RimLogging/Hijack/VerseLogPatchHelpers.cs)
- [모드 어셈블리에서 채널을 결정하는 구현](https://github.com/RimWorks/rimworld-logging-framework/blob/main/Source/RimWorks.RimLogging/Capture/AssemblyChannelMatcher.cs)
- [RimLogging 필터 DSL](https://github.com/RimWorks/rimworld-logging-framework/blob/main/docs/filter-dsl.md)

## 작업 완료 확인

- [ ] 기존 로그 호출과 호출 관계를 조사했다.
- [ ] 기준 MyLog.cs와 LogDisplay를 모드 어셈블리에 포함했다.
- [ ] \`AssemblyName\`이 대상 모드 어셈블리를 가리키는지 확인했다.
- [ ] Debug 설정 공급자를 연결했으며, 공급자가 없는 경우 Debug가 기본 활성화된다는 점을 확인했다.
- [ ] 로그 종류에 맞는 Message / Warning / Error 심각도를 사용했다.
- [ ] 호출 위치 StackTrace가 고빈도 경로에 불필요하게 들어가지 않는지 확인했다.
- [ ] 예외는 필요한 경우 전체 스택 추적으로 기록한다.
- [ ] RimLogging은 선택적 캡처 호환을 우선하고 필수 의존성을 임의로 추가하지 않았다.
- [ ] 바닐라 로그와 RimLogging에 같은 메시지를 중복 기록하지 않는다.
- [ ] 빌드 및 게임 내 로그 확인 여부를 실제 수행 결과대로 보고한다.
