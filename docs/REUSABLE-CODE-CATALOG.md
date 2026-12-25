# RimWorldLilly 재사용 코드 카탈로그

이 문서는 RimWorldLilly 조직의 각 모드에서 다른 모드로 가져오거나 설계 참고할 수 있는 코드, UI, 데이터 처리, 호환성 패턴을 찾기 위한 중앙 색인이다. 공용 DLL이나 안정된 API를 제공하는 라이브러리는 아니다.

## 사용 원칙과 확인 상태

- 기준 버전은 RimWorld 1.7이다. 다른 버전 폴더와 구형 저장소는 현재 1.7 구현으로 간주하지 않는다.
- **소스 확인**은 핵심 C# 파일의 실제 본문을 열어 확인했다는 뜻이다. **경로 확인**은 저장소 트리에서 파일·폴더 구조만 확인했다는 뜻이다. 경로 확인 항목은 사용 전에 README, AI_WORK_GUIDE, 코드 본문, 프로젝트 참조와 호출 관계를 추가로 조사한다.
- 소스 확인은 컴파일, 게임 내 실행 또는 UI 테스트를 의미하지 않는다. 빌드/런타임 검증을 따로 하지 않은 경우 테스트 완료로 간주하지 않는다.
- 재사용 수준은 직접 복사 후보, 기능 단위 포팅, 아키텍처 참고, 참조 전용으로 나눈다. 직접 복사 후보도 그대로 빌드된다는 보장은 없다.
- 기본 원칙은 필요한 코드만 대상 모드의 Source에 포팅하고 프로젝트 의존성을 새로 만들지 않는 것이다. 다른 모드의 DLL 참조나 필수 의존 모드를 추가하기 전에 영향을 검토한다.
- Harmony, Reflection, 비공개 필드, DefDatabase 런타임 등록, Scribe, Unity Texture/GUI는 게임 버전과 실행 시점에 민감하다. 소스 파일만 복사하지 말고 RimWorld 1.7 API, 호출 순서, 캐시와 저장 호환성을 확인한다.
- 다른 모드의 원작자 코드, 콘텐츠, 텍스처를 가져올 때는 실제 저장소의 라이선스와 크레딧 조건을 확인한다. 이 카탈로그는 재사용 허가를 대신하지 않는다.
- 2026-12-25 기준 색인이다. 조직의 모든 저장소를 동일한 깊이로 코드 리뷰한 것은 아니다.

## 재사용 가치가 높은 구현

| 저장소 및 원본 파일 | 활용할 수 있는 코드·패턴 | 재사용 수준 및 이식 시 주의사항 |
|---|---|---|
| [RimWorldModBase: Source/MyLog.cs](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Source/MyLog.cs) | 모드 어셈블리명, 호출 클래스/메서드/라인, 메시지 종류별 색상, Debug 설정 콜백, 예외 전체 출력, 표시 항목 플래그를 지원하는 MyLog | **직접 복사 후보 · 소스 확인.** 별도 공유 DLL이 아니라 각 모드 어셈블리에 소스를 포함하는 방식이다. DebugEnabledProvider를 해당 모드 설정에 연결한다. Verse.Log를 사용하므로 RimLogging은 필수 의존성이 아니다. 표시 정책은 [rimworld-logging 스킬](../.agents/skills/rimworld-logging/SKILL.md)을 기준으로 한다. |
| [RimWorldModBase: ModUI.cs](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Source/ModUI.cs), [Settings.cs](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Source/Settings.cs), [Patch.cs](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Source/Patch.cs), [Startup.cs](https://github.com/RimWorldLilly/RimWorldModBase/blob/master/Source/Startup.cs) | ModSettings 초기화, 옵션 UI 기본 형태, 설정에 따른 Harmony 등록·해제, 시작 시점 패치 실행 구조 | **템플릿 참고 · 소스 확인.** 샘플 진입점과 설정 수명주기를 프로젝트에 맞게 구성한다. 기존 프로젝트 구조를 템플릿 형태로 강제 변경하지 않는다. |
| [RimWorldLib: Assembly-CSharp](https://github.com/RimWorldLilly/RimWorldLib/tree/main/Assembly-CSharp) | 게임 내부 타입·메서드·필드와 바닐라 구현을 조사하는 참조 소스 | **참조 전용 · 경로 확인.** 게임 API 조사 자료이지 모드 공용 코드가 아니다. 복사하거나 DLL 참조로 추가하지 않는다. 확인한 API가 실제 설치된 RimWorld 1.7 참조 DLL에도 존재하는지 최종 확인한다. |
| [Lilly-Mod-Manager: ModContentFilter.cs](https://github.com/RimWorldLilly/Lilly-Mod-Manager/blob/main/Source/ModContentFilter.cs) | 모드 폴더의 C#·DLL·Patches·Defs를 조사해 Harmony 패치/XML 패치/Def 추가 여부를 분류하고 PackageId와 루트 경로 기준으로 캐시 | **기능 단위 포팅 · 소스 확인.** 설치 모드 분류기에 유용하다. 재귀 파일 검색과 DLL 전체 읽기는 비용이 크므로 캐시 수명, 재검색 시점, 작업 스레드를 설계해야 한다. |
| [Lilly-Mod-Manager: ManagerPresetStorage.cs](https://github.com/RimWorldLilly/Lilly-Mod-Manager/blob/main/Source/ManagerPresetStorage.cs) | Config 폴더에 XML 프리셋을 개별 저장·로드하고 파일명을 정리하며, 이전 ModSettings 내부 프리셋을 개별 파일로 마이그레이션 | **기능 단위 포팅 · 소스 확인.** Scribe 루트명, 모델, 경로를 대상 모드에 맞춘다. 이전 데이터를 제거하기 전에 파일 저장 성공을 확인하는 마이그레이션 순서를 유지한다. |
| [Lilly-Mod-Manager: ManagerUiMetrics.cs](https://github.com/RimWorldLilly/Lilly-Mod-Manager/blob/main/Source/ManagerUiMetrics.cs) | 현재 GUI 스킨에서 가로·세로 스크롤바의 실제 크기를 구하고 안전한 기본값 제공 | **직접 복사 후보 · 소스 확인.** 스크롤바 폭을 고정값으로 가정해 UI가 겹치는 창에 활용할 수 있다. |
| [Lilly-Mod-Manager: Source 전체](https://github.com/RimWorldLilly/Lilly-Mod-Manager/tree/main/Source) | 모드 목록, 검색·필터, 카테고리/태그 사이드바, 선택/드래그, 의존성 검사, 프리셋 비교, 상세 패널 및 Workshop 미리보기 | **아키텍처 참고 · 경로 확인 및 AI 가이드 확인.** UI는 다수 partial 파일과 데이터 처리·캐시가 연결되어 있다. 게임 내 모드와 별도 Desktop EXE는 서로 다른 빌드 대상이므로 구분한다. 단일 렌더링 파일만 떼어 복사하지 않는다. |
| [Lilly-Bill-Presets: DefIdentity.cs](https://github.com/RimWorldLilly/Lilly-Bill-Presets/blob/main/Source/DefIdentity.cs), [DefSelectionWindow.cs](https://github.com/RimWorldLilly/Lilly-Bill-Presets/blob/main/Source/DefSelectionWindow.cs) | PackageId + DefName 기반 안정적인 Def 키, 구버전 DefName 단독 키 마이그레이션, 모드별 선택 목록, 레시피 결과 ThingCategoryDef의 부모 카테고리 필터 | **기능 단위 포팅 · 소스 확인.** 같은 DefName을 가진 서로 다른 모드의 Def 충돌을 방지한다. 선택 모델·검색·렌더링을 대상 모드 데이터 구조에서 분리한다. |
| [Lilly-Bill-Presets: Patches.cs](https://github.com/RimWorldLilly/Lilly-Bill-Presets/blob/main/Source/Patches.cs) | 새 Bill을 ConditionalWeakTable에 임시 표시하고 BillStack에 추가될 때 프리셋 기본값 적용 | **아키텍처 참고 · 소스 확인.** Bill 생성과 실제 BillStack 등록 시점을 분리하는 패턴이다. Bill 수명과 예외 경로를 확인하고 대상 모드의 적용 시점에 맞춘다. |
| [BulkRecipeGenerator: DefIdentity.cs](https://github.com/RimWorldLilly/BulkRecipeGenerator/blob/main/Source/Ad2mod/DefIdentity.cs), [DefSelectionWindow.cs](https://github.com/RimWorldLilly/BulkRecipeGenerator/blob/main/Source/Ad2mod/DefSelectionWindow.cs) | 모드별 제작법·제작대 선택, Def 키 마이그레이션, 레시피 생산물의 ThingCategoryDef 계층 분류 | **기능 단위 포팅 · 소스 확인.** Bill Presets와 유사한 로직이 있으므로 양쪽을 비교해 공통 알고리즘만 가져온다. BulkRecipeGenerator는 자체 생성 레시피 제외 조건이 추가되어 있다. 어느 한쪽을 무조건 최신·우수 버전으로 간주하지 않는다. |
| [Lilly-Apparel-Stat-Cloner: ApparelDefGenerator.cs](https://github.com/RimWorldLilly/Lilly-Apparel-Stat-Cloner/blob/main/Source/Generation/ApparelDefGenerator.cs), [ApparelDefBootstrap.cs](https://github.com/RimWorldLilly/Lilly-Apparel-Stat-Cloner/blob/main/Source/Initialization/ApparelDefBootstrap.cs) | 원본 의류 ThingDef 복제, 스탯·태그·착용 부위·카테고리·제작대·작업량·재료 설정 적용, 미등록 미리보기 Def 생성, 이미 생성된 의류의 제작 설정 즉시 갱신 | **기능 단위 포팅 · 소스 확인.** DefDatabase 등록, shortHash, RecipeDef 생성, 그래픽/아이콘과 제작대 캐시 갱신이 연결되어 있다. MemberwiseClone 및 private reflection 의존부는 1.7 실제 API와 실행 환경을 별도 확인한다. |
| [Lilly-Apparel-Stat-Cloner: ApparelStatFactorsExtension.cs](https://github.com/RimWorldLilly/Lilly-Apparel-Stat-Cloner/blob/main/Source/Defs/ApparelStatFactorsExtension.cs) | DefModExtension에 의류용 StatFactor 목록을 저장하고 StatWorker Harmony 처리에서 활용하는 데이터 구조 | **기능 단위 포팅 · 소스 확인.** 대상 스탯의 실제 계산 순서, 다른 패치와의 상호작용, 기본값 처리를 함께 검증한다. |
| [Lilly-Equipment-Def-Preset-Creator: EquipmentDefGenerator.cs](https://github.com/RimWorldLilly/Lilly-Equipment-Def-Preset-Creator/blob/main/Source/Generation/EquipmentDefGenerator.cs) | 프리셋별 장비 Def 복제 및 런타임 갱신, 원본 Def가 누락된 경우 기존 생성 결과 보존, RecipeDef와 아이콘/그래픽 캐시 갱신 | **아키텍처 참고 · 소스 확인.** 의류 스탯 클로너와 유사해 보여도 프리셋 모델·삭제/보존 정책·지원 장비 범위가 다르다. |
| [Lilly-Equipment-Def-Preset-Creator: CustomApparelLayerManager.cs](https://github.com/RimWorldLilly/Lilly-Equipment-Def-Preset-Creator/blob/main/Source/Generation/CustomApparelLayerManager.cs) | 런타임 ApparelLayerDef 생성, DefName 검증, shortHash 중복 회피, 기존 Def 덮어쓰기 방지, 자체 생성 레이어만 갱신 | **기능 단위 포팅 · 소스 확인.** Def 등록과 shortHash dictionary 갱신 순서를 확인한다. |
| [Lilly-Clothes: apparel art skill](https://github.com/RimWorldLilly/Lilly-Clothes/blob/main/.agents/skills/rimworld-apparel-art/SKILL.md), [hairstyle art skill](https://github.com/RimWorldLilly/Lilly-Clothes/blob/main/.agents/skills/rimworld-hairstyle-art/SKILL.md) | 의상·헤어 기준 텍스처 조사, PNG 크기/방향/체형 검사, 의상 Def 상속·레이어 및 헤어스타일 제작 지침 | **아트 작업 지침 참고 · 소스 확인.** 아트 작업에서만 읽는다. Lilly-Clothes 전용 경로, DefName, 콘텐츠 범위와 픽셀 제약을 다른 모드의 공통 규칙으로 강제하지 않는다. |
| [Lilly-Custom-Gene: GeneDefConfigurator.cs](https://github.com/RimWorldLilly/Lilly-Custom-Gene/blob/main/Source/Gene/GeneDefConfigurator.cs) | GeneDef 기준값을 캡처하고 복구한 뒤 저장 설정을 다시 적용하는 구성기, Biotech 기능 검사, 유전자 관련 값 일괄 반영 | **도메인 로직 참고 · 소스 확인.** GeneDef/Biotech 의존성이 강하다. 반복 적용 시 누적 변경을 방지하는 baseline 복구 패턴이 유용하다. |
| [Lilly-Custom-Gene: FixedPawnGenerateIntegration.cs](https://github.com/RimWorldLilly/Lilly-Custom-Gene/blob/main/Source/Compatibility/FixedPawnGenerateIntegration.cs) | Fixed Pawn Generate를 Reflection으로 감지하고 지원 메서드가 있을 때만 선택적 Harmony 패치 설치 | **선택적 호환성 패턴 · 소스 확인.** 컴파일 시 상대 모드 DLL을 참조하지 않는다. 상대 모드의 타입명·메서드·인자 시그니처를 확인하고, 미지원 버전에서는 통합을 생략한다. |
| [Lilly-Custom-Gene: TargetDefPickerWindow.cs](https://github.com/RimWorldLilly/Lilly-Custom-Gene/blob/main/Source/UI/TargetDefPickerWindow.cs) | 대형 Def 검색창, 모드별 묶음 표시, 전체/선택/미선택 필터, 검색 결과 일괄 선택·해제 | **UI 패턴 포팅 · 소스 확인.** 화면에 보이는 결과와 저장된 선택 상태를 분리한다. |
| [RimWorldDebugTools: ObjectCategoryProvider.cs](https://github.com/RimWorldLilly/RimWorldDebugTools/blob/main/Source/UI/ObjectCreation/ObjectCategoryProvider.cs) | ThingDef를 건물 DesignationCategoryDef, 아이템/식물 ThingCategoryDef 계층으로 분류하고 결과 캐싱 | **기능 단위 포팅 · 소스 확인.** Def 선택창, 스폰 UI, 콘텐츠 브라우저에서 유용하다. 분류되지 않은 Def 처리와 대상 ThingDef 필터는 목적에 맞게 조정한다. |
| [RimWorldDebugTools: PawnTileImageCache.cs](https://github.com/RimWorldLilly/RimWorldDebugTools/blob/main/Source/UI/PawnGeneration/PawnTileImageCache.cs) | Pawn 외형 서명과 그래픽 경로를 조합해 PNG 썸네일을 디스크/메모리에 캐싱하고 오래된 Texture 폐기 | **아키텍처 참고 · 소스 확인.** 대량 폰 목록과 미리보기 UI에 유용하다. Texture 생성·파괴는 Unity 메인 스레드에서 처리하고 서명, 파일 캐시 버전, 메모리 해제 정책을 유지한다. |
| [RimWorldDebugTools: ObjectCreation](https://github.com/RimWorldLilly/RimWorldDebugTools/tree/main/Source/UI/ObjectCreation), [PawnGeneration](https://github.com/RimWorldLilly/RimWorldDebugTools/tree/main/Source/UI/PawnGeneration) | 대량 Def 타일, 검색/분류 트리, 설정 바, 스폰 큐, 폰 타일 UI | **아키텍처 참고 · 경로 확인.** 페이지·데이터 공급자·그리드·캐시의 경계를 확인하고 필요한 부분만 포팅한다. |
| [Small-Footprint: BuildingSelectionWindow.cs](https://github.com/RimWorldLilly/Small-Footprint/blob/main/Source/BuildingSelectionWindow.cs) | 모드·카테고리·구조물 3열 선택 UI, 80px 아이콘 타일, 검색/스크롤, 임시 선택 후 저장 또는 취소 | **UI 패턴 포팅 · 소스 확인.** 편집 중인 workingSelection을 즉시 저장하지 않고 저장 버튼에서 확정하는 구조가 유용하다. |
| [SaveMaps: BlueprintUtility.cs](https://github.com/RimWorldLilly/SaveMaps/blob/main/Source/LocationGeneration/BlueprintUtility.cs) | 지도에서 Pawn·건물·아이템·식물·지형·지붕을 분리 수집하고 청사진 및 PNG 미리보기 저장 | **기능 단위 포팅 · 소스 확인.** 저장 범위와 포함 콘텐츠를 분리하는 패턴이 유용하다. Map·World 참조와 저장 시점을 검증한다. |
| [SaveMapImport: SaveGameMapReader.cs](https://github.com/RimWorldLilly/SaveMapImport/blob/main/Source/SaveGameMapReader.cs), [SourceMapImporter.cs](https://github.com/RimWorldLilly/SaveMapImport/blob/main/Source/SourceMapImporter.cs) | 저장 파일을 읽기 전용 XML로 분석해 지도 정보를 읽고 Scribe로 선택 지도를 임시 역직렬화한 뒤 대상 지도에 데이터 이식 | **고위험 아키텍처 참고 · 소스 확인.** Scribe cross-reference, Faction/Ideo/MapParent 수명주기와 임시 Map Dispose가 얽혀 있다. 부분 복사하지 말고 원본 세이브 비수정과 실패 시 대상 보존을 검증한다. |
| [DefaultsMod: 1.7 Policies](https://github.com/RimWorldLilly/DefaultsMod/tree/experimental/1.7/Source/Policies), [AI_WORK_GUIDE](https://github.com/RimWorldLilly/DefaultsMod/blob/experimental/AI_WORK_GUIDE.md) | 정책 데이터베이스 지연 초기화, null 안전 패치 선등록, 바닐라 기본값 스냅샷, 설정 카테고리 활성화 구조 | **아키텍처 참고 · AI 가이드/경로 확인.** 브랜치는 experimental이며 1.7 경로만 검토한다. 1.5/1.6 코드를 1.7로 간주하지 않는다. 원작자 1trickPwnyta의 출처·라이선스 표기를 유지한다. |
| [Lilly-Custom-Storyteller: CustomStorytellerDefManager.cs](https://github.com/RimWorldLilly/Lilly-Custom-Storyteller/blob/main/Source/CustomStorytellerDefManager.cs) | 저장 프로필에 따라 StorytellerDef 복제, 컴포넌트 구성/필드 오버라이드, 런타임 등록 및 Reflection 기반 제거 | **아키텍처 참고 · 소스 확인.** DefDatabase 등록·제거, ResolveReferences, 기존 참조와 캐시를 확인한다. |
| [Lilly-Custom-Storyteller: CustomStorytellerGameComponent.cs](https://github.com/RimWorldLilly/Lilly-Custom-Storyteller/blob/main/Source/CustomStorytellerGameComponent.cs) | GameComponent 주기 검사와 Scribe로 저장하는 이벤트 일정 진행 상태 | **기능 단위 포팅 · 소스 확인.** Tick 간격, 중복 이벤트 실행, 조건 미충족 시 다음 실행 시점, 세이브 호환성을 검증한다. |
| [Force-Raid-Direction: WorldDirectionResolver.cs](https://github.com/RimWorldLilly/Force-Raid-Direction/blob/master/Source/WorldDirectionResolver.cs), [SpawnBandUtility.cs](https://github.com/RimWorldLilly/Force-Raid-Direction/blob/master/Source/SpawnBandUtility.cs) | 월드 구면 좌표의 접평면 방향 계산, 4/8 방향 가중치, 지도 가장자리/모서리 스폰 CellRect 계산 | **알고리즘 참고 · 소스 확인.** 좌표계와 Left/Right 매핑은 모드 고유 기준일 수 있으므로 다른 용도에 적용하기 전 수학적 기준을 다시 검증한다. |
| [Lilly-Bulk-Pack-Hack: BulkCommandUtility.cs](https://github.com/RimWorldLilly/Lilly-Bulk-Pack-Hack/blob/main/Source/BulkCommandUtility.cs) | 현재 지도 대상 일괄 지정·작업 예약, 소유권·해킹·상자 열림 상태 등을 고려한 대상 필터 | **도메인 로직 참고 · 소스 확인.** Designation과 vanilla WorkGiver 동작을 보존하는 대량 처리 사례다. 대상 작업의 실제 허용 조건을 대조한다. |
| [Lilly-Universal-Transport-Packing: TransferableSelectionUtility.cs](https://github.com/RimWorldLilly/Lilly-Universal-Transport-Packing/blob/main/Source/Utilities/TransferableSelectionUtility.cs) | TransferableOneWay 목록의 Pawn/아이템 정렬, 전체 선택, Pawn 수량 선택, 적재량 기준 아이템 채우기, 버튼 UI | **기능 단위 포팅 · 소스 확인.** 특정 Dialog의 private field를 별도 패치에서 전달받는다. 적재 가능량 계산과 대상을 사용하는 수송 UI를 확인한다. |
| [Lilly-Passenger-Shuttle-Packing: DialogLoadTransportersPatch.cs](https://github.com/RimWorldLilly/Lilly-Passenger-Shuttle-Packing/blob/main/Source/Patches/DialogLoadTransportersPatch.cs), [Lilly-Ancient-Hatch-Packing: Dialog_EnterPortal_DoBottomButtons_Patch.cs](https://github.com/RimWorldLilly/Lilly-Ancient-Hatch-Packing/blob/main/Source/Patches/Dialog_EnterPortal_DoBottomButtons_Patch.cs) | 수송선/포털 등 서로 다른 선택 Dialog에 일괄 선택 기능을 연결하는 Harmony 패치 | **대상별 연결 예제 · 경로 확인.** TransferableSelectionUtility 같은 공통 처리와 특정 Dialog 연결부를 분리한다. |
| [Auto-Seller-Plus-By-Lilly: AutoSellerPlusRecovery.cs](https://github.com/RimWorldLilly/Auto-Seller-Plus-By-Lilly/blob/main/Source/AutoSellerPlusRecovery.cs) | 다른 모드의 규칙 컴포넌트 목록을 복구하고 MapComponent fallback, Reflection 접근 및 중복 진단 로그 적용 | **호환성 패턴 참고 · 소스 확인.** Auto Seller/ASLib 타입과 강하게 결합되어 있다. 일반 유틸리티로 복사하지 말고 선택적 복구 패턴만 참고한다. |
| [Auto-Prisoner-Manager: AutoPrisonerManagerLogic.cs](https://github.com/RimWorldLilly/Auto-Prisoner-Manager/blob/main/Source/AutoPrisonerManagerLogic.cs) | 포로 석방 시 예상 goodwill 산정, 진영 상태·정착지 공격 제한 검사, 자동 판매 방지 결정 | **게임 규칙 참고 · 소스 확인.** goodwill 바닐라 계산과 Reflection 접근 대상을 현재 게임 소스 및 DLL과 대조한다. |
| [Better-Inspect-Pane: AnchorScope.cs](https://github.com/RimWorldLilly/Better-Inspect-Pane/blob/main/Better%20Inspect%20Pane/AnchorScope.cs), [FontSizeScope.cs](https://github.com/RimWorldLilly/Better-Inspect-Pane/blob/main/Better%20Inspect%20Pane/FontSizeScope.cs), [WordWrapScope.cs](https://github.com/RimWorldLilly/Better-Inspect-Pane/blob/main/Better%20Inspect%20Pane/WordWrapScope.cs) | IDisposable scope로 Text.Anchor, 폰트 크기, WordWrap의 이전 전역 GUI 상태를 저장하고 복구 | **직접 복사 후보 · 소스 확인.** using 구문으로 조기 반환·예외에서도 Dispose되게 한다. 원본 코드 라이선스를 확인한다. |

## 나머지 저장소 및 추가 후보 색인

아래는 저장소 기본 브랜치의 파일 트리와 경로를 기준으로 기록한 후보이다. 실제 파일 본문과 호출 관계까지 검토하지 않은 항목은 **경로 확인** 상태이며, 재사용 전에 소스 확인이 필요하다. 단일 목적 패치나 Def/XML 콘텐츠는 억지로 공용 코드로 만들지 않는다.

| 저장소 | 조사된 코드 후보 | 확인 상태와 용도 |
|---|---|---|
| [MiningCoDrillTurretLilly](https://github.com/RimWorldLilly/MiningCoDrillTurretLilly/tree/main/Source) | DrillTurret Building, JobDriver, WorkGiver, Util, Alert | 경로 확인. 채굴 장치·작업 예약 구조 참고 |
| [CaptureThemLillyPatch](https://github.com/RimWorldLilly/CaptureThemLillyPatch/tree/master/CaptureThemPatch) | ModPatch, ModUI, MyLog, Settings, Startup | 경로 확인. 구형 모드 스캐폴드·로그 예제 |
| [MeteoriteMineablesPatch](https://github.com/RimWorldLilly/MeteoriteMineablesPatch/tree/master/MeteoriteMineablesPatch) | ModUI, MyLog, Settings | 경로 확인. 구형 설정 UI |
| [ResourcePodGenerate](https://github.com/RimWorldLilly/ResourcePodGenerate/tree/master/Source) | ModPatch, ModUI, Settings | 경로 확인. 설정형 패치 |
| [GravshipThrusterNoBlockedPatch](https://github.com/RimWorldLilly/GravshipThrusterNoBlockedPatch/tree/master/GravshipThrusterBlocked_Patch) | HarmonyX, ModUI, MyLog, Patch, Settings, Startup | 경로 확인. 설정으로 Harmony 패치 제어 |
| [ClaimableAndDeconstructible](https://github.com/RimWorldLilly/ClaimableAndDeconstructible/tree/master/Source) | ModUI, Patches, Settings, Startup | 경로 확인. Claim/Deconstruct 조건 패치 |
| [WealthDisplayNoLogPatch](https://github.com/RimWorldLilly/WealthDisplayNoLogPatch/tree/master/Mod) | HarmonyX, ModUI, MyLog, Patch, Settings, Startup | 경로 확인. 구형 모드 스캐폴드 |
| [MaxFishPopulation](https://github.com/RimWorldLilly/MaxFishPopulation/tree/master/Mod), [TryStartCarryNoErr](https://github.com/RimWorldLilly/TryStartCarryNoErr/tree/master/Mod) | MyLog, HarmonyX, ModUI, Settings, Patch, Startup | 경로 확인. 구형 스캐폴드; Base 템플릿 우선 |
| [PlantsPatch](https://github.com/RimWorldLilly/PlantsPatch/tree/master/Mod), [PlantsPatch2](https://github.com/RimWorldLilly/PlantsPatch2/tree/master/Mod) | MyPlant, PlantEnum, PlantFilterType, TreeSetupEntry, Settings | 경로 확인. 식물 분류·필터 로직 후보 |
| [WaterBodyFishMod](https://github.com/RimWorldLilly/WaterBodyFishMod/blob/main/Source/WaterBodyFishMod.cs) | 물 지역/물고기 관련 단일 구현 | 경로 확인. 수중 생태 관련 로직 |
| [ScenarioPartClipboard](https://github.com/RimWorldLilly/ScenarioPartClipboard/blob/main/Source/ScenarioPartClipboard.cs) | 시나리오 Part 복사·붙여넣기 및 드래그 UI | 경로 확인. Scenario 설정/클립보드 패턴 |
| [Deterioration-Rate-Configuration](https://github.com/RimWorldLilly/Deterioration-Rate-Configuration/tree/main/Source) | DetSettings, Deterioration, Patches | 경로 확인. 열화율 설정과 패치 |
| [StopRotting](https://github.com/RimWorldLilly/StopRotting/tree/main/Source), [StopEnvironmentalDeterioration](https://github.com/RimWorldLilly/StopEnvironmentalDeterioration/tree/main/Source) | 부패/환경 열화 차단 코드 | 경로 확인. 특정 게임 규칙 패치 |
| [Electromagnetic-Pulse-Scanner: 1.7](https://github.com/RimWorldLilly/Electromagnetic-Pulse-Scanner/tree/main/Source/1.7) | Building, Comp, JobDriver, WorkGiver, EPGAutoMineUtility | 경로 확인. 스캐너·채굴 작업 파이프라인 |
| [Wide-Deep-Drill-Plus](https://github.com/RimWorldLilly/Wide-Deep-Drill-Plus/blob/main/Source/WideDeepDrillPlus.cs) | 광역 심층 채굴 처리 | 경로 확인. 채굴 범위 확장 |
| [Cheat-Work](https://github.com/RimWorldLilly/Cheat-Work/tree/main/Source) | 즉시 작업/요리/낚시/수리 패치, RemoteRecipeIngredientPatch, WorkOutputStorage | 경로 확인. 작업 즉시 완료와 출력물 처리 |
| [Zero-Path-Cost-By-Lilly](https://github.com/RimWorldLilly/Zero-Path-Cost-By-Lilly/tree/main/Source), [Instant-Work-Supply-By-Lilly](https://github.com/RimWorldLilly/Instant-Work-Supply-By-Lilly/tree/main/Source) | 경로 비용 변경, 작업 공급 즉시 처리 | 경로 확인. 단일 목적 Harmony 패치 |
| [Lilly.IntegratedModManager](https://github.com/RimWorldLilly/Lilly.IntegratedModManager/tree/main/Source) | 초기 모드 관리자 구현 | 경로 확인. 확장된 현재 구현은 Lilly-Mod-Manager 우선 |
| [Null-Fix](https://github.com/RimWorldLilly/Null-Fix/tree/main/Source), [Gravship-Null-Thing-Fix](https://github.com/RimWorldLilly/Gravship-Null-Thing-Fix) | Null 방어 관련 패치 | 경로 확인. 문제 상황과 실패 처리 패턴만 참고 |
| [Lilly-Cheat-Edit](https://github.com/RimWorldLilly/Lilly-Cheat-Edit/tree/main/Source) | DefSettingsApplier, ScannerRoofPatch | 경로 확인. Def 설정 적용·지붕 검사 |
| [AutoBuildPlus](https://github.com/RimWorldLilly/AutoBuildPlus/tree/main/ori/AutoBuild) | AutoBuildMap, ConstructionQueueWindow, MaterialShortage, StockMaterials 등 | 경로 확인. 건설 큐·자재 부족·건설 UI 후보. ori 폴더의 원본 출처와 라이선스 확인 |
| [AutoSell](https://github.com/RimWorldLilly/AutoSell/tree/main), [RWAutoSell_Patch](https://github.com/RimWorldLilly/RWAutoSell_Patch/tree/master/RWAutoSell_Patch) | 자동 판매와 패치 코드 | 경로 확인. Auto-Seller-Plus의 호환성 코드와 버전을 비교 |
| [Kivotos-Student-God2](https://github.com/RimWorldLilly/Kivotos-Student-God2/tree/main) | 콘텐츠/Def 중심 저장소 | 기본 브랜치 트리에서 C# 파일 확인 못함. 코드 재사용 대상으로 분류하지 않음 |
| [BlueArchive](https://github.com/RimWorldLilly/BlueArchive/tree/main/FPG_BlueArchive) | Ability/CompProperties, Pawn 확장, Harmony 기능 파일 | 경로 확인. FixedPawnGenerate 등 외부 타입·모드 의존성 확인 |
| [FixedPawnGenerate](https://github.com/RimWorldLilly/FixedPawnGenerate/tree/main/FixedPawnGenerate) | FixedPawnDef/FixedPawnUtility, Pawn 생성·렌더링·컴포넌트·Harmony | 경로 확인. 대규모 독립 모드의 내부 코드를 단순 유틸리티로 복사하지 말고 확장 지점만 조사 |
| [AutoCenterPlan](https://github.com/RimWorldLilly/AutoCenterPlan/tree/main/AutoCenterPlan) | CenterPlan, Designator_CenterPlan, NewMapPatch, MarkResult | 경로 확인. 설계도·지정자 |
| [TradingOptions](https://github.com/RimWorldLilly/TradingOptions/tree/main/TradingOptions) | 상인 재고, 방문 시간, 식량, 가치 배율, StorytellerCompPatcher | 경로 확인. 상인·월드 이벤트 조정 |
| [TradingOptionsOverflowFix](https://github.com/RimWorldLilly/TradingOptionsOverflowFix/tree/main/Source) | TraderCountOverflowPatches | 경로 확인. 정수 overflow 보호 |
| [Lilly.NoBloodRainRage](https://github.com/RimWorldLilly/Lilly.NoBloodRainRage/tree/main/Source) | NoBloodRainRage | 경로 확인. 날씨와 Pawn 반응 패치 |
| [Lilly.AdversaryTileFix](https://github.com/RimWorldLilly/Lilly.AdversaryTileFix/tree/main/Source), [Lilly.StandableBuildings](https://github.com/RimWorldLilly/Lilly.StandableBuildings/tree/main/Mod) | 월드 타일 및 건물 통행 가능성 패치 | 경로 확인. 좁은 목적의 호환성 패치 |
| [Lilly-Transport-Speed](https://github.com/RimWorldLilly/Lilly-Transport-Speed/tree/main/Source) | TransportSpeedMod, TransportSpeedPatches, TransportSpeedSettings | 경로 확인. 운송 속도 옵션 |
| [Shuttle-and-Pod-Settings](https://github.com/RimWorldLilly/Shuttle-and-Pod-Settings/tree/main/Source) | DefSettingsController, LaunchDestinationPatch, 하역/날씨 제한 패치 | 경로 확인. 수송선·Pod Def와 작업 |
| [Lilly-Pawn-Release-Orders](https://github.com/RimWorldLilly/Lilly-Pawn-Release-Orders/tree/main/Source) | ReleasedPawnOrderUtility, ThingOwner.TryDropPawn patch | 경로 확인. Pawn 해제/소유권 전환 |
| [OreYields](https://github.com/RimWorldLilly/OreYields/tree/main/Source/YieldPatch), [RimMoreMinerals](https://github.com/RimWorldLilly/RimMoreMinerals/tree/main/Source) | 채굴 yield/광물 생성·중량 관련 설정과 패치 | 경로 확인. MineableYield와 Stat 확장 |
| [-1001-MorePreciousMineralsContinued](https://github.com/RimWorldLilly/-1001-MorePreciousMineralsContinued/tree/main) | 광물 콘텐츠와 Settings 파일 | 경로 확인. Def/XML 중심 |
| [Lilly-AncientStockpile-Diagnostics](https://github.com/RimWorldLilly/Lilly-AncientStockpile-Diagnostics/tree/main/Source) | RoomGenUtility 배치/벽 부착 진단 패치 | 경로 확인. 고대 저장고 생성 문제 진단 |
| [Lilly-Developer-Tools-Position](https://github.com/RimWorldLilly/Lilly-Developer-Tools-Position/tree/main/Source) | DebugWindowsOpenerPositionPatch, 설정 | 경로 확인. Debug 창 위치 제어 |
| [Roofed-Scanning](https://github.com/RimWorldLilly/Roofed-Scanning/tree/main/Source/RoofedScanning) | ScannerPatch, Entry | 경로 확인. 지붕 아래 스캔 |
| [Lilly-FixedPawnGenerate-DeveloperTools-Patch](https://github.com/RimWorldLilly/Lilly-FixedPawnGenerate-DeveloperTools-Patch/tree/main/Source) | FixedPawnDef 모드 그룹·개발자 도구 연결 | 경로 확인. 선택적 통합과 목록 UI |
| [Lilly.BattleLogSafety](https://github.com/RimWorldLilly/Lilly.BattleLogSafety/tree/main/Source), [Lilly.PawnLoadRecovery](https://github.com/RimWorldLilly/Lilly.PawnLoadRecovery/tree/main/Source) | BattleLog 안전 패치와 Pawn 로드 복구 helper | 경로 확인. 기능 병합 이력을 확인하고 현재 유지되는 구현을 선택 |
| [Lilly-Passenger-Shuttle-Packing](https://github.com/RimWorldLilly/Lilly-Passenger-Shuttle-Packing/tree/main/Source) | 수송선 로드 Dialog 패치 | 경로 확인. 위 TransferableSelectionUtility와 연결 가능성 |
| [Lilly-Fully-Automatic-Defaults](https://github.com/RimWorldLilly/Lilly-Fully-Automatic-Defaults/tree/main/Source) | GrowingZone/Hydroponics 기본값 패치 | 경로 확인. 설정 기본값 반영 |
| [Lilly-Settlement-Liquidation](https://github.com/RimWorldLilly/Lilly-Settlement-Liquidation/tree/main/Source) | SettlementValueCalculator, DropPodPayoutUtility | 경로 확인. 정착지 가치·보상 계산 |
| [Lilly-Quantum-Bed](https://github.com/RimWorldLilly/Lilly-Quantum-Bed/tree/main/Source) | QuantumSharing, QuantumRecovery, 설정 | 경로 확인. 공유/복구 패턴 |
| [Lilly-Multi-Storyteller](https://github.com/RimWorldLilly/Lilly-Multi-Storyteller/tree/main/Source) | 다중 Storyteller 관련 구현 | 경로 확인. Custom Storyteller와 데이터/게임 구성 요소 비교 |
| [RimWorld-LWM.DeepStorage](https://github.com/RimWorldLilly/RimWorld-LWM.DeepStorage/tree/master/Source) | 구형 Deep Storage: CompDeepStorage, MapComponentDS, 저장/운반/UI 및 Harmony 패치 | 경로 확인. 레거시 원본이다. 현재 LWM.DeepStorage와 중복 비교하고 라이선스·버전 검토 |
| [LWM.DeepStorage](https://github.com/RimWorldLilly/LWM.DeepStorage/tree/main/LWM.DeepStorage) | 현재 Deep Storage: CompDeepStorage, MapComponentDS, StorageGroupUtility, ITab, 표시/Haul 패치 | 경로 확인. 대형 도메인 모드의 코드를 범용 유틸리티처럼 복사하지 않는다. |
| [Auto-Mortars](https://github.com/RimWorldLilly/Auto-Mortars/tree/main), [CheatAutoMortar_GG](https://github.com/RimWorldLilly/CheatAutoMortar_GG/tree/main), [Lilly_Cheat_Mortar_GPT](https://github.com/RimWorldLilly/Lilly_Cheat_Mortar_GPT/tree/main), [Cheat-Genes-By-Lilly](https://github.com/RimWorldLilly/Cheat-Genes-By-Lilly/tree/main) | XML/Def와 콘텐츠 예제 | 기본 브랜치 트리에서 C# 파일을 확인하지 못함. 코드 라이브러리보다 Def/XML 참조 대상으로 분류 |
| [LillyDress](https://github.com/RimWorldLilly/LillyDress/tree/main) | 의상·Pawn 콘텐츠/텍스처 자료 | 코드 재사용 대상이 아닌 콘텐츠/자산 참조. 자산 라이선스·출처 확인 |
| [RimWorldLillyMod](https://github.com/RimWorldLilly/RimWorldLillyMod/tree/master) | 과거 모드 코드의 레거시 파일 | 저장소가 archived 상태다. 새 구현의 기준으로 삼지 말고 과거 동작 조사에만 사용 |

## 빠른 선택 가이드

- 로깅: RimWorldModBase MyLog.
- Def 선택·검색·프리셋: Lilly-Bill-Presets, BulkRecipeGenerator, Lilly-Custom-Gene, Small-Footprint.
- 의류/장비 Def·스탯·Recipe·레이어: Lilly-Apparel-Stat-Cloner, Lilly-Equipment-Def-Preset-Creator, Lilly-Clothes.
- 대량 Pawn/Thing 미리보기: RimWorldDebugTools의 ObjectCategoryProvider와 PawnTileImageCache.
- 수송 선택 Dialog: Lilly-Universal-Transport-Packing의 TransferableSelectionUtility와 개별 Shuttle/Packing 패치.
- 지도 청사진/저장 지도 읽기: SaveMaps와 SaveMapImport. Scribe 생명주기 때문에 후자는 고위험이다.
- 런타임 Def 구성: Lilly-Custom-Gene와 Lilly-Custom-Storyteller의 baseline/등록/복구 순서.
- 월드 방향·스폰 범위: Force-Raid-Direction.
- 게임 API 확인: RimWorldLib는 조사 전용이며 실제 1.7 참조 DLL로 확인한다.

## 갱신 이력

- 2026-12-25: RimWorldLilly 저장소를 기준으로 재사용 후보를 색인했다. 핵심 파일 일부는 본문까지 확인했고 나머지는 파일 경로 확인 상태로 남겼다. 미검증 후보를 검증 완료처럼 표시하지 않는다.
