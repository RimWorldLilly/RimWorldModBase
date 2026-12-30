# RimWorld 1.7 모드 템플릿 및 공통 AI 개발 규칙

이 문서는 모든 RimWorld 1.7 모드 저장소에 적용되는 공통 필수 규칙과 작업 진입점이다. 상세 절차는 작업 종류별 SKILL.md로 분리한다.

**조직 내 코드 재사용:** [재사용 코드 카탈로그](docs/REUSABLE-CODE-CATALOG.md)와 [rimworld-reuse-catalog 스킬](.agents/skills/rimworld-reuse-catalog/SKILL.md)을 기준으로 기존 모드의 구현을 조사하고, 다른 모드에서도 활용할 수 있는 기능 변경은 중앙 카탈로그에 함께 반영한다.

## 라이선스 감사 현황

저장소별 적용 결과와 원작 라이선스 예외는 [LICENSE-AUDIT.md](docs/LICENSE-AUDIT.md)를 확인한다. 감사표는 2026-12-25 기준이며, 새 저장소·포크·이식 작업마다 갱신한다.

## AI 작업 시작 순서

1. 대상 모드 저장소 루트의 메인 README.MD 또는 기존 README.md 전체를 읽는다. 저장소 첫 화면을 열었다는 것만으로 README를 읽었다고 간주하지 않는다.
2. 메인 README 최상단에서 프로젝트별 AI_WORK_GUIDE.md와 이 공통 지침의 공식 링크를 확인하고 실제 파일을 연다.
3. 프로젝트별 AI_WORK_GUIDE.md 전체를 읽어 프로젝트 구조, 실제 구현, 사용자 확정 설계 및 주의사항을 파악한다. 파일이 없으면 실제 파일과 코드를 조사해 작성한 뒤 메인 README에 링크한다.
4. 이 문서의 공통 필수 규칙을 확인한다.
5. C# 기능을 새로 구현하거나 기존 코드를 재사용·포팅하려면 [rimworld-reuse-catalog 스킬](.agents/skills/rimworld-reuse-catalog/SKILL.md)과 [재사용 코드 카탈로그](docs/REUSABLE-CODE-CATALOG.md)를 읽고 유사한 기존 구현을 먼저 조사한다.
6. 현재 작업에 해당하는 SKILL.md를 읽는다. 여러 분야의 작업이면 관련 스킬을 모두 읽는다. 모든 스킬을 매번 읽을 필요는 없다.
7. 대상 코드·XML·설정·번역·프로젝트 파일을 실제로 읽고 호출 관계와 관련 파일을 확인한 다음 작업한다.

AI 환경이 스킬을 자동 탐색·로드하지 못하면 .agents/skills/ 아래에서 해당 SKILL.md를 직접 열어 읽는다. 스킬 파일이 존재한다는 이유만으로 자동 로드되었다고 가정하지 않는다. 문서를 읽지 못했다면 읽은 척하거나 내용을 추측하지 말고 접근 실패를 보고한다.

### 모든 모드 저장소의 메인 README 상단 링크

각 모드 저장소 메인 README의 첫 링크 영역에는 다음 두 링크를 반드시 둔다. 제목이나 긴 소개보다 먼저 표시한다. 다국어 문서 링크가 있다면 바로 다음 줄에 둔다.

~~~markdown
[AI 작업 가이드](AI_WORK_GUIDE.md) | [공통 개발 지침](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/README.MD)

[한국어](README.ko.md) | [English](README.en.md)

# 모드 이름
~~~

파일명 대소문자는 저장소에서 실제 사용 중인 경로를 따른다. README.MD와 README.md를 대소문자만 다르게 중복 생성하지 않는다.

## 1. 모든 작업에 적용되는 공통 필수 규칙

### 대상 환경과 경로

- 대상 게임은 RimWorld 1.7이다. 다른 버전의 API, DLL 위치 또는 프로젝트 설정을 근거 없이 가져오지 않는다.
- 빌드 도구는 .NET SDK 10이다.
- 템플릿의 모드 루트는 저장소 루트다. 일반적인 C# 프로젝트와 소스는 Source/에 두지만 실제 프로젝트 파일명과 위치는 저장소에서 확인한다.
- 소스, 프로젝트, 빌드 스크립트에 개인 PC의 드라이브 문자나 계정별 절대경로를 하드코딩하지 않는다. 프로젝트 및 모드 루트의 기준을 확인해 상대경로로 계산한다.

### RimWorld 1.7 참조 DLL

- Assembly-CSharp.dll은 이 템플릿 기준으로 RimWorld 설치 폴더 루트에 있다.
- UnityStubs.dll도 게임 루트 기준 참조 파일로 사용한다.
- Harmony는 Steam Workshop Harmony 3.0 / RimWorld 1.7 경로인 2009463077/1.7/Assemblies/0Harmony.dll을 기준으로 한다.
- RimWorldWin64_Data/Managed/Assembly-CSharp.dll을 기본 경로로 사용하지 않는다.
- 근거 없이 UnityEngine.CoreModule.dll을 추가하지 않는다.
- 참조 오류가 발생하면 DLL의 실제 존재 여부, 작업 디렉터리, 프로젝트 파일 기준 상대경로와 MSBuild 속성 전달을 먼저 확인한다. 경로 오류를 확인하기 전에 using 구문을 삭제하거나 임의 DLL/NuGet 패키지를 추가하지 않는다.
- 상세 절차는 rimworld-development 및 rimworld-build 스킬을 따른다.

### 필수 빌드 파일과 자동 빌드

- 모든 C# 모드 저장소 루트에는 Build.bat이 반드시 있어야 한다. 누락되면 실제 프로젝트 구조와 출력 위치에 맞게 추가한다.
- 기존 Build.bat이 유효하면 불필요하게 덮어쓰지 않는다. 프로젝트 경로, Release 설정, 참조 DLL 사전 검사 및 출력 위치를 확인한다.
- C# 프로젝트 저장소에는 .github/workflows/build.yml도 구성한다. Windows 러너와 .NET SDK 10으로 빌드하고, 성공 및 DLL 생성 여부를 확인한 뒤 생성 모드 DLL만 기존 Assemblies 출력 경로에 커밋한다. Artifact 업로드만으로 대체하지 않는다.
- 빌드 실패 또는 DLL 누락 시 커밋·push하지 않는다. 변경 없는 DLL에 빈 커밋을 만들지 않는다. 참조 DLL, bin, obj, PDB, 로그 등은 커밋 대상에서 제외한다.
- 실제 실행하지 않은 빌드를 성공했다고 보고하지 않는다. 컴파일 성공과 게임 내 실행 테스트는 구분한다.
- 상세 절차는 rimworld-build 스킬을 따른다.

### Git 브랜치 운영 (1인 개발 저장소 필수)

- 이 저장소의 개발·관리는 1인이 수행한다. 따라서 **사용자가 별도로 요청하지 않는 한 작업용 브랜치를 새로 만들지 않는다.**
- 기본 작업 위치는 저장소의 기존 기본 브랜치다. 현재 기본 브랜치가 `main`이면 `main`, `master`이면 `master`에서 직접 수정하고 커밋한다.
- 기능 추가, 버그 수정, 리팩터링, 문서 변경 등 작업 종류를 이유로 `feature/*`, `fix/*`, `work/*` 같은 브랜치를 임의 생성하지 않는다.
- 작업 시작 전에 기본 브랜치, 현재 체크아웃 브랜치, HEAD 및 작업 트리의 미커밋 변경을 확인한다. 기존 변경을 덮어쓰거나 버리지 말고 보존한다.
- 현재 작업 환경이 기본 브랜치가 아니면 기존 브랜치의 변경 사항과 미커밋 상태를 먼저 확인한다. 안전하게 기본 브랜치에서 이어갈 수 없는 경우 임의로 새 브랜치를 만들지 말고 제한 사항을 보고한다.
- 별도 협업·리뷰 절차가 필요하지 않은 1인 저장소에서는 Pull Request와 브랜치 병합 절차를 기본 작업 흐름으로 사용하지 않는다. 기본 브랜치에 직접 반영한다.
- 브랜치 생성이 필요한 경우는 사용자가 명시적으로 요청한 경우뿐이다. 플랫폼 권한이나 정책 때문에 기본 브랜치에 직접 반영할 수 없더라도 임의의 우회 브랜치를 만들지 말고 막힌 이유를 알린다.
- 작업용 임시 브랜치를 만들었다면 작업 완료 시 변경 내용의 반영 여부를 확인하고 정리한다. AI가 만든 임시 브랜치를 사용자에게 직접 찾아 삭제하도록 남기지 않는다.
- 기존에 존재하던 추가 브랜치는 생성 주체와 변경 내용을 확인하지 않고 무조건 삭제하지 않는다. 기본 브랜치와의 차이, 미병합 커밋 및 고유 변경을 확인한 후 사용자가 요청한 범위에서 병합 또는 정리한다.

### 일반적인 코드 수정

- 기존 파일과 프로젝트 구조 및 호출 관계를 먼저 확인하고 현재 구현을 보존하면서 필요한 부분만 수정한다.
- RimWorld 1.7의 실제 API와 참조 DLL에 맞춰 작성한다. 존재 여부가 확인되지 않은 클래스·메서드·필드·Def·DLL을 지어내지 않는다.
- AssemblyName, RootNamespace, Harmony ID, About의 packageId 및 실제 모드 식별자가 일관적인지 확인한다.
- 새 파일의 프로젝트 자동 포함 규칙과 실제 런타임 경로를 확인한다.
- 요청하지 않은 기능, 의존성, 파일 삭제 및 대규모 구조 변경을 임의로 추가하지 않는다.
- 코드 변경과 함께 영향을 받는 XML, 번역, About, 문서 및 빌드 설정을 확인한다.

### ThingCategoryDef 분류와 적용 대상 선택 UI 연결 (필수 Def 규칙)

- **분류 목적을 먼저 구분한다.** `ThingCategoryDef`는 단순한 UI 탭 이름이 아니라 게임의 아이템 분류 체계다. 저장고·운반·아이템 필터 등 게임 내 분류에도 영향을 줄 수 있다. 특정 설정창에서만 항목을 나누려는 목적이라면 `ThingCategoryDef`를 UI 편의만을 위해 무조건 추가하지 않는다.
- 실제 게임에서도 의미가 있는 항목 분류라면 `ThingCategoryDef` 계층을 사용한다. 예를 들어 의류를 상위 그룹으로 두고 의류·악세사리를 하위 그룹으로 나누는 구조를 만들 수 있다. 부모 카테고리와 자식 카테고리의 관계를 명시하고, 항목 Def에는 가장 구체적인 하위 카테고리를 지정한다.
- 설정창이나 프레임워크의 적용 대상 탭이 `ThingDef.thingCategories`를 읽어 분류 목록을 구성하는지 실제 코드를 확인한다. 이 경우 탭 레이아웃의 한계로 단정하지 말고, 해당 Def에 하위 카테고리가 등록되어 있는지, 상위 카테고리만 일괄 지정되어 있는지, 상위 경로를 탐색하는지 확인한다.
- **서로 다른 개념을 혼용하지 않는다.** `ThingCategoryDef`는 아이템 분류, `ApparelLayerDef`는 착용 레이어와 그리기 순서, `BodyPartGroupDef`는 신체 커버 범위, UI 탭은 화면 구성이다. 레이어 이름만으로 의류·악세사리 같은 의미 분류를 추정하거나 서로 대체하지 않는다.
- 공통 추상 Def에 상위 카테고리를 넣으면 모든 자식 Def가 같은 분류로 묶일 수 있다. 하위 유형별 분류가 필요하다면 공통 부모에 불필요한 단일 분류를 지정하지 말고, 적절한 하위 추상 Def 또는 개별 Def에 구체 카테고리를 배치한다. XML Def 상속에서 리스트가 추가·병합·대체되는 실제 동작을 확인하고, 결과 Def의 최종 카테고리를 검증한다.
- 동적으로 생성되거나 런타임에 수정되는 Def도 분류가 일관되게 유지되어야 한다. 런타임 코드가 모든 대상에 상위 카테고리를 무조건 추가해 XML의 하위 분류를 무력화하지 않는지 확인한다. 필요하면 원본 Def 또는 부모 Def의 분류 정보를 기준으로 처리하되, 다른 모드의 `thingCategories`를 삭제·교체하지 않고 모드가 소유한 항목만 중복 없이 추가·수정한다.
- **UI 전용 분류가 필요할 때**는 프레임워크가 제공하는 별도 그룹화·분류 공급자 또는 확장 지점을 사용한다. 해당 API가 없다면 프레임워크 확장 필요성을 기록하고, 실제 저장고 분류를 바꾸는 편법으로 처리하지 않는다.
- 상위·하위 카테고리가 모두 필요한지 확인하고, 부모 카테고리를 항목 Def에 중복으로 직접 등록하지 않는다. 프레임워크가 상위 경로를 계산하는 방식과 게임의 저장고 필터 동작은 별도로 검증한다.
- 분류 변경 후 적용 대상 탭, 선택/해제 상태, 검색, 저장고 필터 및 기존 저장 데이터에서의 호환성을 확인한다. 게임 내에서 확인하지 않았다면 XML 구조 확인만으로 런타임 정상 동작을 단정하지 않는다.

### 바닐라 계층형 카테고리 필터 UI 재사용 (필수 UI/API 규칙)

- 실제 설정 데이터가 `ThingFilter`인 경우에는 자체 카테고리 버튼이나 목록을 만들지 말고, RimWorld가 제공하는 `Verse.ThingFilterUI.DoThingFilterConfigWindow`를 우선 사용한다. 이 메서드는 바닐라 검색, 카테고리 트리의 접힘/펼침, 부모 카테고리의 다중 상태 체크박스 및 항목 체크 UI를 함께 그린다.
- 기본 호출 형태는 다음과 같다. `ThingFilter`와 `ThingFilterUI.UIState`를 창의 필드로 보관하고 매 프레임 새로 생성하지 않는다.

~~~csharp
using Verse;

private readonly ThingFilterUI.UIState filterUiState = new ThingFilterUI.UIState();
private readonly ThingFilter thingFilter = new ThingFilter();

private void DrawThingFilter(Rect rect)
{
    ThingFilterUI.DoThingFilterConfigWindow(
        rect, filterUiState, thingFilter);
}
~~~

- `ThingFilterUI.UIState`는 검색어와 스크롤 위치를 보관한다. 서로 다른 필터 패널은 각각 별도 UIState를 사용한다. 필터 모델 자체도 해당 설정의 소유자가 저장·복원하며, UI 그리기마다 새 `ThingFilter`를 만들지 않는다.
- 상위 필터, 숨길 Def, 숨길 SpecialThingFilterDef, 품질/내구도 범위 등 바닐라 인자를 사용할 때는 실제 요구사항에 필요한 값만 전달한다. API 시그니처와 사용 조건은 현재 대상 RimWorld 버전의 `Assembly-CSharp.dll`에서 확인한다.
- `ThingFilterUI`는 `ThingFilter`를 편집하는 UI이지 모든 종류의 계층 목록을 표시하는 범용 트리 위젯이 아니다. `ThingFilter.SetAllow(ThingCategoryDef, ...)`는 하위 ThingDef와 SpecialThingFilterDef에 대한 허용 상태를 실제 필터 데이터에 반영한다. 단지 탐색 UI를 만들기 위해 가짜 ThingFilter를 만들거나 이 메서드를 호출하지 않는다.
- 카테고리 이름으로 탐색하고 별도 Def/Recipe/Stat 선택 집합을 편집하는 경우에는 실제 `ThingFilter`로 모델을 바꾸지 않는다. Lilly-Framework의 `ModCategoryTreeDrawer`를 우선 사용한다. `ThingCategoryDef` 외의 `StatCategoryDef`, 레시피 분류 또는 자체 분류도 `ModCategoryTreeNode`의 부모 키로 연결할 수 있다.
- `ThingFilterUI`를 사용할 수 없는 독립 모드는 기존 바닐라 `Listing_Tree` / `Listing_TreeThingFilter`의 계층 행 구조를 조사해 같은 조작 흐름을 구현한다. 들여쓰기된 버튼 목록으로 대체하지 않는다. 펼침/접힘 표시에는 바닐라의 작은 Reveal/Collapse disclosure 컨트롤을 사용하고, 카테고리 행은 일반 트리 행으로 유지한다.
- 검색으로 하위 항목이 일치하면 바닐라 UI처럼 필요한 조상 경로를 노출한다. 트리의 펼침 상태는 창별로 보관하고 검색어 변경이나 모드/카테고리 필터 변경으로 초기화하지 않는다.
- `ThingCategoryDef` 트리와 UI 전용 그룹은 별개다. 실제 아이템 분류가 아니라면 편의만을 위해 ThingCategoryDef를 추가하지 말고 프레임워크의 UI 전용 노드 모델을 사용한다.

### 목록 항목의 버튼 스타일 금지 및 선택 목록 패턴 (필수 UI 규칙)

- **항목을 나열하는 목록의 각 행이나 아이템을 버튼 모양으로 렌더링하지 않는다.** `Widgets.ButtonText`, `Widgets.ButtonImage`, 버튼 스타일 스킨 또는 `FloatMenuOption`을 목록 항목마다 반복해 사용하지 않는다. 버튼 다량 생성으로 인한 UI 지연과 불필요한 프레임별 작업을 피한다.
- 일반 선택 목록은 RimWorld 기본 목록 표현을 사용한다. 우선 `Listing_Standard.SelectableDef`와 같이 선택 상태 강조를 제공하는 기본 목록 행을 사용하고, 필요하면 일반 라벨·선택 강조 배경·마우스 오버 강조로 상태를 표현한다. 행 전체 클릭을 지원해도 시각적 형태는 버튼이 아닌 목록 행으로 유지한다.
- 추가, 삭제, 전체 선택/해제, 적용, 취소 등 명령을 실행하는 컨트롤은 목록 바깥의 고정 도구 영역에 둔다. 명령 버튼과 반복 목록 항목을 구분한다.
- 선택 목록은 용도에 따라 아래 체크박스형 또는 아이콘 그리드형 패턴을 사용한다. 서로 다른 패턴을 한 목록에서 불필요하게 혼합하지 않는다.

### 버튼·라벨·검색 컨트롤의 고정 폭 규칙 (필수 UI 규칙)

- **버튼, 토글형 명령 컨트롤, 필터 버튼 및 라벨 열은 고정 폭을 기준으로 배치한다.** 남은 행 너비를 전부 버튼에 할당하거나 버튼 문구 길이에 따라 컨트롤 폭이 계속 달라지는 레이아웃을 사용하지 않는다.
- 동일한 역할의 버튼은 화면과 탭이 달라도 같은 기준 폭·높이를 사용한다. 불가피하게 좁은 창을 지원해야 하면 명시적인 compact 폭을 별도로 정의하고, 각 컨트롤이 임의로 늘어나거나 겹치지 않게 한다.
- 긴 버튼 문구나 라벨은 짧은 표시 문구로 바꾸고, 전체 설명·현재 선택값·주의사항은 해당 컨트롤의 툴팁에 표시한다. 텍스트를 버튼 안에 억지로 넣기 위해 버튼을 길게 늘리지 않는다.
- 라벨은 고정 폭 열 안에서 표시하고, 영역을 넘는 이름은 말줄임표로 처리한다. 원문 전체가 필요한 경우 툴팁으로 확인할 수 있게 한다.
- 단순한 포함/제외, 켜기/끄기, 모드 전환 버튼을 가로줄 전체 폭으로 만들지 않는다. 왼쪽 정렬된 소형 고정 폭 컨트롤로 표시하고 상세 설명은 툴팁을 사용한다.
- 숫자·문자 입력 필드는 목적에 맞는 고정 폭 또는 명시적인 최대 폭을 사용한다. 버튼과 입력 필드를 한 줄에 배치할 수 있으면 별도 두 줄로 분리하지 않는다.
- **검색 영역을 불필요하게 한 줄 전체로 확장하지 않는다.** 검색 라벨, 검색 입력, 보기 필터를 합친 그룹에 고정 폭을 지정한다. 적용 방식·비교 Def·선택 상태 같은 관련 컨트롤이 있으면 같은 줄에 배치할 수 있는지 먼저 검토한다.
- 검색 입력 필드 바로 왼쪽의 검색 라벨은 유지한다. 검색 입력은 고정 폭을 기준으로 하되, 작은 창에서 다른 컨트롤과 겹치지 않도록 사전에 정의한 축소 폭을 사용한다.
- 상시 표시되는 긴 설명 문단이나 설명용 라벨을 추가하지 않는다. 상세 설명은 가장 관련 있는 버튼·체크박스·입력 필드에 툴팁으로 연결한다. 사용자가 실제로 입력하거나 선택해야 하는 핵심 항목만 본문에 남긴다.

#### 체크박스형 다중 선택 목록

- 여러 항목을 각각 선택하는 목록은 **체크박스를 이름 왼쪽에 배치하고 이름을 오른쪽에 표시**한다. 체크박스와 항목 이름은 하나의 행으로 정렬한다.
- 목록 상단에 다음 보기 필터를 제공한다.
  - 전체 항목
  - 선택된 항목만
  - 선택되지 않은 항목만
- 보기 필터는 화면에 표시할 항목만 제한한다. 필터를 바꾸거나 탭·모드 그룹을 이동해도 실제 체크 상태를 변경하거나 초기화하지 않는다.
- 전체 선택과 전체 선택 해제는 사용자가 명시적으로 지정한 범위에 적용한다. 기본 동작은 현재 검색·보기 필터로 감춰진 항목까지 포함한 해당 목록의 전체 데이터다.
- 현재 화면에 표시된 항목만 선택하는 기능이 별도로 필요하면 **현재 표시 항목 전체 선택**처럼 범위를 이름에 명시해 전체 선택과 구분한다. 필터가 적용된 상태에서 단순히 전체 선택이라고 표시한 채 보이는 항목만 선택하지 않는다.
- 모드별·카테고리별 하위 그룹이 있다면 그룹별 선택/해제 범위를 명확히 구분한다. 한 그룹의 명령이 다른 그룹의 상태를 덮어쓰지 않게 한다.

#### 아이콘 그리드형 선택 목록

- 의류·아이템처럼 이미지로 식별하는 목록은 바둑판식 아이콘 그리드를 사용할 수 있다.
- 아이콘 그리드에는 별도의 체크박스를 붙이지 않는다. **아이콘 셀 또는 셀의 이미지 영역을 클릭하면 해당 항목의 선택/해제 상태가 전환**되도록 한다.
- 선택/해제 상태는 테두리, 배경, 오버레이, 체크 표시 등으로 명확히 구분한다. 상태가 바뀌어도 셀 크기·아이콘 크기·주변 항목 위치를 바꾸지 않는다.
- 그리드 항목도 버튼처럼 보이는 타일로 만들지 않는다. 이미지와 상태 표시를 직접 그리는 방식을 우선하고, 클릭 판정이 필요하면 버튼 외형이 없는 가벼운 입력 영역(예: `Widgets.ButtonInvisible` 또는 동등한 hit-test)을 사용한다. `ButtonImage`나 버튼형 스킨을 셀마다 반복 생성하지 않는다.

#### 선택 상태 보존과 성능

- 선택 상태는 화면에 그린 위젯이나 현재 필터 결과가 아니라 **원본 항목 식별자(예: DefName와 소속 모드)**를 기준으로 별도 데이터로 관리한다.
- 탭 전환, 검색어 변경, 보기 필터 변경, 모드 그룹 접기/펼치기, 정렬 및 목록 재구성은 선택 상태를 초기화하거나 기본값으로 다시 덮어쓰는 계기가 되어서는 안 된다. 화면 진입 때마다 전체 선택으로 재설정하지 않는다.
- 창을 닫았다 다시 열어도 설정 선택이 유지되어야 하는 기능은 ModSettings 저장·로드에 연결한다. 게임 재시작 후에도 유지되어야 하는 선택 값은 해당 모드의 저장 데이터에 기록하고, 창이 열린 동안만 필요한 임시 UI 상태와 구분한다.
- 기본값 초기화는 최초 설정 생성이나 명시적인 초기화 동작에서만 수행한다. 저장된 선택 데이터가 존재하면 누락된 항목을 제외하거나 추가하는 마이그레이션만 수행하고, 전체 선택/해제를 임의로 다시 적용하지 않는다.
- 대량 목록은 검색·필터 결과와 레이아웃을 캐시하고 보이는 행·셀 중심으로 그린다. 매 프레임 전체 Def 탐색, 텍스처 재조회, 복잡한 정렬 및 모든 항목의 무거운 버튼 위젯 생성을 반복하지 않는다.


### 기본 라이선스 정책: GPL-3.0-only (필수)

RimWorldLilly가 직접 작성·제작하고 제3자 저작물의 라이선스에 구속되지 않는 모든 자체 저장소의 기본 라이선스는 **GNU General Public License v3.0 only (SPDX: GPL-3.0-only)**다. 새 자체 저장소뿐 아니라 기존 자체 저장소에도 이 정책을 적용한다. GPL-3.0-only는 GPL v3.0의 조건으로 배포한다는 뜻이며, GPL-3.0-or-later로 임의 확장하지 않는다.

- 자체 제작한 C# 소스, 스크립트, 문서 및 직접 제작 콘텐츠는 해당 저장소의 권리 범위 안에서 GPL-3.0-only를 적용한다.
- 다른 RimWorld 모드의 코드·텍스처·번역·문서·Def 등 저작물을 가져온 저장소는 일괄적으로 GPL-3.0-only로 바꾸지 않는다. 원작 저장소의 실제 LICENSE, NOTICE, 저작권 헤더와 재배포 조건을 확인하고 원작 라이선스 및 필수 고지를 유지한다.
- GitHub의 fork 표시 여부만으로 가져온 코드가 없다고 판단하지 않는다. 별도 저장소에 복사·이식한 경우도 원작 저작물과 라이선스 적용 범위를 조사한다.
- 원작 코드가 포함된 프로젝트에서 Lilly가 새로 작성한 부분의 라이선스를 별도로 표시할 수 있는지는 원작 라이선스와 저작권 분리 가능성을 확인한 뒤 결정한다. 전체 프로젝트의 라이선스를 임의로 GPL-3.0-only라고 선언하지 않는다.
- RimWorld 게임 소스·참조 DLL·게임 에셋, 타사 라이브러리 및 기타 제3자 자료는 Lilly의 저작물로 간주하지 않는다. 원저작권과 라이선스를 유지하고 해당 파일에 GPL-3.0-only를 적용한다고 표시하지 않는다.
- 원작 라이선스가 없거나 불명확하거나, 코드·에셋의 출처 및 배포 권한을 확인할 수 없으면 라이선스를 추정하거나 고지를 덮어쓰지 않는다. 먼저 권리 확인이 필요한 항목으로 보고한다.
- 자체 저장소에 GPL-3.0-only를 적용할 때는 루트 LICENSE에 정식 GNU GPL v3.0 전문을 포함하고, About/About.xml 및 README에 라이선스명과 저작권자를 명시한다.
- 기존 저장소에 적용할 때는 해당 저장소의 기존 코드·에셋·번역 및 문서의 출처를 확인한다. 적용할 수 있는 자체 저작물에만 GPL-3.0-only를 선언하고 제3자 저작물을 함께 재라이선스하지 않는다.

### 라이선스 판별·적용 절차 (모든 저장소 작업에서 필수)

모드 저장소를 새로 만들거나 기존 저장소를 수정·이관·포팅할 때는 코드를 변경하기 전에 아래 절차로 저작권과 라이선스 적용 범위를 판별한다.

1. **출처 조사:** 저장소의 GitHub fork/parent/source 메타데이터, 전체 README와 About, LICENSE/NOTICE/COPYING 파일, C# 저작권 헤더, XML/텍스처/번역 출처, 초기 커밋과 관련 원본 저장소를 확인한다. GitHub의 fork 표시가 false라는 이유만으로 자체 제작이라고 판정하지 않는다.
2. **구성요소 단위 분류:** 자체 작성 코드·문서·텍스처와 외부 모드의 코드·에셋·번역·Def, RimWorld 게임 자료, 타사 라이브러리를 구분한다. 별도 라이선스 파일이나 저작권 고지가 있는 구성요소도 분리 기록한다.
3. **자체 제작으로 확인된 경우에만 GPL 적용:** Lilly가 독자적으로 제작한 저작물이고 다른 모드의 저작권·라이선스 조건에 구속되지 않는다는 근거가 확인되면 저장소 루트 `LICENSE`에 정식 GNU GPL v3.0 전문을 추가하고 SPDX 식별자를 `GPL-3.0-only`로 사용한다. 기존 다른 라이선스가 있으면 자동으로 덮어쓰지 말고 충돌을 먼저 검토한다.
4. **파생·포크·이식 프로젝트:** 원작의 실제 라이선스를 유지하고 원작 LICENSE/NOTICE 및 저작권 헤더를 보존한다. About에 원작자, 원본 저작권, 라이선스, 원본 출처와 전문 링크, Lilly의 별도 수정·유지보수 범위를 한국어와 영어로 구분해 표시한다. 원작 라이선스가 허용하는 경우에만 별도 Lilly 작성분의 라이선스를 명시한다.
5. **권리 불명확 시 보류:** LICENSE가 없거나 원작 라이선스와 재배포 권한을 확인할 수 없는 경우 GPL을 추정 적용하지 않는다. LICENSE를 새로 만들거나 About에 특정 라이선스를 선언하지 말고, 미확인 파일·출처·필요한 권리 확인을 사용자에게 보고한다.
6. **필수 고지 동기화:** 적용 가능한 라이선스 및 저작권 고지를 About/About.xml과 루트 README에 한국어·영어로 기록한다. 해당 LICENSE의 실제 저장 경로에 연결되는 GitHub blob 링크를 제공한다. 원작 고지와 Lilly 고지는 분리한다.
7. **검증:** About description의 UTF-8 바이트 수가 8,000 이하인지 확인하고 XML 파싱을 확인하고 앰퍼샌드 문자가 0건인지 검사한다. 링크가 실제 존재하는 파일을 가리키는지, LICENSE가 올바른 전문인지, README·About·LICENSE의 라이선스명이 서로 일치하는지 확인한다.
8. **기록:** 라이선스 적용 또는 고지 수정은 CHANGELOG.txt에 남기고 프로젝트 버전 규칙에 따라 About 버전을 갱신한다. 라이선스 문서만 추가하고 변경 이력·About을 누락하지 않는다.

**작업 완료 보고에는** 저장소별 판정(자체 제작 / 파생·포크 / 제3자 콘텐츠 포함 / 권리 미확인), 적용한 라이선스, 수정한 LICENSE·About·README 경로, 미확인 사항을 구분해 기록한다. 실제 확인하지 않은 출처를 확인했다고 보고하지 않는다.

라이선스 감사는 저장소 전체에 일괄 치환하는 작업이 아니다. 각 저장소와 구성요소의 권리 상태를 확인한 뒤 적용 가능한 범위에만 변경을 수행한다.


### About 저작권 및 라이선스 표시 (필수)

모든 모드의 About/About.xml 설명에는 해당 모드에 실제 적용되는 라이선스와 저작권 정보를 한국어와 영어로 반드시 표시한다. author 메타데이터나 README의 크레딧만으로 About 표기를 대체하지 않는다.

- 순수 자체 제작 저장소는 **GNU General Public License v3.0 only (GPL-3.0-only)**를 표시하고 실제 루트 LICENSE 파일의 GitHub blob 링크를 제공한다.
- 다른 모드의 코드·콘텐츠를 포함한 프로젝트는 원작자의 이름, 원본 저작권 문구, 원본 라이선스명과 원본 LICENSE/NOTICE 링크를 별도로 표시한다. 원작자의 이름을 임의로 축약하거나 현재 유지보수자의 이름으로 대체하지 않는다.
- Lilly가 포크·수정·이식·유지보수한 경우 Lilly의 저작권 표기를 원작자와 분리해 표시한다. 단, Lilly가 작성한 부분에 별도 라이선스를 부여할 수 있는지 먼저 확인하고 프로젝트 전체 라이선스와 혼동하지 않는다.
- 원작의 LICENSE, NOTICE, 저작권 헤더 및 필수 고지를 그대로 보존한다. 원작 고지를 제거·교체하거나 Lilly의 고지만 남기지 않는다.
- 코드, 텍스처, 번역, 문서 등 구성 요소마다 라이선스가 다르면 각 저작권자와 라이선스를 구분해 모두 표시하고 해당 고지 및 라이선스 전문을 보존한다.
- 공개 저장소에 있다는 사실만으로 재사용·수정·재배포 권한이나 라이선스를 추정하지 않는다. 실제 라이선스 파일과 적용 범위를 확인한다.
- LICENSE 파일이 없거나 문구가 불명확하거나 파생·재배포 권한을 확인할 수 없으면 GPL-3.0-only 등으로 임의 표기하지 않는다. 작업을 멈추고 미확인 사실과 필요한 권리 확인을 보고한다.
- 라이선스·저작권 표기는 About description의 UTF-8 8,000바이트 제한에 포함한다.

자체 제작 저장소의 권장 표기 예시(실제 저작권자·연도를 확인한 뒤 사용):

~~~text
[저작권 및 라이선스]
저작권자: Lilly
라이선스: GNU General Public License v3.0 only (GPL-3.0-only)
라이선스 전문: https://github.com/OWNER/REPO/blob/BRANCH/LICENSE

[Copyright & License]
Copyright holder: Lilly
License: GNU General Public License v3.0 only (GPL-3.0-only)
Full license text: https://github.com/OWNER/REPO/blob/BRANCH/LICENSE
~~~

원작 코드가 포함된 프로젝트는 위 예시를 그대로 사용하지 말고 원작의 저작권·라이선스 고지를 먼저 기재한 뒤 Lilly의 수정·유지보수 범위와 실제 적용 라이선스를 구분한다.

### About.xml 작성 및 XML 안전성 (필수)

모든 RimWorld 모드의 `About/About.xml`은 게임 내 모드 목록에서 사용자가 처음 읽는 **기본 안내서**다. 짧은 홍보 문구로 끝내지 말고, 사용자가 모드의 기능과 첫 사용 방법을 이해할 수 있도록 작성한다.

- **한국어와 영어를 모두 제공한다.** 두 언어에서 기능, 사용 절차, 자동 동작, 제한사항 및 의존성 정보가 서로 일치해야 한다.
- **실제 제공 기능을 구체적으로 설명한다.** 모드의 목적만 적지 말고 사용자가 얻는 주요 기능과 게임 플레이에서의 효과를 설명한다. 구현되지 않은 예정 기능은 현재 기능처럼 표현하지 않는다.
- **기본 사용 방법을 반드시 포함한다.** 처음 사용하는 사용자가 게임 안에서 어디로 이동하고, 무엇을 선택하거나 실행해야 하는지 최소한의 단계로 안내한다. 메뉴·탭·명령의 실제 표시 이름과 진입 경로를 확인해 작성한다.
- **자동 동작과 수동 실행을 구분한다.** 자동 적용 모드는 언제·어떤 조건에서 자동으로 작동하는지, 수동 도구는 어디에서 어떤 조작으로 실행하는지 설명한다.
- **핵심 설정과 전제 조건을 안내한다.** 사용자가 알아야 하는 대표 설정 위치, 기본 작동 방식, 필요한 DLC·모드·라이브러리, 적용 대상과 중요한 제한을 포함한다. 선택 의존성과 필수 의존성을 구분한다.

#### 실제 의존성 조사와 About.xml 선언 (필수)

- About 작성 전 코드와 XML에서 실제로 필요한 외부 모드·DLC·프레임워크를 조사한다. 프로젝트 파일의 외부 Assembly Reference, 런타임에서 직접 사용하는 타입·메서드, Harmony 패치 대상, XML Patch의 `PatchOperationFindMod`·`MayRequire`, 다른 모드의 Def 상속·참조 및 해당 모드가 없으면 실패하는 XPath·등록 코드를 확인한다. 단순히 `using` 구문이나 DLL 참조가 있다는 사실만으로 결론 내리지 말고 실제 런타임 의존 여부를 추적한다.
- **핵심 기능 또는 모드 로딩에 반드시 필요한 모드·프레임워크는 `About/About.xml`의 `<modDependencies>`에 반드시 선언한다.** 프레임워크 DLL을 참조해 해당 프레임워크의 타입이나 API를 실제로 사용하는 모드에서 의존성 항목이 빠져 있으면 About 작성 누락으로 판정한다. README나 description에 이름만 적는 것으로 메타데이터 선언을 대체하지 않는다.
- `<packageId>`와 `<displayName>`은 의존 대상 저장소의 실제 `About/About.xml`에서 확인한다. DLL 파일명, C# 네임스페이스, 프로젝트명, 저장소명 또는 Workshop 제목만 보고 packageId를 추측하지 않는다. 같은 프레임워크의 공식 개발용·배포용 packageId가 다르면 실제 설치·배포 대상으로 사용할 packageId를 확인하고 필요 시 RimWorld 1.7에서 지원하는 대체 packageId 필드 사용 가능 여부를 검증한다.
- 실제로 확인한 경우에만 해당 의존성의 `<steamWorkshopUrl>`과 `<downloadUrl>`을 추가한다. 존재하지 않거나 확인하지 못한 주소와 Workshop ID를 만들어 넣지 않는다.
- 기본 형식은 다음과 같다. 예시의 packageId, 표시 이름 및 URL은 해당 저장소에서 확인한 실제 값으로 교체한다.

  ```xml
  <modDependencies>
    <li>
      <packageId>Author.FrameworkPackageId</packageId>
      <displayName>Framework Display Name</displayName>
      <steamWorkshopUrl>steam://url/CommunityFilePage/VERIFIED_WORKSHOP_ID</steamWorkshopUrl>
      <downloadUrl>https://example.com/verified-download</downloadUrl>
    </li>
  </modDependencies>
  ```
- 의존성이 실제로 없어도 되는 선택 연동은 필수 `<modDependencies>`에 넣지 않는다. 프레임워크나 대상 모드가 없어도 기본 기능이 정상 작동하거나 해당 연동 기능만 안전하게 비활성화되는지 코드에서 확인한다. 선택 연동의 이름, 제공 기능 및 미설치 시 동작은 description 또는 언어별 README에 안내한다.
- `<loadAfter>`와 `<modDependencies>`를 혼동하지 않는다. `loadAfter`는 로드 순서 조건이며 필수 의존성 선언을 대체하지 않는다. 필수 의존성은 `<modDependencies>`에 넣고, 별도의 로드 순서 요구가 확인된 경우에만 같은 실제 packageId를 `<loadAfter>`에도 추가한다.
- RimWorld Core DLL, Harmony 등 현재 게임 또는 별도 로딩 구조가 제공하는 참조와, 별도 모드로 설치되어야 하는 런타임 프레임워크를 구분한다. 빌드 도구·NuGet 패키지·컴파일 전용 참조·단순 개발 편의 도구를 게임 모드 의존성으로 잘못 등록하지 않는다. 프레임워크의 전이 의존성은 소비 모드가 직접 사용하지 않는 한 무조건 중복 선언하지 않는다.
- 최종 검증은 양방향으로 수행한다. (1) 코드·XML·패치·런타임 참조에서 발견한 직접 필수 의존성이 모두 `<modDependencies>`에 있는지, (2) `<modDependencies>`에 적힌 각 항목이 실제로 필요한지 확인한다. 선택 연동이 필수 목록에 잘못 들어가거나, 실제 필수 프레임워크가 빠진 상태로 완료 처리하지 않는다.
- `<modDependencies>`는 게임의 의존성 경고용 메타데이터이며 Steam Workshop의 Required Items 설정과는 별도다. Workshop 배포 시 필수 구독 항목도 실제 의존성과 일치하도록 설정한다. `<loadAfter>`나 description만으로 필수 의존성이 선언되었다고 판단하지 않는다.

- **모드 유형에 맞는 안내를 쓴다.** UI 추가 모드는 창·탭을 여는 방법, 폰/아이템 도구는 대상 선택과 실행 흐름, 설정 모드는 설정 창 위치와 주요 옵션, XML 패치·자동화 모드는 자동 적용 여부와 적용 대상을, 개발자 도구는 실행 위치와 기본 조작을 안내한다. 프레임워크·라이브러리처럼 직접 조작하는 UI가 없는 경우에는 그 점과 다른 모드에서 제공하는 역할을 설명한다.
- **상세 매뉴얼은 README에 둔다.** 모든 옵션의 세부 설명, 단계별 전체 절차, 화면 예시, 고급 사용법, 문제 해결, 호환성 표 및 기술적 배경은 언어별 README에 작성한다. 다만 사용자가 모드를 처음 실행하는 데 필요한 기본 안내까지 README로 미루지 않는다.
- 내부 구현, 코드 구조, Def·Class·메서드 이름, 알고리즘, 처리 순서의 기술적 세부사항과 개발자 전용 정보는 About에 넣지 않는다.
- About에는 실제 존재하는 언어별 상세 문서 링크를 제공한다. 한국어와 영어는 필수이며, 추가 언어도 제공 중이면 각각 링크한다. 기본 브랜치와 파일 경로를 확인한 실제 GitHub URL만 사용한다.
- description 전체의 UTF-8 인코딩 바이트 수는 8,000 이하로 유지한다. 한국어는 글자 수와 바이트 수가 다르므로 바이트 기준으로 계산한다.
- 분량이 초과하면 반복되는 홍보 표현과 중복 문장을 먼저 줄이고, 핵심 기능·첫 사용 절차·필수 제한 및 저작권/라이선스 고지는 삭제하지 않는다. 정보를 정확히 전달할 수 없는 경우 축약 과정에서 기능을 숨기지 말고 분량 초과 사실을 보고한다.
- About.xml 안에는 앰퍼샌드 문자를 직접 입력하지 않는다. 영어는 `and`, 한국어는 `및` 또는 쉼표로 바꿔 쓴다. URL도 쿼리 매개변수 대신 실제 파일의 GitHub blob 링크를 사용한다.
- 수정 후 About.xml 전체를 XML 파서로 검사하고, 앰퍼샌드 문자가 0건인지, description이 8,000 UTF-8 바이트 이하인지, 모든 문서 링크가 실제 파일을 가리키는지 각각 검증한다.

권장 description 구성:

~~~text
[한국어]
모드의 목적과 실제 주요 기능을 설명한다.

사용 방법:
1. 게임 안에서 기능을 여는 실제 메뉴·탭·명령 위치를 안내한다.
2. 대상 선택, 실행 또는 주요 조작을 안내한다.
3. 자동으로 동작한다면 작동 시점과 조건을 설명한다.

설정 및 제한:
대표 설정 위치, 필수 의존성, 적용 범위와 중요한 제한을 적는다.

[English]
Describe the purpose and the actual main features.

How to use:
1. Give the exact in-game menu, tab, or command path.
2. Explain the basic selection and action.
3. Describe when and how automatic behavior is triggered.

Settings and limitations:
State the main settings location, required dependencies, scope, and important limitations.

[설명서]
한국어: https://github.com/OWNER/REPO/blob/BRANCH/README.ko.md
English: https://github.com/OWNER/REPO/blob/BRANCH/README.en.md

[저작권 및 라이선스]
실제 적용되는 권리 정보와 링크를 표시한다.
~~~### RimWorld 1.7 ModMetaData 지원 필드 검증 (필수)

- `<ModMetaData>`의 직접 자식 요소는 **RimWorld 1.7의 `Verse.ModMetaDataInternal`에 실제로 선언된 필드만** 사용한다. XML 문법상 정상이라는 이유만으로 태그를 추가하지 않는다.
- **`<modClass>`는 RimWorld 1.7 `ModMetaDataInternal`에 존재하지 않는 필드이므로 `About.xml`에 절대 추가하지 않는다.** 이 태그를 넣으면 `doesn't correspond to any field in type ModMetaDataInternal` XML 오류가 발생해 모드 메타데이터 로딩을 방해한다.
- `Verse.Mod`을 상속한 C# 클래스가 존재한다는 이유로 클래스 이름을 `About.xml`에 등록하는 태그를 만들지 않는다. 게임 1.7에서 실제로 지원되는 메타데이터 필드와 C# 클래스 로딩 방식은 서로 별개로 확인한다.
- 그 밖의 메타데이터 요소를 새로 사용하거나 수정할 때는 RimWorld 1.7의 실제 `Assembly-CSharp.dll`에 있는 `Verse.ModMetaDataInternal` 선언을 확인한다. 다른 게임 버전, 다른 모드의 XML 또는 기억에 의존해 필드 이름을 추측하지 않는다.
- 검증은 두 단계로 한다. (1) XML 파서로 문법을 검사하고, (2) `ModMetaDataInternal`에서 지원하지 않는 요소가 없는지 확인한다. XML 파싱 성공만으로 게임이 필드를 인식한다고 판단하지 않는다.
- 완료 전 `About.xml`의 `<ModMetaData>` 직계 자식 요소를 실제 1.7 메타데이터 필드와 대조하고, `<modClass>` 검색 결과가 0건인지 확인한다.


## Bills 제작 작업대와 WorkType 연결 (필수)

`Building_WorkTable` 기반의 Bills 작업대를 추가할 때는 **작업대 UI, 레시피 허용 목록, 폰의 자동 작업 유형 연결을 서로 다른 연결 단계로 확인**한다. 하나만 설정하면 Bills 탭이나 레시피가 보여도 폰이 자동으로 작업하지 않을 수 있다.

1. **작업대와 Bills UI**: `ThingDef`의 실제 상속 구조를 확인한다. 일반적인 Bills 작업대는 `Building_WorkTable` 기반 클래스, `ITab_Bills` 탭, 상호작용 셀, 재료·건설 설정 등을 갖춘다. 부모 Def가 이미 제공하는 필드는 불필요하게 중복 정의하지 않는다.
2. **레시피에서 사용할 작업대**:
   - `ThingDef.recipeMaker.recipeUsers`는 ThingDef에서 자동 생성되는 `Make_<defName>` 레시피의 작업대 허용 목록이다.
   - 별도 XML `RecipeDef`를 작성한다면 해당 `RecipeDef.recipeUsers`를 확인한다.
   - 이 연결은 작업대의 Bills 목록에 레시피가 표시될 수 있는지를 제어하지만, 폰의 작업 유형까지 자동으로 등록하지는 않는다.
3. **폰의 작업 유형 및 작업대 탐색**:
   - 실제 RimWorld 1.7 Core에서 같은 종류의 바닐라 작업을 처리하는 `WorkGiverDef`를 찾는다.
   - 그 `WorkGiverDef.workType`이 작업 우선순위 화면의 `WorkTypeDef`(예: `Tailoring`)에 해당한다. 작업대 ThingDef에 `workType`을 임의로 넣는 구조가 아니다.
   - 해당 `WorkGiverDef.fixedBillGiverDefs`에 새 작업대 ThingDef를 추가해야 폰의 Bill 작업자가 그 작업대를 대상으로 삼는다. 실제 WorkGiver 구현이 다른 탐색 필드를 사용한다면 해당 구현을 읽고 같은 목적의 목록·조건을 갱신한다.
   - `recipeUsers`만 추가하고 끝내지 않는다. 이미 존재하는 바닐라 WorkGiver와 WorkTypeDef를 재사용하고, 정말 별도 작업 동작이 필요할 때만 새 WorkGiver/WorkType을 설계한다.

일반적인 고정 작업대 연결 XML Patch 예시는 다음과 같다. 실제 DefName과 작업자 DefName을 확인해 바꿔 사용하며, 중복 등록을 피하도록 XPath 조건을 둔다.

```xml
<?xml version="1.0" encoding="utf-8"?>
<Patch>
  <Operation Class="PatchOperationAdd">
    <xpath>/Defs/WorkGiverDef[defName="DoBillsMakeApparel"]/fixedBillGiverDefs[not(li="MyTailoringBench")]</xpath>
    <value>
      <li>MyTailoringBench</li>
    </value>
  </Operation>
</Patch>
```

구현 전후 필수 확인:
- RimWorld 1.7 Core에서 대상 `WorkGiverDef`의 `workType`, `fixedBillGiverDefs` 및 관련 WorkGiver 실제 코드를 확인한다.
- XML Patch의 XPath 대상이 존재하는지, 패치가 성공하는지, 같은 ThingDef가 중복 추가되지 않는지 확인한다.
- Bills 탭이 열리는지, 대상 레시피가 표시되는지, 해당 WorkType이 활성화된 폰이 작업을 시작하는지 각각 확인한다.
- 폰이 작업대 상호작용 셀에 접근할 수 있는지와 재료 선택·작업 완료까지 확인한다. 빌드 성공이나 Bills UI 표시만으로 자동 작업 검증을 대신하지 않는다.

## RimWorld 텍스처 리소스와 About 모드 아이콘 경로

RimWorld 1.7에서 텍스처 파일의 실제 경로와 `About/About.xml`의 `modIconPath` 값은 서로 다른 형식이다. 두 값을 혼동하지 않는다.

- 실제 아이콘 파일은 모드의 `Textures/Lilly_64.png`에 둔다.
- `<modIconPath>`에는 파일 시스템 경로가 아니라 `ContentFinder<Texture2D>`가 조회하는 텍스처 리소스 키를 넣는다. 이 파일의 올바른 값은 `Lilly_64`이다.
- 다음 값은 사용하지 않는다: `Textures/Lilly_64.png`, `Textures/Lilly_64`, `Lilly_64.png`.
- RimWorld 1.7의 모드 텍스처 등록은 리소스 키에서 `Textures/` 접두사와 파일 확장자를 제거한다. `ModMetaData.Icon`은 `ContentFinder<Texture2D>.Get(modIconPath)`를 호출하므로 경로와 확장자를 붙이면 등록된 키와 일치하지 않아 아이콘 로딩 오류가 발생할 수 있다.
- 실제 PNG가 게임에서 로드하는 모드 폴더 또는 유효한 버전별 로드 폴더 안에 포함되어 있는지도 확인한다. 파일이 저장소에 존재한다는 사실만으로 설치본 포함까지 보장되지는 않는다.

정상 예시:

```text
Textures/Lilly_64.png
```

```xml
<modIconPath>Lilly_64</modIconPath>
```

작업 완료 전 실제 1.7 텍스처 로딩 키와 `About.xml` 값을 대조하고, 게임의 모드 목록 및 Options > Mod Settings에서 아이콘이 표시되는지 확인한다.

---

## Stuff 재료 색상 전달과 의류 그래픽 색상 (필수 확인)

완성형 PNG에 의상 고유 색상과 명암이 이미 그려져 있고 Stuff 색상이 결과 그래픽에 반영되면 안 되는 의류·헤드웨어는 **제작 재료 요구와 결과물 색상 전달을 분리**한다. RimWorld 1.7에는 이를 제어하는 레시피 필드와 수동 색상 변경 컴포넌트가 별도로 존재한다.

### 1. Stuff 색상 전달 차단: recipeMaker.useIngredientsForColor

- RimWorld 1.7의 `Verse.RecipeMakerProperties.useIngredientsForColor`는 기본값이 `true`다.
- `RimWorld.RecipeDefGenerator`는 자동 생성 `RecipeDef`의 `useIngredientsForColor`에 `recipeMaker.useIngredientsForColor` 값을 복사한다.
- 완성된 색상 텍스처를 유지하려면 공통 ThingDef의 `recipeMaker`에 다음을 지정한다.

~~~xml
<recipeMaker>
  <useIngredientsForColor>false</useIngredientsForColor>
  <!-- recipeUsers, workAmount 등 실제 제작 설정 -->
</recipeMaker>
~~~

- 이 설정은 제작에 사용한 Stuff/재료의 색상을 결과 아이템에 전달하지 않도록 한다. **Stuff 요구사항 자체를 끄지 않는다.** `stuffCategories`, `costStuffCount`, 허용 재료 필터 및 Stuff 고유의 내구도·스탯 등 게임 효과는 별도 설정이 유지되는 한 그대로 적용된다.
- 런타임에서 자동 생성 RecipeDef를 다시 구성하거나 `RecipeDefGenerator.SetIngredients`를 호출하는 모드는 `RecipeDef.useIngredientsForColor`도 Maker 값과 동기화한다. 레시피 재료를 갱신했다고 색상 전달 플래그가 자동으로 다시 동기화된다고 가정하지 않는다.
- 색상 전달을 의도하는 제작물에는 기본값 `true`를 유지할 수 있다. 모드 전체에 무조건 false를 적용하지 말고 해당 제작물의 텍스처 설계와 의도에 따라 결정한다.

### 2. CompColorable은 별도의 수동 색상 변경 기능

- `CompColorable`은 Stuff 재료 색상 전달을 차단하는 필드가 아니다. 아이템에 수동 색상 변경 기능을 제공하는 컴포넌트다.
- 의상 텍스처의 원래 색상을 보존해야 하고 수동 염색/색상 변경도 필요하지 않으면 해당 컴포넌트를 Def의 `comps`에서 제거할 수 있다.
- 수동 색상 변경이 필요한 아이템에서는 `CompColorable`을 유지한다. 프로젝트 옵션으로 제어한다면 옵션 기본값, 저장 키, 기존 세이브 호환 및 기존 아이템에 대한 적용 시점을 명확히 기록한다.
- 컴포넌트를 제거할 때 `comps Inherit="False"`로 상속된 전체 컴포넌트 목록을 무조건 비우지 않는다. Def의 기존 목록을 보존하고 `CompColorable`만 선택적으로 제거한다. 다른 컴포넌트(품질, 금지, 스타일, 모드 고유 기능 등)가 함께 삭제되지 않도록 한다.
- 런타임 설정 변경으로 Def의 컴포넌트 목록을 수정하는 경우 원본 목록을 스냅샷으로 보관하고, 설정 재적용 시 원본을 복구한 뒤 해당 컴포넌트만 다시 필터링한다. 설정 적용 시점과 이미 생성된 Thing의 컴포넌트가 즉시 바뀌는지 여부를 구분한다. 저장된 Thing은 세이브 로드 시 현재 Def의 컴포넌트 구성으로 초기화되는 동작을 확인한다.

### 3. 중립 그래픽 틴트와 셰이더

- `ColorGenerator_Options`를 사용할 경우 원본 텍스처에 추가 색조를 곱하지 않도록 단일 선택지를 RGBA(1,1,1,1)로 고정한다. 이는 recipeMaker의 Stuff 색상 전달 제어와 별개다.
- `graphicData`의 `color`도 원본 텍스처를 유지해야 하는 완성형 그래픽에서는 흰색 `(1,1,1,1)`으로 지정한다.
- 텍스처 구조에 맞는 `graphicClass`를 사용한다. 네 방향 의상은 일반적으로 `Graphic_Multi`를 사용한다. 불투명/완전 투명 경계의 일반 PNG는 `Cutout`을 후보로 삼고, 반투명 픽셀이나 복합 알파가 필요할 때만 실제 이미지에 맞는 셰이더를 검증한다.
- 위 공통 정책을 여러 의류 Def가 사용하면 공통 부모에서 관리한다. 개별 Def에서 색상·그래픽·컴포넌트를 중복 정의하거나 의도하지 않게 재정의하지 않는다.
- 바닥 아이템과 폰 착용 상태, 서로 다른 Stuff 재료, 다른 조명 및 그래픽 오버레이에서 확인한다. `Beauty`는 바닥 환경 미관 값이지 렌더링 색상 제어가 아니다.
- RimWorld 1.7에 존재가 확인되지 않은 `followStuffColor` 같은 필드를 임의로 추가하지 않는다. 실제 Core Def, `RecipeMakerProperties`, `RecipeDefGenerator` 및 참조 DLL을 확인한다.

### 4. RimWorld 1.7 참조 소스

- [RecipeMakerProperties.cs](https://github.com/RimWorldLilly/RimWorldLib/blob/main/Assembly-CSharp/Verse/RecipeMakerProperties.cs): `useIngredientsForColor` 기본값 확인
- [RecipeDefGenerator.cs](https://github.com/RimWorldLilly/RimWorldLib/blob/main/Assembly-CSharp/RimWorld/RecipeDefGenerator.cs): Maker 플래그가 자동 생성 RecipeDef로 복사되는 코드 확인
- [RecipeDef.cs](https://github.com/RimWorldLilly/RimWorldLib/blob/main/Assembly-CSharp/Verse/RecipeDef.cs): 결과 RecipeDef의 플래그 확인

## 새 모드 기획 및 착수

새 모드를 시작할 때는 세부 구현에 앞서 요구사항·기술 조사·UI·내부 구조·호환성·구현 순서·테스트 계획을 루트 `plan.md`에 정리한다.

- 재사용 계획서 양식: [`.agents/templates/plan.md`](.agents/templates/plan.md)
- 새 모드 시작부터 계획 수립·저장소 구성·구현 추적까지의 절차: [`rimworld-new-mod` 스킬](.agents/skills/rimworld-new-mod/SKILL.md)
- 새 모드 저장소에는 템플릿을 복사해 루트 `plan.md`로 배치한다. RimWorldModBase에는 공통 템플릿만 보관한다.
- 요구사항 ID, 작업 ID, 테스트 ID를 연결하고 실제 진행에 따라 상태를 갱신한다. 조사하지 않은 API와 미구현 기능을 완료된 사실처럼 기록하지 않는다.
- 기존 저장소를 이어서 개발하는 경우에도 계획서가 없거나 오래되었다면 현재 코드와 사용자 확정 사항을 조사한 뒤 계획을 작성·갱신한다.

신규 모드 기획은 `rimworld-new-mod`와 `rimworld-development`를 함께 읽는다. UI, 빌드, 문서, 로깅, 릴리스 작업은 각각 해당 스킬을 추가로 읽는다.

---

## 로깅 표준

템플릿의 `Source/MyLog.cs`는 다른 모드에 복사해 사용하는 공통 로그 래퍼 예제다. 모드명·호출 위치·색상 제어, Debug 설정 연결, 예외 출력 및 RimLogging 호환성을 포함한다.

로깅 표준을 새로 적용하거나 기존 로거를 변경할 때는 [rimworld-logging 스킬](.agents/skills/rimworld-logging/SKILL.md)을 읽는다. 이 스킬에 메서드별 기본 표시, 호출별 `LogDisplay` 조합, 성능 주의사항, 호환성 및 적용 체크리스트를 관리한다.

기본 구현은 `Verse.Log`를 사용하므로 RimLogging을 필수 의존성으로 추가하지 않는다. 지원 캡처 백엔드가 활성화된 RimLogging 환경에서는 자동 캡처 및 모드별 분류를 활용할 수 있다.

~~~csharp
MyLog.Debug("상세 진단 정보");
MyLog.Message("일반 진행 정보");
MyLog.Warning("주의 사항");
MyLog.Error(exception);
MyLog.Success("작업 완료");
~~~

---

## 2. 작업별 스킬 목록

현재 작업에 해당하는 SKILL.md 전체를 읽는다. AI 환경이 자동 로드하지 않으면 링크된 파일을 직접 연다.

| 스킬 | 적용할 작업 |
|---|---|
| [rimworld-development](.agents/skills/rimworld-development/SKILL.md) | RimWorld 1.7 C# 개발, 프로젝트 구조, 게임 API, Harmony 패치, GitHub 소스 탐색 |
| [rimworld-reuse-catalog](.agents/skills/rimworld-reuse-catalog/SKILL.md) | RimWorldLilly 모드 코드 재사용 조사, 이식 방식 판단, 중앙 재사용 카탈로그 갱신 |
| [rimworld-new-mod](.agents/skills/rimworld-new-mod/SKILL.md) | 신규 모드 계획서 작성, 요구사항·기술 조사, 아키텍처 설계, 저장소 초기 구성 및 진행 추적 |
| [rimworld-logging](.agents/skills/rimworld-logging/SKILL.md) | MyLog 표준 적용, 로그 표시·호출 위치·색상, Debug 설정, 예외 기록, RimLogging 호환성 |
| [rimworld-build](.agents/skills/rimworld-build/SKILL.md) | Build.bat, DLL 참조, 로컬 빌드, 저장소 참조 DLL, GitHub Actions |
| [rimworld-repository-audit](.agents/skills/rimworld-repository-audit/SKILL.md) | CheckModsBuild, 여러 모드 검사, Git 원격 및 Workshop 갱신 상태 |
| [rimworld-ui-design](.agents/skills/rimworld-ui-design/SKILL.md) | 모드 옵션 창, 게임 내 UI, 목록, 검색, 탭, 스크롤, 성능 및 화면 검증 |
| [rimworld-documentation](.agents/skills/rimworld-documentation/SKILL.md) | About, 다국어 README, 프로젝트 AI_WORK_GUIDE, 문서 링크 |
| [rimworld-release-management](.agents/skills/rimworld-release-management/SKILL.md) | About 버전, 누적 커밋 수, MINOR 변경, CHANGELOG, 커밋 완료 확인 |

작업 예시:
- 새 모드 기획 및 초기 구축: new-mod와 development. UI·빌드·문서·로깅 작업에 해당하는 스킬도 함께 읽는다.
- C# 기능 구현 또는 Harmony 패치: development. 빌드까지 하면 build도 읽는다.
- 다른 모드의 기존 구현을 재사용하거나 공통 패턴을 추가·변경: reuse-catalog를 읽고 중앙 카탈로그를 확인·갱신한다.
- 로깅 표준 추가·수정 또는 RimLogging 호환성 검토: logging. C# 코드를 변경하면 development, 빌드하면 build도 읽는다.
- 목록 UI 변경: ui-design. About·번역 영향이 있으면 documentation도 읽는다.
- About 및 README 작성: documentation과 release-management를 읽는다.
- CheckModsBuild 수정: repository-audit 및 필요에 따라 build를 읽는다.
- 커밋 생성: release-management를 반드시 읽는다.

## 3. 문서 및 릴리스에 관한 공통 의무

- 모든 모드 저장소에는 루트 AI_WORK_GUIDE.md를 둔다. 프로젝트 개요, PackageId, 실제 폴더와 핵심 파일, 주요 기능 구현 위치, 프로젝트별 주의사항, 알려진 문제 및 작업 상태를 기록한다.
- 공통 규칙을 프로젝트 AI_WORK_GUIDE.md에 복사해 중복 관리하지 않는다. 공통 원본은 이 README와 작업별 스킬이다.
- 기능·구조·의존성·알려진 문제·사용자가 확정한 설계·지원 언어가 바뀌면 AI_WORK_GUIDE.md도 갱신한다.
- RimWorldLilly의 어느 모드에서든 다른 모드가 활용할 수 있는 알고리즘·UI·데이터 처리·캐시·Def 생성·호환성 패턴을 추가·수정·삭제하면 [재사용 코드 카탈로그](docs/REUSABLE-CODE-CATALOG.md)를 같은 작업에서 갱신한다. 해당 작업을 맡은 AI는 [rimworld-reuse-catalog 스킬](.agents/skills/rimworld-reuse-catalog/SKILL.md)을 따른다.
- 모드 내용을 변경하면 About/About.xml의 modVersion을 갱신한다. 기능 추가·제거에 따른 MINOR 및 기본 브랜치 누적 커밋 수와 일치하는 PATCH 규칙은 release-management 스킬을 따른다.
- 저장소에 변경 사항을 커밋할 때마다 루트 CHANGELOG.txt를 같은 커밋에 반드시 포함한다. 기존 기록은 보존한다.
- About의 설명, README 다국어 지원 및 링크 규칙은 documentation 스킬을 따른다.

## 4. 템플릿 참고 경로

- 모드 설치 위치: RimWorld/Mods/모드폴더/
- 개발용 C# 프로젝트 및 소스: Source/ (프로젝트별 실제 구조 우선)
- 빌드 스크립트: 저장소 루트 Build.bat
- 일반적인 DLL 출력 위치: Assemblies/ (실제 csproj 출력 경로 우선)
- 로컬 참조 DLL: [dll/](https://github.com/RimWorldLilly/RimWorldModBase/tree/master/dll)
- 게임 소스 참고: [RimWorldLib Assembly-CSharp](https://github.com/RimWorldLilly/RimWorldLib/tree/main/Assembly-CSharp)
- 모드 옵션 아이콘: [Textures/Lilly_64.png](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Textures/Lilly_64.png)

## 5. 작업 완료 보고

실제로 수정한 파일과 핵심 변경 내용을 밝힌다. 수행한 검사와 수행하지 못한 검사를 구분하고, 빌드·게임 실행·UI 확인 여부를 각각 사실대로 기록한다. 저장소를 수정하지 못했거나 권한·도구 제한이 있었다면 막힌 단계를 구체적으로 보고한다.
