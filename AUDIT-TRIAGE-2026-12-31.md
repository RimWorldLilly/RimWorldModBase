# RimWorldLilly 감사 후속 정리 (2026-12-31)

> 원본: [rimworldlilly-audit-2026-12-31.txt](./rimworldlilly-audit-2026-12-31.txt)  
> 기준: 사용자의 제외·정정 사항을 반영한 후속 작업용 목록. 원본 감사는 정적 분석이며 빌드·인게임 검증 결과가 아니다.

## 적용한 범위 조정

- **BlueArchive 제외:** 사용자 소유 모드가 아니므로 감사 후속 대상에서 제외한다.
- **DLL 없는 저장소 제외:** 저장소에 DLL이 없다는 사실만으로 설치 불가 결함으로 취급하지 않는다. DLL이 없는 저장소는 이번 후속 작업 목록에서 제외한다.
- **음수 스택 처리 항목 제외:** `Lilly-Trader-Trade-Control` 및 `TradingOptionsOverflowFix`의 음수 값은 오버플로로 인해 발생한 값이며, 이를 처리하는 동작은 의도된 것이므로 결함 목록에서 제외한다. 원본의 “0으로 클램프” 권고도 철회한다.
- **그룹 단위 감사분 제외:** 원본에서 9개 그룹으로 묶어 감사한 89개 저장소는 이번 개별 후속 목록에서 제외한다.
- **LillyDress 제외:** 사용자가 해당 모드를 사용하지 않겠다고 명시했으므로 이번 후속 작업에서 제외한다.
- 현재 개별 후속 대상은 `Lilly-Clothes` 잔여 확인 항목과 `colony-manager-redux`다. SaveMaps와 pawn-editor-forked의 지정 수정은 완료했다.

## 실행 상태 (2026-12-31)

### SaveMaps — 코드 수정 및 RimWorld 1.7 CI 빌드 성공
- 수정 커밋: [11edb120](https://github.com/RimWorldLilly/SaveMaps/commit/11edb1209bff2cb11b265f33e5c1f78c632e4ec8), [13a3eb33](https://github.com/RimWorldLilly/SaveMaps/commit/13a3eb33d27e5637a7df9ebe9102bed2f9e41292), [5de3308b](https://github.com/RimWorldLilly/SaveMaps/commit/5de3308b947e52142b15250e07c1babe60c65f8e).
- 반영: 전역 로그 차단 제거, 캐러밴 및 AttackNow 상태의 이전 값 복원, Rand.PushState/PopState 짝 맞춤, MapGenerator 전역 상태 복원, RimWorld 1.7 FogGrid 배열 타입 수정, 커스텀 정착지 생성에만 스폰 셀 보정 적용, 청사진 경로 검증 및 임시 파일 기반 원자적 저장.
- 최종 빌드: [GitHub Actions 성공](https://github.com/RimWorldLilly/SaveMaps/actions/runs/52931174738). 생성 DLL 커밋: [db5e904a](https://github.com/RimWorldLilly/SaveMaps/commit/db5e904a632c00bcf24c0c56dbd2eaa4c6742c1a). About 버전: `1.7.48`.
- 게임 실행 및 실제 청사진 저장·덮어쓰기·로드, 캐러밴 방문은 아직 인게임 검증하지 않았다.

### pawn-editor-forked — 코드 수정 및 RimWorld 1.7 CI 빌드 성공
- 수정 커밋: [9de31c77](https://github.com/RimWorldLilly/pawn-editor-forked/commit/9de31c77d367145b2c12f8ca953de5e81160a574).
- 반영: 정규화된 저장 경로의 허용 루트 검사, `.`/`..` 폴더명 차단, 재귀 삭제 직전 대상 경로 검증, 색상 슬라이더별 256px Gradient Texture2D 캐시, RGB/HSV 그라디언트 키 덮어쓰기 수정, PostLoadIniter 임시 Harmony 패치 해제.
- 최종 빌드: [GitHub Actions 성공](https://github.com/RimWorldLilly/pawn-editor-forked/actions/runs/52930793574). 생성 DLL 커밋: [43925466](https://github.com/RimWorldLilly/pawn-editor-forked/commit/4392546642aa77c06c963a47008ad49a4a9060a7). About 버전: `3.5.184`.
- 게임 실행 및 실제 정착지 폴더 덮어쓰기·병합, 색상 창 장시간 사용, 저장/로드 반복은 아직 인게임 검증하지 않았다.

### Lilly-Clothes — 코드 수정 및 RimWorld 1.7 CI 빌드 성공
- 소스 수정 커밋: [36664192](https://github.com/RimWorldLilly/Lilly-Clothes/commit/366641929d2ea4d9663b306e25df2903ccbda0da), [ec402417](https://github.com/RimWorldLilly/Lilly-Clothes/commit/ec402417aa1e9c4a394fb91d4508d7f994630501), [c52cf7bb](https://github.com/RimWorldLilly/Lilly-Clothes/commit/c52cf7bbc0d99a0aa1a66483594e5a6ea76c29dc), [8d37297f](https://github.com/RimWorldLilly/Lilly-Clothes/commit/8d37297f4de792b5411ddfe36815fe2ec5185514), [c815ab78](https://github.com/RimWorldLilly/Lilly-Clothes/commit/c815ab78235c1ab3207da7ee55294888c26aef4f).
- 반영: 염색 허용 변경 시 부분 대상 ApplyTargets로 인해 다른 의상 프리셋이 원본 복원되던 경로 분리, Framework 몸체 숨김에서 Apparel 노드 제외, 원본 recipeMaker.recipeUsers 보존, implied RecipeDef 탐색 단일 순회, 일괄 Bill 생성 실패 격리, 작업대별 자동 Clothes Bill 15개 제한, 나머지 레시피는 Add Bill 메뉴에서 수동 추가, 염색 창 Def 목록 캐시, Framework와 중복되는 의상 정렬 패치 제거.
- 정리: LillyDress의 텍스처 폴더를 신규 제작 기준으로 사용하던 안내 제거, RimWorld 1.7 Core Pawn 텍스처 사용 안내로 변경. AI_WORK_GUIDE의 이전 PackageId/Def 구현 참조도 일반 규칙으로 정리했다. 기존 에셋 출처 고지는 역사적 귀속 정보로 README에만 남겼다. 실제 XML Def 수량으로 About/README 갱신(의상 754, 헤드웨어 51, HairDef 39). `Source/obj`, 임시 XML 제거 및 gitignore 보강.
- 최종 빌드: [RimWorld 1.7 GitHub Actions 성공](https://github.com/RimWorldLilly/Lilly-Clothes/actions/runs/52940345861). 생성 DLL 커밋: [d00b0e7b](https://github.com/RimWorldLilly/Lilly-Clothes/commit/d00b0e7b9d650665f3723669765a966cdf594850). About 버전: `0.242.133`. `.133`은 문서 정리만 추가되어 DLL 변경 커밋은 발생하지 않았다.
- 공통 렌더링 수정: [Lilly-Framework 소스](https://github.com/RimWorldLilly/Lilly-Framework/commit/6ae6d1314a6a2430e1f1b3ac8228500eacaea527), [문서/버전 반영](https://github.com/RimWorldLilly/Lilly-Framework/commit/13b3aba3c85cae7fee8044ef2a8ef273ee519439). [Framework CI 성공](https://github.com/RimWorldLilly/Lilly-Framework/actions/runs/52939075697), About 버전: `1.1.344`.
- 게임 실행, 실제 의상 착용·레이어 겹침, 염색 토글 후 다른 프리셋 유지, 15개 이후 수동 Bill 추가 및 제작은 아직 인게임 검증하지 않았다.
- 잔여 정적 검토: `Lilly_WhiteSailorGreyPlaidSkirtUniform` Def의 텍스처 경로와 일치하는 에셋이 없다. 비슷한 두 에셋의 어느 쪽이 의도된 것인지 확인이 필요해 임의 연결하지 않았다. `StatWorker.GetValueUnfinalized`의 의류 Factor 핫패스와 사용되지 않는 레거시 UI/적용 코드도 별도 확인 대상으로 남긴다.

### 보류 및 제외
- **Lilly-Clothes:** 주요 프리셋·렌더링·레시피·성능 경로 수정과 CI 빌드는 완료했다. 누락 텍스처의 의도 확인과 StatWorker 핫패스 등 잔여 정적 검토는 후속 작업으로 유지한다.
- **LillyDress:** 사용하지 않는다는 사용자 지시에 따라 제외했으며 분석·수정하지 않았다.
- **colony-manager-redux:** 기존 성능 점검 후보를 유지한다. 이번 작업에서는 수정하지 않았다.

## 후속 검토 목록

아래 항목은 원본 정적 분석에서 제기된 후보이며, 수정 전 현재 기본 브랜치의 코드를 다시 확인해야 한다. 순서는 데이터 손상·전역 부작용·핵심 기능 오류를 우선한다. 한 번에 하나의 항목만 사용자에게 제시하고 처리한다.

### 1. SaveMaps

1. **전역 로그 억제 패치** — 스레드 경유 로그를 전부 차단하는 Prefix의 범위와 필요성을 확인한다.
2. **전역 상태 플래그 복구** — 캐러밴 도착/맵 생성 경로에서 플래그가 모든 종료 경로에 복구되는지 확인한다.
3. **Rand 상태 복구** — `Rand.PushState()`와 `Rand.PopState()`가 예외를 포함한 모든 경로에서 짝을 이루는지 확인한다.
4. **FogGrid 캐스트** — 배열/단일 `NativeArray<bool>` 타입 불일치 후보를 확인한다.
5. **청사진 저장 원자성 및 Scribe 복구** — 저장 실패 시 기존 파일 보존과 Scribe 상태 복구를 확인한다.
6. **전역 폰 스폰 셀 패치** — 커스텀 생성 상황에서만 적용되도록 제한할 필요가 있는지 확인한다.
7. 그 외 청사진 입력 검증, 부분 실패 보고, 직렬화 누락, 경로 검증, 맵 렌더러 재시도 등을 후속 검토한다.

### 2. pawn-editor-forked

1. **정착지명 경로 이탈/재귀 삭제** — `..` 세그먼트 차단 및 삭제 대상 경로의 허용 루트 검증을 확인한다.
2. **색상 선택기 Texture2D 누수** — 매 GUI 이벤트 생성되는 텍스처의 캐싱/해제 여부를 확인한다.
3. **임시 Harmony 패치 해제** — 적용·해제 목록이 일치하는지, 예외 시 부분 적용 패치가 남지 않는지 확인한다.
4. 그 외 호환 활성화 상태 오보고, 예외 복구, 저장·로드 경계 등을 후속 검토한다.

### 3. Lilly-Clothes

1. **누락 텍스처 Def** — `Lilly_WhiteSailorGreyPlaidSkirtUniform`의 실제 텍스처 경로와 의도된 리소스를 확인한다.
2. **스탯 계산 핫패스** — `StatWorker.GetValueUnfinalized` 패치가 실제 확장 미사용 상태에서도 매번 의류를 순회하는지 확인한다.
3. **염색 설정창 전체 Def 스캔 — 완료** — 의류 Def 목록을 창 수명 동안 캐시하도록 변경했다. [반영 커밋](https://github.com/RimWorldLilly/Lilly-Clothes/commit/c52cf7bbc0d99a0aa1a66483594e5a6ea76c29dc).
4. **죽은 레거시 UI/적용 코드** — 실제 진입 경로를 재확인한 뒤 제거 또는 유지 근거를 판단한다.
5. 그 외 DefInjected 정합성, 설정 저장 시점, 렌더 패치 할당 등을 후속 검토한다.

### 4. LillyDress — 제외
사용자가 사용하지 않겠다고 명시했으므로 해당 텍스처 및 Def 점검 항목은 실행 목록에서 제외한다.

### 5. colony-manager-redux

1. **WorkGiver 판정의 전체 폰 스캔** — 작업 가능성 평가 경로에서 반복되는 전체 폰 검색을 캐시할 필요가 있는지 확인한다.
2. **MapComponentTick 반복 열거/할당** — 작업·탭·컴프 순회 비용이 실제로 유의미한지 확인한다.
3. 그 외 선택 상태 널 안전성, Harmony 트랜스파일러 폴백 및 버전 메타데이터를 후속 검토한다.

## 진행 규칙

- 위 목록은 수정 지시가 아니라 검증할 후보 목록이다. 현재 코드와 원본 근거를 다시 확인한 뒤 결함 여부를 확정한다.
- 기본적으로 한 번에 한 항목씩 설명하고 처리한다. 단, 사용자가 여러 저장소를 함께 지정하면 해당 저장소 범위 안에서 작업할 수 있다.
- 수정, 빌드, 게임 실행, 인게임 검증을 각각 구분해 기록한다. 수행하지 않은 검증을 완료로 표시하지 않는다.
- 공통 프레임워크 작업이 필요한 경우에도 프레임워크의 재사용 API·사용 조건·문서·검증만 다루며 개별 소비 모드 적용은 별도 요청 없이는 수행하지 않는다.
