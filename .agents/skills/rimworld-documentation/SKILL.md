---
name: rimworld-documentation
description: Read when writing or revising About.xml descriptions, language-specific README files, AI_WORK_GUIDE.md, documentation links, or project documentation structure for a RimWorld mod.
---

# RimWorld 모드 문서 작성 스킬

## 언제 읽는가

About.xml, 메인 README, 언어별 README, AI_WORK_GUIDE.md 또는 문서 링크 구조를 만들거나 수정할 때 읽는다. 버전과 커밋 변경 기록은 rimworld-release-management 스킬도 읽는다.

## About.xml 설명 규칙

About/About.xml의 `description`은 게임 내 모드 목록에서 사용자가 처음 읽는 **기본 사용자 안내서**다. 모드를 한 줄로 홍보하는 영역이 아니며, 사용자가 실제 기능을 이해하고 기본 동작을 실행할 수 있을 만큼의 안내를 제공한다.

- 한국어와 영어 설명을 모두 작성하고, 기능·사용 절차·자동 동작·제한사항의 의미를 일치시킨다.
- 목적만 나열하지 말고 실제 제공하는 주요 기능과 사용자가 얻는 효과를 구체적으로 설명한다.
- **기본 사용 방법을 반드시 포함한다.** 사용자가 게임 안에서 어디로 이동하고, 무엇을 선택하거나 실행해야 하는지 최소한의 조작 절차를 알려 준다. 실제 메뉴·탭·명령 이름과 위치를 코드 및 UI에서 확인한다.
- 자동 동작과 수동 실행을 구분한다. 자동 모드는 작동 시점과 조건을, 수동 도구는 실행 경로와 기본 조작을 설명한다.
- 사용에 필요한 핵심 설정 위치, 대표 옵션, 전제 조건, 적용 범위, 중요한 제한 및 의존성을 설명한다. 필수 의존성과 선택 의존성을 혼동하지 않는다.

### 실제 의존성 조사와 About.xml 선언 (필수)

About 설명을 쓰기 전에 실제 프로젝트 파일과 런타임 구현을 조사해 직접 필수 의존성과 선택 연동을 구분한다.

1. **의존성 근거 조사:** csproj의 외부 Assembly Reference와 배포 DLL, C#에서 실제 사용하는 외부 타입·메서드, Harmony 패치, XML Patch의 `PatchOperationFindMod`·`MayRequire`, 다른 모드의 Def 상속·참조 및 해당 모드가 없을 때 실패하는 런타임 경로를 확인한다. 단순 `using` 또는 참조 항목의 존재만으로 필수 의존성이라고 단정하지 않는다.
2. **필수 의존성 선언:** 모드의 핵심 기능이나 모드 로딩에 반드시 필요한 별도 모드·프레임워크·DLC는 `About.xml`의 `<modDependencies>`에 모두 등록한다. 프레임워크 어셈블리의 API를 실제로 사용하면서 이 항목을 누락한 것은 문서 오류다. description이나 README에 이름을 적는 것만으로 대체할 수 없다.
3. **정확한 식별자 사용:** 의존 대상의 실제 `About/About.xml`에서 `packageId`와 표시 이름을 확인한다. DLL·네임스페이스·프로젝트·저장소 이름으로 추측하지 않는다. 실제 확인한 Workshop 및 다운로드 주소만 `steamWorkshopUrl`, `downloadUrl`에 기재한다.
4. **선택 연동 구분:** 대상 모드가 없어도 핵심 기능과 로딩이 정상이고 연동 기능만 안전하게 비활성화된다면 선택 연동으로 취급한다. 이를 필수 `<modDependencies>`에 넣지 말고, description/README에 선택 기능과 미설치 시 동작을 설명한다.
5. **로드 순서 구분:** `<loadAfter>`는 로드 순서 지정이며 필수 의존성을 선언하는 요소가 아니다. 필수 모드는 `<modDependencies>`에 등록하고, 추가로 순서가 필요한 경우에만 같은 packageId를 `<loadAfter>`에도 등록한다.
6. **불필요한 의존성 방지:** RimWorld Core DLL, Harmony와 별도 설치형 프레임워크를 구분한다. 컴파일 전용 도구·NuGet 패키지·빌드 참조를 게임 모드 의존성으로 잘못 등록하지 않는다. 다른 프레임워크가 요구하는 전이 의존성을 소비 모드가 직접 사용하지 않는다면 무조건 중복 선언하지 않는다.
7. **양방향 대조:** 코드·XML·패치에서 발견한 직접 필수 의존성이 모두 `<modDependencies>`에 존재하는지 확인하고, 반대로 등록된 모든 의존성이 실제 필수인지 확인한다. 프레임워크 참조가 있는데 About 의존성 항목이 빠진 상태로 완료 처리하지 않는다.
8. **배포 확인:** `<modDependencies>`는 게임 내 의존성 경고용 메타데이터이며 Steam Workshop의 Required Items와 별도다. Workshop에 배포할 때 양쪽의 필수 항목이 일치하는지 확인한다.

RimWorld 1.7에서 지원되는 메타데이터 필드인지 실제 `Verse.ModMetaDataInternal`로 확인한다. 일반적인 필수 의존성 항목 구조는 다음과 같으며, 값은 실제 대상 About에서 확인한 정보로 교체한다.

~~~xml
<modDependencies>
  <li>
    <packageId>Author.FrameworkPackageId</packageId>
    <displayName>Framework Display Name</displayName>
    <steamWorkshopUrl>steam://url/CommunityFilePage/VERIFIED_WORKSHOP_ID</steamWorkshopUrl>
    <downloadUrl>https://example.com/verified-download</downloadUrl>
  </li>
</modDependencies>
~~~

- 모드 유형에 맞게 설명한다. UI 모드는 진입 경로, 폰/아이템 도구는 대상 선택과 실행 흐름, 설정 모드는 설정창 위치, 패치·자동화 모드는 자동 적용 방식과 대상을, 개발자 도구는 실행 위치와 기본 조작을 안내한다. 프레임워크/라이브러리처럼 직접 조작하는 UI가 없으면 그 점과 다른 모드가 사용하는 역할을 설명한다.
- 기술적 세부사항과 모든 옵션의 상세 설명을 About에서 금지하는 것이 아니다. **사용자 기본 사용에 필요한 내용은 About에 포함**하고, 전체 옵션 표·상세 절차·스크린샷·문제 해결·호환성 매트릭스·기술 배경은 언어별 README에서 확장한다.
- 내부 구현, 코드 구조, Def·Class·메서드 이름, 알고리즘 및 개발자 전용 정보를 About에 넣지 않는다.
- 실제 존재하는 언어별 README 링크를 넣는다. 한국어와 영어는 필수다. 추가 지원 언어가 있으면 각각 링크한다. 기본 브랜치와 실제 파일 경로를 확인한 GitHub URL만 사용한다.
- description 태그 내부 전체 텍스트는 UTF-8 기준 8,000바이트 이하로 제한한다. 한국어·영어 설명, 언어 라벨, 기본 사용 안내, 링크 및 줄바꿈을 모두 포함해 계산한다.
- 바이트 제한을 넘으면 홍보성 수식어와 중복 문장을 먼저 줄인다. 핵심 기능, 첫 사용 절차, 필수 제한 및 저작권·라이선스 고지를 빼서 맞추지 않는다. 정확한 설명과 필수 고지를 유지한 채 제한을 만족시킬 수 없다면 임의로 정보를 삭제하지 말고 초과 상태를 보고한다.
- About.xml 전체에서 앰퍼샌드 문자를 직접 사용하지 않는다. 영어는 `and`, 한국어는 `및` 또는 쉼표로 바꾼다.

권장 구성 예시(실제 코드·UI·의존성을 확인해 구체적인 이름으로 교체):

~~~xml
<description>[한국어]
모드의 목적과 실제 주요 기능.

사용 방법:
1. 게임 안에서 기능을 여는 실제 메뉴·탭·명령 위치.
2. 대상 선택, 실행 및 기본 조작.
3. 자동 기능이라면 작동 시점과 조건.

설정 및 제한:
대표 설정 위치, 의존성, 적용 범위와 중요한 제한.

[English]
Purpose and actual main features.

How to use:
1. Exact in-game menu, tab, or command path.
2. Basic selection and operation.
3. Trigger and conditions for automatic behavior.

Settings and limitations:
Main settings location, dependencies, scope, and important limitations.

[설명서]
한국어: https://github.com/OWNER/REPO/blob/BRANCH/README.ko.md
English: https://github.com/OWNER/REPO/blob/BRANCH/README.en.md</description>
~~~

description 수정 후 태그 내부 텍스트만 UTF-8 바이트로 계산해 8,000바이트 이하인지 확인한다. 초과하면 중복 표현을 정리하되 기본 사용 절차나 핵심 기능을 제거하지 않는다. XML 문법, 링크의 실제 존재, 앰퍼샌드 문자 부재도 별도로 검증한다.

## About 원작자·저작권·라이선스 표시 규칙 (필수)

모든 모드의 About description에는 현재 적용되는 라이선스와 저작권 정보를 반드시 포함한다. 원작 코드·리소스·번역·문서 등을 포크, 수정, 이식 또는 계승한 프로젝트는 원작자의 라이선스와 저작권 고지를 About에 반드시 명시한다. author 메타데이터, README 크레딧 또는 저장소의 LICENSE 파일만으로 About 표기를 대신하지 않는다.

- 원작 저장소와 실제 계승 파일의 LICENSE, NOTICE, 저작권 헤더를 읽고 정확한 라이선스와 저작권자를 확인한다.
- About에는 라이선스명, 원작자/원저작권자, 원본 저작권 문구, 수정·이식·유지보수자의 별도 저작권 문구, 해당 저장소의 실제 LICENSE/NOTICE 파일 링크를 넣는다.
- 원작자의 저작권 문구를 보존하고 원문 그대로 표시한다. Lilly 또는 현재 유지보수자의 저작권 표기로 원작자의 표기를 덮어쓰지 않는다.
- 구성 요소마다 라이선스가 다른 경우 각 구성 요소의 권리자와 라이선스를 구분해 기재하고, 원본 라이선스 전문과 필수 고지를 모두 보존한다.
- 원작이 없는 프로젝트도 프로젝트의 실제 저작권자와 적용 라이선스를 About에 표시한다. LICENSE 파일이나 적용 라이선스가 확인되지 않으면 임의의 라이선스를 만들어 기재하지 말고, 미지정/미확인 상태임을 명확히 표시하며 필요한 권리 확인을 보고한다.
- 공개 저장소, Workshop 업로드, 다른 모드의 사용 사례만으로 라이선스나 파생·재배포 권한을 추정하지 않는다. 사용 권한을 확인할 수 없는 경우 배포 가능한 것으로 간주하지 않는다.
- 저작권 및 라이선스 정보는 한국어와 영어를 모두 제공한다. 실제 GitHub 파일 경로를 확인하고 blob/BRANCH/... 링크를 작성한다.
- 라이선스 정보도 About description의 UTF-8 8,000바이트 제한에 포함해 계산한다. 설명 분량 때문에 법적 고지나 원작자 표기를 생략하지 않는다.

권장 표기 형식(실제 LICENSE를 확인한 경우에만 정확한 정보로 채운다):

~~~text
[저작권 및 라이선스]
원작자: Original Author
원작 라이선스: MIT License
원작 저작권: Copyright (c) YYYY Original Author
수정 및 유지보수: Copyright (c) YYYY Maintainer
라이선스 전문: https://github.com/OWNER/REPO/blob/BRANCH/LICENSE

[Copyright & License]
Original author: Original Author
Original license: MIT License
Original copyright: Copyright (c) YYYY Original Author
Modifications and maintenance: Copyright (c) YYYY Maintainer
Full license text: https://github.com/OWNER/REPO/blob/BRANCH/LICENSE
~~~

## About.xml 메타데이터 필드 유효성 (RimWorld 1.7)

- `<ModMetaData>`의 직접 자식 요소는 RimWorld 1.7 `Verse.ModMetaDataInternal`이 실제로 지원하는 필드만 사용한다. XML 파서가 문법 오류를 보고하지 않는다는 것과 게임 메타데이터 타입이 필드를 인식한다는 것은 별개의 검증이다.
- `<modClass>`는 RimWorld 1.7 `ModMetaDataInternal`의 필드가 아니다. About에 추가하지 않는다. 해당 태그는 `doesn't correspond to any field in type ModMetaDataInternal` 오류를 발생시킨다.
- `Verse.Mod` 상속 클래스의 존재나 설정 창 구현을 근거로 About에 클래스 이름 필드를 임의로 추가하지 않는다.
- 새 메타데이터 필드는 실제 RimWorld 1.7 `Assembly-CSharp.dll`의 `Verse.ModMetaDataInternal` 선언을 확인한 뒤에만 사용한다. 다른 버전 또는 다른 모드의 예시에서 필드 유효성을 추정하지 않는다.
- 완료 검증에서 XML 문법과 지원 필드 여부를 각각 확인하고 `<modClass>`가 없는지 검색한다.

## 메인 README와 다국어 상세 문서

일반적인 저장소 구조:

~~~text
README.MD 또는 README.md     # 언어 선택 및 프로젝트 진입 페이지
README.ko.md                 # 한국어 상세 문서
README.en.md                 # 영어 상세 문서
README.ja.md                 # 선택적 추가 언어
~~~

- 기존 메인 README의 대소문자 표기를 유지한다. 대소문자만 다른 README 파일을 중복 생성하지 않는다.
- 메인 README의 가장 위쪽에는 프로젝트별 AI_WORK_GUIDE.md와 RimWorldModBase 공통 README.MD 링크를 나란히 둔다.
- 바로 다음 줄에 실제로 존재하는 언어별 README 링크를 배치한다.
- 메인 README에는 언어 선택 링크와 짧은 소개만 둔다. 기능 설명, 작동 로직, 옵션 설명은 각 언어별 상세 문서에 둔다.
- 모든 모드 상세 문서는 한국어와 영어를 반드시 제공한다.
- 다른 모드를 기반으로 제작·포크·계승하는 경우 문서 언어 목록은 원작 README에서 실제 확인되는 문서 언어, 원작 Languages/ 폴더의 실제 번역 언어, 새 모드 Languages/ 폴더의 실제 번역 언어 및 한국어·영어 필수 언어의 합집합으로 정한다.
- 원작 README와 원작/새 모드의 Languages/ 폴더를 모두 조사한다. 한쪽만 보고 언어 목록을 확정하지 않는다.
- 언어 폴더명을 실제 언어와 대조하고 ISO 639-1 또는 적절한 BCP 47 코드로 파일명을 정한다. 예: Japanese는 README.ja.md, ChineseSimplified는 실제 간체 중국어인지 확인한 뒤 README.zh-CN.md로 작성한다.
- 번역 폴더에 일부 키만 있는 경우 문서에서 게임 내 번역 범위가 미완성임을 사실대로 밝힌다.
- 각 언어별 README에는 목적, 기능, 사용자에게 보이는 작동 로직, 실행 조건과 우선순위, 자동 처리, 적용·제외 대상, 예외, 옵션 효과, 사용 절차, 상호작용, 의존성·호환성, 저장 데이터 영향, 알려진 제한 및 주의사항을 기록한다.
- 언어별 README는 동일한 목차와 동등한 기능·정보 범위를 유지한다. 코드·XML·설정 변경으로 내용이 바뀌면 모든 지원 언어 문서를 같은 작업에서 갱신한다.
- 원작의 기능·문서·번역을 계승할 때 원작 출처와 저작권·라이선스 고지를 유지한다. 실제 확인한 언어 목록과 계승 범위를 AI_WORK_GUIDE 또는 작업 보고에 남긴다.

문서 갱신 순서:
1. 대상 모드와 원작의 기본 브랜치, README 파일 및 Languages 폴더를 조사한다.
2. 한국어·영어와 확인된 추가 언어별 README를 작성 또는 갱신한다.
3. 메인 README 상단에 실제 존재하는 모든 언어별 README 링크를 추가한다.
4. About description에 한국어·영어의 실제 기능 설명, 기본 사용 방법, 핵심 설정·제한 및 실제 상세 문서 링크를 추가한다.
5. 링크, 언어별 내용 동등성 및 About 8,000바이트 제한을 검증한다.

## AI_WORK_GUIDE.md 규칙

모든 모드 저장소에 루트 AI_WORK_GUIDE.md를 둔다. 이 파일은 프로젝트별 맥락만 기록하며 공통 개발 규칙을 복사하지 않는다.

프로젝트 가이드에는 다음을 포함한다.
- 프로젝트 이름, PackageId, GitHub 저장소, 지원 버전, 주요 기능, 의존성 및 개발 상태
- 실제 폴더 구조와 핵심 파일의 역할
- 각 기능의 동작, 실행 조건, 예외, 관련 C#·Harmony·XML·설정 파일
- 수정하면 안 되는 호환성 조건, 알려진 문제, 재현 방법 및 테스트 조건
- 사용자가 확정한 설계와 금지 사항
- 진행 중인 작업, 미완료 항목 및 최근 변경 상태

작성 원칙:
- 실제 파일과 코드를 조사한 후 기록한다. 예시 경로와 미구현 기능을 사실처럼 적지 않는다.
- 공통 규칙은 RimWorldModBase README.MD와 그 문서가 연결한 스킬에서 가져온다.
- AI 환경이 스킬을 자동 로드하지 못하면 작업에 해당하는 SKILL.md를 직접 읽도록 안내한다.
- 기능·구조·의존성·알려진 문제·사용자 확정 설계·지원 언어가 바뀌면 같은 작업에서 갱신한다.
- 파일 갱신도 저장소 변경 사항이다. About 버전과 CHANGELOG 규칙을 따른다.

## 링크 및 사실 검증

- GitHub 저장소 루트 URL은 저장소 위치를 알려 주는 주소이며, 모든 소스 파일을 읽었다는 증거가 아니다.
- README에는 실제로 존재하는 파일 링크만 둔다.
- 기본 브랜치를 main 또는 master로 추측하지 않는다. 저장소 메타데이터로 확인한다.
- 파일 내용을 읽지 못했다면 링크만 보고 내용을 추측하지 않는다.
- 기능·호환성·언어 지원에 관한 설명은 코드, 번역 폴더 및 실제 파일로 확인한다.

## 완료 확인

- [ ] About에 현재 적용되는 라이선스와 저작권 정보를 한국어·영어로 표시했다.
- [ ] 포크·파생 모드는 원작자/원저작권자, 원본 라이선스, 원본 저작권 문구, 수정·유지보수자의 별도 저작권 및 LICENSE/NOTICE 링크를 About에 표시했다.
- [ ] 원본 LICENSE/NOTICE 및 저작권 고지를 보존했고, 라이선스를 추측하지 않았다.
- [ ] About description에 한국어·영어의 실제 기능 설명과 기본 사용 안내를 포함했다. 기술적 내부 구현만 README로 분리했다.
- [ ] C# 외부 런타임 참조, Harmony, XML Patch, Def 및 다른 모드 API 사용을 조사해 직접 필수 의존성과 선택 연동을 구분했다.
- [ ] 모든 직접 필수 모드·프레임워크·DLC가 실제 packageId와 displayName으로 About.xml의 <modDependencies>에 선언되어 있다.
- [ ] 선택 연동을 필수 의존성으로 잘못 선언하지 않았고, loadAfter를 modDependencies 대용으로 사용하지 않았다.
- [ ] About.xml 의존성 목록과 실제 코드·XML의 필수 의존성을 양방향으로 대조해 누락과 불필요한 항목이 없다.
- [ ] Workshop Required Items를 사용하는 배포라면 About.xml 의존성 목록과 별도로 일치 여부를 확인했다.
- [ ] description 내부 텍스트가 UTF-8 8,000바이트 이하이다.
- [ ] 기본 브랜치와 모든 README 파일 경로를 실제 확인했다.
- [ ] 한국어·영어 및 조사로 확정한 추가 언어 문서가 존재한다.
- [ ] 메인 README 상단에 AI 지침 링크와 모든 언어별 README 링크가 있다.
- [ ] About에 실제 언어별 상세 문서 링크가 각각 있다.
- [ ] 언어별 문서의 기능과 정보 범위가 서로 동등하다.
- [ ] AI_WORK_GUIDE.md에 프로젝트별 실제 구현·구조·주의사항이 반영되어 있다.
- [ ] 공통 규칙을 프로젝트 가이드에 복제하지 않았다.
