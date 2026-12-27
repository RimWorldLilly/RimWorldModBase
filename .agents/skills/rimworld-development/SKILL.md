---
name: rimworld-development
description: Read when creating, modifying, or analyzing RimWorld 1.7 C# mods, project structure, game APIs, Harmony patches, or GitHub source files.
---

# RimWorld 1.7 개발 스킬

## 언제 읽는가

새 모드를 만들거나 기존 C# 코드를 분석·수정할 때, 프로젝트 파일·참조·Def 연결을 조사할 때, Harmony 패치를 작성할 때, GitHub 소스 링크를 따라가야 할 때 읽는다. 빌드 실행 및 CI 설정은 rimworld-build 스킬도 함께 읽는다.

새 모드의 아이디어를 요구사항·계획서로 구체화하고 저장소를 처음 구성하는 단계라면 먼저 [rimworld-new-mod](../rimworld-new-mod/SKILL.md)를 읽는다. 이 development 스킬은 계획된 기술 설계를 실제 RimWorld 1.7 코드로 구현·검증하는 데 사용한다.

## 개발 환경의 기준

- 대상 게임은 RimWorld 1.7이다.
- 대상 빌드 도구는 .NET SDK 10이다.
- 템플릿의 모드 루트는 저장소 루트다.
- 일반적인 템플릿의 C# 소스 및 프로젝트 위치는 Source/지만 실제 저장소의 Build.bat과 프로젝트 파일을 확인한다. 프로젝트 파일명이 반드시 Mod.csproj인 것은 아니다.
- 일반적인 게임 설치 구조에서 Assembly-CSharp.dll은 RimWorld 게임 루트에 있다. RimWorldWin64_Data/Managed 아래를 기본 위치로 사용하지 않는다.
- UnityStubs.dll은 게임 루트 기준 참조 파일이다.
- Harmony 3.0 / RimWorld 1.7의 기준 Workshop 경로는 workshop/content/294100/2009463077/1.7/Assemblies/0Harmony.dll이다.
- 근거 없이 UnityEngine.CoreModule.dll을 추가하지 않는다.

공통 필수 규칙은 저장소 루트 README.MD를 우선한다. 프로젝트 고유 구조가 템플릿과 다르면 실제 프로젝트 설정을 확인하고 임의로 표준 구조에 맞춰 강제 이전하지 않는다.

## 신규 모드 기획 스킬과 역할 분담

새 모드의 아이디어 분석부터 요구사항 정리, `plan.md` 작성, 구현 단계와 저장소 초기 구성을 수행할 때는 `rimworld-new-mod` 스킬을 기준 절차로 사용한다.

- 계획서 템플릿: [`.agents/templates/plan.md`](../../templates/plan.md)
- 새 모드 저장소 루트 산출물: `plan.md`
- 계획서 작성·조사·진행 상태 관리: `rimworld-new-mod`
- C# 구현과 게임 API 검증: 이 `rimworld-development` 스킬
- 빌드, UI, 문서, 로깅, 릴리스: 각 작업별 스킬

기존 모드를 수정하는 일반 작업에 새 모드 계획 절차를 강제로 적용하지 않는다. 기존 저장소에 plan.md가 없거나 현재 코드와 불일치해 계획 정리가 실제로 필요한 경우에만 생성·갱신한다.

## 새 모드 또는 기존 프로젝트 준비

1. 저장소 루트와 실제 모드 폴더 구조를 조사한다.
2. Build.bat이 지정하는 C# 프로젝트 파일과 Release 출력 경로를 확인한다.
3. 프로젝트의 AssemblyName과 RootNamespace를 모드에 맞춘다.
4. 코드 네임스페이스, 모드 클래스, Harmony ID, About의 packageId 등 식별자가 일관적인지 확인한다.
5. 새 C# 파일이 SDK 스타일 프로젝트의 자동 포함 위치에 있는지 확인한다.
6. 모든 C# 모드 저장소에 루트 Build.bat이 있는지 확인한다. 없으면 프로젝트 구조와 참조 경로에 맞게 추가한다.
7. 기능에 영향을 주는 XML Def, XML Patch, 번역, 설정 및 관련 프로젝트 파일을 함께 조사한다.

## 코드 분석과 수정

- 먼저 기존 구현과 호출 관계를 조사하고, 현재 동작을 보존하면서 요청 범위만 변경한다.
- RimWorld 1.7 참조 DLL 및 실제 API와 일치하는 타입·멤버만 사용한다. 존재 여부가 확인되지 않은 API를 추측해 만들지 않는다.
- 코드만 보고 XML Def 또는 다른 모드의 동작을 단정하지 않는다. 연결된 XML, 설정과 패치 조건을 읽는다.
- Harmony 패치에서는 대상 메서드의 실제 시그니처, 접근 수준, 실행 시점, 다른 패치와의 상호작용을 확인한다. 가능한 경우 원본 게임 소스와 실제 참조 DLL을 함께 대조한다.
- 사용하지 않는 DLL, NuGet 패키지, 의존 모드, 기능을 임의로 추가하지 않는다.
- 사용자 요청 없이 대규모 리팩터링, 파일 삭제, 폴더 재구성을 하지 않는다.
- 프로젝트별로 반드시 지켜야 하는 동작은 프로젝트의 AI_WORK_GUIDE.md에서 확인한다.


## ThingCategoryDef와 Def 분류 계층

Def의 항목 분류와 이를 소비하는 선택 UI를 수정할 때 다음 사항을 확인한다.

- `ThingCategoryDef`는 게임 내 아이템 분류 계층이며, 저장고·운반·필터 등에도 영향을 줄 수 있다. 특정 설정창의 UI 그룹만 필요한지, 게임 내에서도 의미 있는 실제 아이템 분류가 필요한지 먼저 결정한다.
- 설정창/프레임워크의 적용 대상 탭이 `ThingDef.thingCategories`를 읽는지 소스를 확인한다. 탭 레이아웃의 한계라고 추측하기 전에 실제 데이터 공급 경로와 카테고리 탐색 로직을 확인한다.
- 실제 게임 분류가 필요하다면 `ThingCategoryDef`에 부모-자식 계층을 정의하고, 각 ThingDef 또는 적절한 하위 추상 Def에 가장 구체적인 카테고리를 지정한다.
- 공통 추상 Def에서 상위 카테고리를 일괄 지정하면 자식 Def가 같은 그룹으로 묶일 수 있다. 하위 유형별 분류가 필요하면 공통 부모의 분류와 하위 Def의 분류를 분리하고, XML 상속 후 최종 `thingCategories`가 어떻게 구성되는지 검증한다.
- `ApparelLayerDef`, `BodyPartGroupDef`, `ThingCategoryDef`, UI 탭은 각각 다른 개념이다. 착용 레이어나 신체 커버 범위를 의미 카테고리 대신 사용하지 않는다.
- 런타임 Def 수정이나 생성 코드가 XML 분류를 덮어쓰지 않는지 확인한다. 모든 Def에 동일한 상위 카테고리를 무조건 추가하지 않으며, 기존 타 모드 카테고리를 보존하고 모드 소유 카테고리만 중복 없이 갱신한다.
- 목적이 UI 전용 그룹이라면 `ThingCategoryDef`를 편의상 추가하지 않는다. 프레임워크의 별도 그룹화 API/공급자를 사용하거나 필요한 확장을 설계한다. 해당 확장 API가 실제 존재한다고 가정하지 않는다.
- 검증은 XML 계층, 최종 Def의 카테고리 값, 적용 대상 탭 표시, 저장고 필터 동작을 분리해 수행한다. 확인하지 않은 게임 내 결과를 완료로 보고하지 않는다.

## Stuff 재료 색상 및 의류 텍스처 색상

완성형 의상·헤드웨어 텍스처에서 Stuff 색상이 원치 않게 적용되면 먼저 제작 레시피의 색상 전달 설정과 ThingDef의 색상 컴포넌트를 구분해 확인한다.

- RimWorld 1.7의 `RecipeMakerProperties.useIngredientsForColor`는 기본값이 `true`이고 `RecipeDefGenerator`가 이 값을 자동 생성 `RecipeDef.useIngredientsForColor`에 복사한다. Stuff 재료는 필요하지만 재료 색상이 완성형 텍스처에 덮이지 않아야 하면 공통 ThingDef의 `recipeMaker.useIngredientsForColor=false`를 지정한다.
- 이 플래그는 재료 색상 전달만 제어한다. Stuff 요구량, `stuffCategories`, 재료 선택 필터, Stuff 고유의 스탯 및 게임 효과를 제거하지 않는다. RecipeDef를 런타임에 재생성·갱신하는 경우 `RecipeDef.useIngredientsForColor`도 Maker 값과 동기화한다.
- `CompColorable`은 Stuff 색상 전달을 제어하는 기능이 아니라 아이템의 수동 색상 변경을 지원하는 컴포넌트다. 수동 색상 변경이 필요하지 않은 완성형 텍스처 의류라면 Def에서 제거할 수 있고, 색상 변경이 필요한 경우 유지한다.
- 컴포넌트 제거 시 `comps Inherit="False"`로 전체 상속 목록을 비우지 않는다. 원본 `ThingDef.comps` 목록을 보존하고 `CompColorable`만 선택적으로 제거한다. 런타임 옵션으로 적용한다면 원본 목록을 스냅샷으로 보관하고 재적용 시 복원한 다음 필터링해 다른 컴포넌트 손실을 방지한다.
- `ColorGenerator_Options`를 사용하는 아이템에서 완성형 텍스처의 추가 틴트를 막으려면 단일 색상을 RGBA(1,1,1,1)로 설정한다. `graphicData.color`도 흰색으로 지정하고, 텍스처 구조에 맞는 `graphicClass` 및 `shaderType`을 확인한다. 중립 색상 생성기만으로 Stuff 색상 전달이 차단된다고 가정하지 않는다.
- 바닥 드로잉과 착용 그래픽, 여러 Stuff 재료, 다른 조명에서 검증한다. `Beauty`는 바닥 환경 미관이며 렌더링 색상 설정과 별개다.
- `followStuffColor` 등 RimWorld 1.7에 존재가 확인되지 않은 필드를 추측해 추가하지 않는다. Core의 `RecipeMakerProperties`, `RecipeDefGenerator`, 참조 DLL을 확인한다.

## Bills 작업대 및 작업 유형 연결

`Building_WorkTable` 기반 작업대를 구현하거나 다른 작업대 Def를 추가할 때는 레시피 등록과 폰의 자동 작업 스케줄 연결을 별도로 구현한다.

- `ThingDef.recipeMaker.recipeUsers` (자동 생성 레시피) 또는 `RecipeDef.recipeUsers` (명시적 레시피)는 작업대에서 해당 레시피를 사용할 수 있는지 결정한다.
- `WorkGiverDef.workType`이 폰의 작업 우선순위에 표시되는 `WorkTypeDef`를 결정하고, `WorkGiverDef.fixedBillGiverDefs`는 해당 Bill 작업자가 처리할 수 있는 고정 작업대 Def를 제한한다.
- `recipeUsers`에 작업대를 넣는 것만으로 `fixedBillGiverDefs`가 자동 갱신되지 않는다. 같은 기능의 RimWorld 1.7 바닐라 WorkGiverDef를 찾아 작업대 Def를 추가한다.
- 바닐라 작업 유형으로 충분하면 기존 WorkGiver/WorkType을 재사용한다. 새 WorkTypeDef를 추가하거나 ThingDef에 `workType` 필드를 임의로 작성하지 않는다.
- 실제 WorkGiver 코드가 `fixedBillGiverDefs` 외의 탐색 조건을 사용한다면 C# 구현과 Def 필드를 모두 확인해 해당 조건까지 충족한다.
- 패치 XPath는 대상 Def와 목록이 실제로 존재하는지 검증한다. 이미 등록된 작업대를 중복 추가하지 않도록 조건을 둔다.

확인 순서:
1. RimWorld 1.7 Core의 동일 유형 작업대와 WorkGiverDef를 찾는다.
2. WorkGiverDef의 `workType`과 작업대 탐색 목록을 확인한다.
3. 레시피 사용자 목록과 Bill UI가 따로 올바르게 연결되었는지 확인한다.
4. XML Patch 적용 및 중복 방지를 확인한다.
5. 게임에서 Bills 탭, 레시피 목록, 활성화된 WorkType을 가진 폰의 자동 작업 시작, 상호작용 셀 접근 및 작업 완료를 각각 테스트한다.

## GitHub 소스 링크를 정확히 읽기

저장소 루트 URL과 개별 파일 blob URL은 다르다. 저장소 첫 화면을 보았다는 사실은 C# 소스를 읽었다는 뜻이 아니다.

- 파일 링크에서 소유자, 저장소, 브랜치 또는 태그, 파일 경로를 확인한다.
- GitHub blob 페이지나 GitHub 연결 도구/API로 실제 파일 내용을 가져온다.
- blob 페이지에서 원문을 얻지 못하면 Raw URL 또는 GitHub Contents API를 사용한다.
- Raw URL 변환은 github.com의 /blob/ 구간을 제거하고 raw.githubusercontent.com으로 바꾸는 방식이다. 브랜치와 경로는 그대로 유지한다.
- Contents API 예시: https://api.github.com/repos/OWNER/REPO/contents/PATH?ref=BRANCH
- 작업 대상 한 파일만 읽고 전체 동작을 단정하지 않는다. 호출하는 코드, 호출되는 코드, XML Def/Patch, 설정, 번역, csproj 등 연결된 파일도 각각 확인한다.
- 실제 파일 내용에 접근하지 못하면 접근 실패와 확인하지 못한 파일을 보고한다. 확인하지 않은 내용을 읽었다고 주장하지 않는다.

## RimWorldLilly 재사용 코드 조사

새 C# 기능을 작성하거나 기존 시스템을 다른 모드로 포팅하기 전에 [rimworld-reuse-catalog 스킬](../rimworld-reuse-catalog/SKILL.md)과 [중앙 재사용 코드 카탈로그](../../../docs/REUSABLE-CODE-CATALOG.md)를 읽는다.

- 같은 기능이나 인접한 기능을 가진 RimWorldLilly 저장소가 있는지 먼저 검색한다.
- 카탈로그의 실제 브랜치와 파일 경로로 이동해 핵심 구현, 호출 관계, 관련 XML/Def, 프로젝트 참조와 의존성을 읽는다.
- 카탈로그에 경로 확인으로 표시된 항목은 C# 본문을 확인하기 전까지 재사용 가능성이 검증된 것으로 취급하지 않는다.
- 직접 복사, 기능 단위 포팅, 아키텍처 참고, 참조 전용 중 적용 방식을 구분한다. 다른 모드의 Assembly 참조나 필수 의존성을 임의로 추가하지 않는다.
- 다른 모드에서도 활용할 수 있는 코드·UI·데이터 처리·캐시·Def 생성·호환성 기능을 추가·수정·삭제했다면 같은 작업에서 중앙 카탈로그를 갱신한다. 범용 재사용 가치가 없다면 무조건 등재하지 말고 그 이유를 작업 보고에 남긴다.
- 빌드 또는 게임 실행을 수행하지 않았다면 소스 조사와 테스트 완료를 구분해 기록한다.

## RimWorldLib 소스 참조

게임 내부 동작 및 패치 대상을 조사할 때 [RimWorldLib Assembly-CSharp 소스](https://github.com/RimWorldLilly/RimWorldLib/tree/main/Assembly-CSharp)를 참고할 수 있다.

소스에서 확인한 타입·메서드·필드가 현재 RimWorld 1.7 참조 DLL에도 존재하는지 최종 확인한다. 소스 저장소만으로 실제 빌드 환경의 API를 보증하지 않는다.

## 완료 확인

- [ ] 대상 RimWorld 버전과 .NET SDK 기준을 확인했다.
- [ ] 기존 프로젝트 파일, Build.bat, 참조 및 출력 경로를 확인했다.
- [ ] 수정 대상과 연관된 C#, XML, Def, Patch, 설정 및 번역을 조사했다.
- [ ] 존재가 검증된 API만 사용했다.
- [ ] AssemblyName, RootNamespace, Harmony ID 및 packageId의 일관성을 확인했다.
- [ ] 프로젝트 고유 주의사항과 사용자 확정 설계를 유지했다.
- [ ] 재사용 가능한 기능 변경이면 중앙 코드 카탈로그를 확인하고 같은 작업에서 갱신했다.
- [ ] 빌드 검증이 필요하면 rimworld-build 스킬의 절차를 따랐다.
