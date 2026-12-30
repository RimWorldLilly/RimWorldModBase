#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
RimWorld 모드 의존관계 감사 / About.xml 적용 도구.

기본 실행(미리보기)은 아무 파일도 수정하지 않는다.
  - Mods 하위 각 모드의 About.xml 기존 modDependencies / loadAfter 수집
  - 소스(.cs), 프로젝트(.csproj), Defs/Patches XML, Assemblies DLL 참조에서
    타 모드 의존 증거 수집 (Harmony, Lilly Framework, 로컬 모드 DLL 등)
  - MayRequire / PatchOperationFindMod / IfModActive 같은 선택 의존은
    필수 의존과 분리해 후보로만 보고한다.
  - PublishedFileId가 있는 모드는 창작마당 페이지의 현재 Required items와
    대조해 빠진 필요항목을 보고한다. (페이지 조회 실패 시 '확인 불가')

--apply-about 를 주면 미리보기를 보여준 뒤 YES 입력 시에만
확정된 누락 의존성만 About.xml에 추가한다. 후보는 자동 적용하지 않는다.
원본은 tools\\dependency_backup_<시각> 아래에 백업한다.
버전(modVersion)과 CHANGELOG는 건드리지 않는다. 커밋 시점에
commit_all_mods가 PATCH와 CHANGELOG를 함께 맞추는 기존 흐름을 따른다.

사용법:
  python check_mod_dependencies.py [Mods폴더] [--no-workshop]
  python check_mod_dependencies.py [Mods폴더] --apply-about
"""

import json
import re
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

# ---------------------------------------------------------------- 알려진 외부 모드
# packageId -> 표시 이름, 창작마당 id, 다운로드 URL, 탐지 신호
KNOWN_EXTERNAL = {
    "brrainz.harmony": {
        "displayName": "Harmony",
        "workshopId": "2009463077",
        "downloadUrl": "https://github.com/pardeike/HarmonyRimWorld/releases/latest",
        "assemblies": ["0Harmony"],
        "namespaces": ["HarmonyLib"],
    },
    "UnlimitedHugs.HugsLib": {
        "displayName": "HugsLib",
        "workshopId": "818773962",
        "downloadUrl": "https://github.com/UnlimitedHugs/RimworldHugsLib/releases/latest",
        "assemblies": ["HugsLib"],
        "namespaces": ["HugsLib"],
    },
    "OskarPotocki.VanillaFactionsExpanded.Core": {
        "displayName": "Vanilla Expanded Framework",
        "workshopId": "2023507013",
        "downloadUrl": "https://github.com/Vanilla-Expanded/VanillaExpandedFramework",
        "assemblies": ["VFECore", "VanillaExpandedFramework"],
        "namespaces": ["VanillaExpanded", "VFECore"],
    },
    "erdelf.HumanoidAlienRaces": {
        "displayName": "Humanoid Alien Races",
        "workshopId": "839005762",
        "downloadUrl": "",
        "assemblies": ["AlienRace"],
        "namespaces": ["AlienRace"],
    },
    "zetrith.prepatcher": {
        "displayName": "Prepatcher",
        "workshopId": "2934420800",
        "downloadUrl": "https://github.com/Zetrith/Prepatcher/releases/latest",
        "assemblies": ["Prepatcher"],
        "namespaces": ["Prepatcher"],
    },
    "Mlie.CaptureThem": {
        "displayName": "Capture Them (Continued)",
        "workshopId": "3255137581",
        "downloadUrl": "",
        "assemblies": ["CaptureThem"],
        "namespaces": ["CaptureThem"],
    },
    "Supes.AutoSeller.Core": {
        "displayName": "Auto Seller",
        "workshopId": "1440321094",
        "downloadUrl": "",
        "assemblies": ["RWAutoSell"],
        "namespaces": [],
    },
    "LotusLand.FixedPawnGenerate": {
        "displayName": "Fixed Pawn Generate",
        "workshopId": "3270351598",
        "downloadUrl": "",
        "assemblies": ["FixedPawnGenerate"],
        "namespaces": ["FixedPawnGenerate"],
    },
    "Tiduin.WealthDisplayContinued": {
        "displayName": "Wealth Display (Continued)",
        "workshopId": "3298960397",
        "downloadUrl": "",
        "assemblies": [],
        "namespaces": [],
    },
    "Lilly.Framework": {
        "displayName": "Lilly Framework",
        "workshopId": "",  # 로컬 Lilly-Framework의 PublishedFileId로 채운다
        "downloadUrl": "https://github.com/RimWorldLilly/Lilly-Framework",
        "assemblies": ["LillyFramework", "Lilly.Framework"],
        "namespaces": ["Lilly.Framework", "LillyFramework"],
    },
}

# 코어/DLC는 타 모드 의존으로 취급하지 않는다.
IGNORE_PACKAGE_IDS = {
    "ludeon.rimworld",
    "ludeon.rimworld.royalty",
    "ludeon.rimworld.ideology",
    "ludeon.rimworld.biotech",
    "ludeon.rimworld.anomaly",
    "ludeon.rimworld.odyssey",
    "ludeon.rimworld.core",
}

EXCLUDE_FOLDERS = {"RimWorldModBase"}  # 템플릿/공통 규칙 저장소
SKIP_DIR_NAMES = {
    ".git", "bin", "obj", ".vs", "tools", ".agents", "nppBackup",
    "review_backup", "__pycache__", ".deps", "ref", "refs", "Integrations",
}
TEXT_SUFFIXES = {".cs", ".csproj", ".xml", ".md", ".txt", ".json", ".props", ".targets"}
MAX_TEXT_BYTES = 2_000_000
MAX_DLL_BYTES = 30_000_000


def read_text(path):
    raw = path.read_bytes()
    for enc in ("utf-8-sig", "utf-8", "cp949"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode("utf-8", errors="replace")


def child_text(elem, tag):
    child = elem.find(tag)
    if child is None or child.text is None:
        return ""
    return child.text.strip()


def parse_about(about_path):
    """About.xml에서 이름/packageId/기존 의존성/loadAfter를 읽는다."""
    info = {
        "name": "", "packageId": "", "author": "",
        "dependencies": [], "loadAfter": [], "loadBefore": [],
        "description": "", "parse_error": "",
    }
    try:
        root = ET.fromstring(read_text(about_path))
    except Exception as exc:  # noqa: BLE001 - 보고서에 남긴다
        info["parse_error"] = str(exc)
        return info
    info["name"] = child_text(root, "name")
    info["packageId"] = child_text(root, "packageId")
    info["author"] = child_text(root, "author")
    if not info["author"]:
        authors = root.find("authors")
        if authors is not None:
            info["author"] = ", ".join(
                (li.text or "").strip() for li in authors.findall("li"))
    info["description"] = child_text(root, "description")
    for container_tag in ("modDependencies", "modDependenciesByVersion"):
        container = root.find(container_tag)
        if container is None:
            continue
        # ByVersion은 <v1.6><li>... 구조라 li를 재귀로 찾는다.
        for li in container.iter("li"):
            pkg = child_text(li, "packageId")
            if not pkg:
                continue
            dep = {
                "packageId": pkg,
                "displayName": child_text(li, "displayName"),
                "steamWorkshopUrl": child_text(li, "steamWorkshopUrl"),
                "downloadUrl": child_text(li, "downloadUrl"),
            }
            if pkg.lower() not in [d["packageId"].lower() for d in info["dependencies"]]:
                info["dependencies"].append(dep)
    for tag in ("loadAfter", "loadBefore"):
        container = root.find(tag)
        if container is not None:
            info[tag] = [(li.text or "").strip()
                         for li in container.findall("li") if (li.text or "").strip()]
    return info


def workshop_id_from_url(url):
    if not url:
        return ""
    m = re.search(r"CommunityFilePage/(\d+)", url)
    if m:
        return m.group(1)
    m = re.search(r"[?&]id=(\d+)", url)
    return m.group(1) if m else ""


def collect_mods(mods_root):
    mods = []
    excluded = []
    for folder in sorted(mods_root.iterdir(), key=lambda p: p.name.lower()):
        if not folder.is_dir():
            continue
        about = folder / "About" / "About.xml"
        if (folder.name.startswith("!") or folder.name.endswith(" bak")
                or folder.name in EXCLUDE_FOLDERS or not about.is_file()):
            excluded.append(folder.name)
            continue
        info = parse_about(about)
        pid_file = folder / "About" / "PublishedFileId.txt"
        published_id = ""
        if pid_file.is_file():
            published_id = read_text(pid_file).strip().split()[0] if read_text(pid_file).strip() else ""
        mods.append({
            "folder": folder.name,
            "path": folder,
            "about_path": about,
            "published_id": published_id,
            **info,
        })
    return mods, excluded


def build_registry(mods):
    """packageId(소문자) -> 의존성 정보. 로컬 모드 + 알려진 외부 모드."""
    registry = {}
    for pkg, known in KNOWN_EXTERNAL.items():
        registry[pkg.lower()] = {
            "packageId": pkg,
            "displayName": known["displayName"],
            "workshopId": known["workshopId"],
            "downloadUrl": known["downloadUrl"],
            "assemblies": known["assemblies"],
            "namespaces": known["namespaces"],
            "local_folder": "",
        }
    for mod in mods:
        if not mod["packageId"]:
            continue
        key = mod["packageId"].lower()
        entry = registry.get(key, {
            "packageId": mod["packageId"], "displayName": mod["name"] or mod["folder"],
            "workshopId": "", "downloadUrl": "", "assemblies": [], "namespaces": [],
            "local_folder": "",
        })
        entry["local_folder"] = mod["folder"]
        if mod["published_id"]:
            entry["workshopId"] = mod["published_id"]
        if mod["name"]:
            entry["displayName"] = mod["name"]
        # 로컬 모드의 DLL 이름은 네임스페이스 신호로도 쓴다.
        # (예: using Defaults; / using FixedPawnGenerate;)
        for path in iter_mod_files(mod["path"]):
            if path.suffix.lower() == ".dll" and "Assemblies" in path.parts:
                if path.stem not in entry["assemblies"]:
                    entry["assemblies"].append(path.stem)
                if len(path.stem) >= 5 and path.stem not in entry["namespaces"]:
                    entry["namespaces"].append(path.stem)
        registry[key] = entry
    return registry


def add_subscribed_registry(registry, mods_root):
    """
    구독 중인 창작마당 폴더를 스캔해 packageId -> 창작마당 id를 채운다.
    Mods 폴더 기준: ..\\..\\..\\workshop\\content\\294100\\<id>\\About\\About.xml
    """
    candidates = [
        mods_root.parent.parent.parent / "workshop" / "content" / "294100",
        Path(r"G:\steamcmd\steamapps\workshop\content\294100"),
    ]
    added = 0
    for root in candidates:
        if not root.is_dir():
            continue
        for folder in root.iterdir():
            if not folder.is_dir() or not folder.name.isdigit():
                continue
            about = folder / "About" / "About.xml"
            if not about.is_file():
                continue
            info = parse_about(about)
            pkg = info["packageId"]
            if not pkg:
                continue
            entry = registry.setdefault(pkg.lower(), {
                "packageId": pkg,
                "displayName": info["name"] or pkg,
                "workshopId": "", "downloadUrl": "",
                "assemblies": [], "namespaces": [], "local_folder": "",
            })
            if not entry["workshopId"]:
                entry["workshopId"] = folder.name
                added += 1
            if info["name"] and entry["displayName"] == pkg:
                entry["displayName"] = info["name"]
    return added


def iter_mod_files(mod_path):
    for path in mod_path.rglob("*"):
        if not path.is_file():
            continue
        rel_parts = path.relative_to(mod_path).parts
        if any(part in SKIP_DIR_NAMES for part in rel_parts[:-1]):
            continue
        yield path


def bundled_assemblies(mod_path):
    names = set()
    for path in iter_mod_files(mod_path):
        if path.suffix.lower() == ".dll" and "Assemblies" in path.parts:
            names.add(path.stem.lower())
    return names


def local_assembly_map(mods):
    """로컬 모드가 제공하는 DLL 이름(소문자) -> packageId."""
    mapping = {}
    for mod in mods:
        if not mod["packageId"]:
            continue
        for path in iter_mod_files(mod["path"]):
            if path.suffix.lower() == ".dll" and "Assemblies" in path.parts:
                mapping.setdefault(path.stem.lower(), mod["packageId"])
    return mapping


def strip_debug_blocks(text):
    """#if DEBUG ... #endif 블록을 제거한다. #else 쪽은 릴리스 코드라 남긴다."""
    out = []
    depth = 0        # DEBUG 블록 안에 있는 깊이
    in_else = False  # DEBUG 블록의 #else 구간인지
    for line in text.splitlines():
        stripped = line.strip()
        if re.match(r"#if\s+DEBUG\b", stripped):
            depth += 1
            in_else = False
            continue
        if depth and stripped.startswith("#else"):
            in_else = True
            continue
        if depth and stripped.startswith("#endif"):
            depth -= 1
            in_else = False
            continue
        if depth and not in_else:
            continue
        out.append(line)
    return "\n".join(out)


def scan_mod(mod, registry, assembly_map):
    """
    한 모드를 스캔해 증거를 모은다.
    반환: {packageId: {"level": confirmed|candidate|optional, "evidence": [..]}}
    """
    own_pkg = mod["packageId"].lower()
    bundled = bundled_assemblies(mod["path"])
    findings = {}

    def add(pkg, level, evidence):
        if not pkg or pkg.lower() == own_pkg or pkg.lower() in IGNORE_PACKAGE_IDS:
            return
        # 표시용 packageId는 레지스트리의 정식 표기를 쓴다.
        canonical = registry.get(pkg.lower(), {}).get("packageId", pkg)
        entry = findings.setdefault(canonical, {"level": "optional", "evidence": []})
        rank = {"optional": 0, "candidate": 1, "confirmed": 2}
        upgraded = rank[level] > rank[entry["level"]]
        if upgraded:
            entry["level"] = level
        if evidence not in entry["evidence"]:
            if upgraded:
                entry["evidence"].insert(0, evidence)
            elif len(entry["evidence"]) < 6:
                entry["evidence"].append(evidence)
            entry["evidence"] = entry["evidence"][:6]

    # 신호 테이블: 어셈블리 이름 / 네임스페이스 -> packageId
    assembly_signal = {}
    namespace_signal = {}
    for key, entry in registry.items():
        for asm in entry.get("assemblies", []):
            assembly_signal[asm.lower()] = entry["packageId"]
        for ns in entry.get("namespaces", []):
            namespace_signal[ns] = entry["packageId"]
    for asm, pkg in assembly_map.items():
        assembly_signal.setdefault(asm, pkg)

    def assembly_dependency(asm_name, evidence, level="confirmed"):
        pkg = assembly_signal.get(asm_name.lower())
        if not pkg:
            return
        if asm_name.lower() in bundled:
            return  # DLL을 동봉한 경우 별도 모드가 필요 없다
        add(pkg, level, evidence)

    for path in iter_mod_files(mod["path"]):
        rel = path.relative_to(mod["path"]).as_posix()
        suffix = path.suffix.lower()

        # ---- DLL 메타데이터 문자열에서 참조 어셈블리 탐지
        if suffix == ".dll" and "Assemblies" in path.parts:
            if path.stat().st_size > MAX_DLL_BYTES:
                continue
            try:
                data = path.read_bytes()
            except OSError:
                continue
            for asm, pkg in assembly_signal.items():
                if pkg.lower() == own_pkg or asm in bundled:
                    continue
                # 자기 DLL 파일명과 같은 어셈블리는 자기 참조로 보지 않는다.
                if path.stem.lower() == asm:
                    continue
                # 흔한 단어인 어셈블리 이름(Defaults, MaxFishPopulation 등)은
                # DLL 문자열만으로 증거 삼지 않는다. 자기 설정 이름과 겹친다.
                # 숫자/점/밑줄/내부 대문자가 있는 distinctive한 이름만 본다.
                original = next(
                    (a for a in registry[pkg.lower()].get("assemblies", [])
                     if a.lower() == asm), asm)
                distinctive = (
                    any(c.isdigit() or c in "._" for c in original)
                    or pkg.lower() in {k.lower() for k in KNOWN_EXTERNAL})
                if not distinctive or len(asm) < 5:
                    continue
                # 메타데이터 문자열 힙에서 이름은 널 문자로 둘러싸여 있다.
                # 부분일치(예: AlienRace.StylingStation 속 alienrace)는 제외하고
                # 대소문자까지 정확히 맞춘다(자기 필드 maxFishPopulation 등 제외).
                needle = b"\x00" + original.encode("utf-8", errors="ignore") + b"\x00"
                if needle in data:
                    add(pkg, "confirmed", f"{rel} DLL이 {original} 어셈블리 참조")
            continue

        if suffix not in TEXT_SUFFIXES or path.stat().st_size > MAX_TEXT_BYTES:
            continue
        if rel == "About/About.xml":
            continue
        try:
            text = read_text(path)
        except OSError:
            continue
        if suffix == ".xml":
            # 주석 처리된 Def는 실제 의존이 아니다.
            text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
        if suffix == ".cs":
            text = strip_debug_blocks(text)

        is_code = suffix in (".cs", ".csproj", ".props", ".targets")
        is_xml = suffix == ".xml"
        is_doc = suffix in (".md", ".txt")

        # ---- 선택 의존 신호 (필수 아님)
        for m in re.finditer(r'MayRequire(?:AnyOf)?\s*=\s*"([^"]+)"', text):
            for pkg in re.split(r"[,;]", m.group(1)):
                add(pkg.strip(), "optional", f"{rel} MayRequire")
        for m in re.finditer(r'IfModActive\s*=\s*"([^"]+)"', text):
            add(m.group(1).strip(), "optional", f"{rel} IfModActive")
        if "PatchOperationFindMod" in text:
            for m in re.finditer(r"<packageId>([^<]+)</packageId>", text):
                add(m.group(1).strip(), "candidate",
                    f"{rel} PatchOperationFindMod 조건부 패치")

        # ---- 프로젝트 참조
        if suffix in (".csproj", ".props", ".targets"):
            for m in re.finditer(r'<Reference\s+Include="([^",]+)', text):
                assembly_dependency(m.group(1).strip(),
                                      f"{rel} Reference {m.group(1).strip()}")
            for m in re.finditer(r"<HintPath>([^<]+)</HintPath>", text):
                stem = Path(m.group(1).strip().replace("\\", "/")).stem
                assembly_dependency(stem, f"{rel} HintPath {stem}.dll")
            for m in re.finditer(r'<PackageReference\s+Include="([^"]+)"', text):
                name = m.group(1).strip()
                if "harmony" in name.lower():
                    assembly_dependency("0Harmony", f"{rel} PackageReference {name}")
                elif "prepatcher" in name.lower():
                    add("zetrith.prepatcher", "confirmed",
                        f"{rel} PackageReference {name}")
            for m in re.finditer(r'<ProjectReference\s+Include="([^"]+)"', text):
                ref = m.group(1).replace("\\", "/")
                for key, entry in registry.items():
                    folder = entry.get("local_folder", "")
                    if folder and f"/{folder}/" in f"/{ref}" and key != own_pkg:
                        add(entry["packageId"], "confirmed",
                            f"{rel} ProjectReference {folder}")

        # ---- C# using / 네임스페이스 참조
        if suffix == ".cs":
            for m in re.finditer(r"^\s*using\s+([A-Za-z0-9_.]+)\s*;", text, re.M):
                ns = m.group(1)
                for known_ns, pkg in namespace_signal.items():
                    if ns == known_ns or ns.startswith(known_ns + "."):
                        entry = registry[pkg.lower()]
                        if any(a.lower() in bundled for a in entry.get("assemblies", [])):
                            continue
                        add(pkg, "confirmed", f"{rel} using {ns}")
            # 리플렉션으로 찾는 타입은 선택 의존일 수 있어 후보로만 둔다.
            for m in re.finditer(
                    r'(?:TypeByName|AccessTools\.TypeByName|GetType)\s*\(\s*"([A-Za-z0-9_.]+)"',
                    text):
                type_name = m.group(1)
                for known_ns, pkg in namespace_signal.items():
                    if type_name.startswith(known_ns + "."):
                        add(pkg, "candidate", f"{rel} 리플렉션 {type_name}")

        # ---- Defs/Patches XML의 클래스 네임스페이스 (무조건 참조면 필수)
        if is_xml and ("Defs" in path.parts or "Patches" in path.parts
                       or path.name == "LoadFolders.xml"):
            for known_ns, pkg in namespace_signal.items():
                if known_ns + "." in text:
                    # MayRequire가 붙은 줄뿐이면 선택 의존으로 이미 기록됐다.
                    hard_lines = [ln for ln in text.splitlines()
                                  if known_ns + "." in ln and "MayRequire" not in ln]
                    if hard_lines:
                        entry = registry[pkg.lower()]
                        if any(a.lower() in bundled for a in entry.get("assemblies", [])):
                            continue
                        add(pkg, "confirmed", f"{rel} XML 클래스 {known_ns}.*")

        # ---- packageId 직접 언급
        for key, entry in registry.items():
            if key == own_pkg:
                continue
            if entry["packageId"] in text:
                if is_code:
                    add(entry["packageId"], "candidate",
                        f"{rel} 코드에 packageId 언급")
                elif is_doc and "/" not in rel and re.search(
                        r"(requires?|depend|필요|의존|필수)", text, re.I):
                    add(entry["packageId"], "candidate",
                        f"{rel} 문서에 의존 언급")

    # ---- loadAfter에만 있는 항목은 후보
    for pkg in mod["loadAfter"]:
        add(pkg, "candidate", "About loadAfter에만 있음")

    # ---- 설명에 필수라고 적힌 알려진 모드 이름
    desc = mod["description"]
    if desc:
        sentences = re.split(r"(?<=[.!?。])\s+|\n", desc)
        for key, entry in registry.items():
            if key == own_pkg:
                continue
            name = entry["displayName"]
            if not name or len(name) < 4:
                continue
            for sentence in sentences:
                if name.lower() not in sentence.lower():
                    continue
                if not re.search(r"(requires?|depend|필요|의존|필수)", sentence, re.I):
                    continue
                # "필요하지 않습니다", "not required", "선택" 같은 부정/선택 문장 제외
                if re.search(r"(필요하지|필요 없|not required|no longer required|"
                             r"optional|선택)", sentence, re.I):
                    continue
                add(entry["packageId"], "candidate", "About 설명에 의존 언급")
                break

    return findings


def fetch_workshop_required_api(published_ids):
    """
    Steam API GetPublishedFileDetails를 한 번의 요청으로 일괄 조회한다.
    페이지 순차 조회보다 요청 제한에 훨씬 덜 걸린다.
    반환: {id: set(child_ids)} 인데, children 필드가 없는 항목은 넣지 않는다
    (없는 것을 빈 목록으로 단정하지 않기 위해서다).
    """
    import urllib.parse
    data = {"itemcount": str(len(published_ids))}
    for i, pid in enumerate(published_ids):
        data[f"publishedfileids[{i}]"] = str(pid)
    body = urllib.parse.urlencode(data).encode("utf-8")
    req = urllib.request.Request(
        "https://api.steampowered.com/ISteamRemoteStorage/"
        "GetPublishedFileDetails/v1/",
        data=body,
        headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            payload = json.loads(resp.read().decode("utf-8", errors="replace"))
    except Exception:  # noqa: BLE001
        return {}
    details = (payload.get("response") or {}).get("publishedfiledetails") or []
    result = {}
    for item in details:
        pid = str(item.get("publishedfileid") or "")
        if not pid or "children" not in item:
            continue
        children = set()
        for child in item.get("children") or []:
            cid = str(child.get("publishedfileid") or "")
            if cid and cid != pid:
                children.add(cid)
        result[pid] = children
    return result


def fetch_workshop_required(published_id):
    """
    창작마당 페이지에서 현재 Required items id 목록을 읽는다.
    반환: (set(ids), "") 성공 / (None, 사유) 확인 불가
    """
    url = (f"https://steamcommunity.com/sharedfiles/filedetails/"
           f"?id={published_id}&l=english")
    req = urllib.request.Request(url, headers={
        "User-Agent": ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
                       "AppleWebKit/537.36 (KHTML, like Gecko) "
                       "Chrome/131.0 Safari/537.36"),
        "Accept-Language": "en-US,en;q=0.9",
    })
    last_error = ""
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                html = resp.read().decode("utf-8", errors="replace")
            break
        except urllib.error.HTTPError as exc:
            last_error = f"HTTP {exc.code}"
            if exc.code == 429:
                return None, "Steam 요청 제한(429)"
            if exc.code == 403:
                return None, "HTTP 403"
            time.sleep(2 * (attempt + 1))
        except Exception as exc:  # noqa: BLE001
            last_error = str(exc)
            time.sleep(2 * (attempt + 1))
    else:
        return None, last_error or "조회 실패"

    marker = "This item requires all of the following other items"
    idx = html.find(marker)
    if idx < 0:
        # 필요항목 상자가 없으면 빈 목록. 단, 페이지 자체가 정상인지 확인한다.
        if "Subscribe to download" in html or "workshopItemTitle" in html:
            return set(), ""
        return None, "페이지 구조 확인 불가"
    segment = html[idx:idx + 20000]
    # 필요항목 상자 뒤의 다른 영역(컬렉션 등) 링크를 섞지 않도록 자른다.
    for end_marker in ("Subscribe to download", "workshopItemDescription",
                       'id="ItemDescription"'):
        end = segment.find(end_marker)
        if end > 0:
            segment = segment[:end]
            break
    ids = set(re.findall(r"filedetails/\?id=(\d+)", segment))
    ids.discard(str(published_id))
    return ids, ""


def analyze(mods, registry, check_workshop=True):
    assembly_map = local_assembly_map(mods)
    with ThreadPoolExecutor(max_workers=8) as pool:
        all_findings = list(pool.map(
            lambda m: scan_mod(m, registry, assembly_map), mods))

    results = []
    for mod, findings in zip(mods, all_findings):
        declared = {d["packageId"].lower(): d for d in mod["dependencies"]}
        load_after = {p.lower() for p in mod["loadAfter"]}
        rows = []
        # 기존 선언 + 발견된 증거를 합친다.
        pkgs = {}
        for pkg_lower, dep in declared.items():
            pkgs[dep["packageId"]] = {"level": "declared", "evidence": ["About 선언됨"]}
        for pkg, found in findings.items():
            if pkg.lower() in declared:
                pkgs[declared[pkg.lower()]["packageId"]]["evidence"].extend(
                    found["evidence"][:2])
            else:
                pkgs[pkg] = found
        for pkg, found in sorted(pkgs.items()):
            entry = registry.get(pkg.lower(), {})
            dep = declared.get(pkg.lower(), {})
            workshop_id = (workshop_id_from_url(dep.get("steamWorkshopUrl", ""))
                           or entry.get("workshopId", ""))
            rows.append({
                "packageId": pkg,
                "displayName": dep.get("displayName") or entry.get("displayName") or pkg,
                "level": found["level"],
                "evidence": found["evidence"],
                "declared": pkg.lower() in declared,
                "in_load_after": pkg.lower() in load_after,
                "workshop_id": workshop_id,
                "download_url": dep.get("downloadUrl") or entry.get("downloadUrl", ""),
                "missing_steam_url": bool(dep) and not dep.get("steamWorkshopUrl"),
                "known": pkg.lower() in registry,
            })
        results.append({"mod": mod, "deps": rows})

    for result in results:
        desired = {}
        for dep in result["deps"]:
            if dep["level"] in ("declared", "confirmed") and dep["workshop_id"]:
                desired[dep["workshop_id"]] = dep
        result["workshop_desired"] = desired

    if check_workshop:
        # 병렬로 몰면 Steam이 429를 준다. 순차로, 간격을 두고 조회하고
        # 429가 나오면 그 자리에서 멈춘다(나머지는 확인 불가로 남긴다).
        targets = [r for r in results
                   if r["mod"]["published_id"] and r["workshop_desired"]]
        print(f"창작마당 필요항목 조회 중... ({len(targets)}개)")
        # Steamworks 도우미가 조회해 둔 현재 필요항목이 있으면 그걸 쓴다.
        cache_path = Path(__file__).resolve().parent / "workshop_current.txt"
        if cache_path.is_file():
            cached = {}
            for line in cache_path.read_text(encoding="utf-8",
                                             errors="replace").splitlines():
                if ":" not in line:
                    continue
                pid, _, rest = line.partition(":")
                cached[pid.strip()] = {c.strip() for c in rest.split(",")
                                        if c.strip()}
            hit = 0
            for result in targets:
                pid = result["mod"]["published_id"]
                if pid in cached:
                    result["workshop_current"] = cached[pid]
                    result["workshop_error"] = ""
                    hit += 1
            if hit:
                print(f"  workshop_current.txt에서 {hit}개 확인했습니다.")
                targets = [r for r in targets
                           if r["mod"]["published_id"] not in cached]
        api_result = fetch_workshop_required_api(
            [r["mod"]["published_id"] for r in targets])
        if api_result:
            print(f"  Steam API로 {len(api_result)}개 확인했습니다.")
        remaining = []
        for result in targets:
            pid = result["mod"]["published_id"]
            if pid in api_result:
                result["workshop_current"] = api_result[pid]
                result["workshop_error"] = ""
            else:
                remaining.append(result)
        targets = remaining
        rate_limited = False
        forbidden_streak = 0
        for i, result in enumerate(targets):
            if rate_limited:
                result["workshop_current"] = None
                result["workshop_error"] = "Steam 요청 제한(429)으로 중단"
                continue
            current, error = fetch_workshop_required(result["mod"]["published_id"])
            result["workshop_current"] = current
            result["workshop_error"] = error
            if "403" in error:
                forbidden_streak += 1
                if forbidden_streak >= 3:
                    rate_limited = True
                    print("  Steam 페이지가 403으로 막고 있습니다."
                          " 페이지 조회를 중단합니다."
                          " check_workshop_deps.bat(Steamworks 조회)를 쓰세요.")
            else:
                forbidden_streak = 0
            if "429" in error:
                rate_limited = True
                print("  Steam 요청 제한(429). 창작마당 조회를 중단합니다."
                      " 잠시 뒤 다시 실행하면 이어서 확인할 수 있습니다.")
            elif i + 1 < len(targets):
                time.sleep(1.2)
    for result in results:
        result.setdefault("workshop_current", None)
        result.setdefault("workshop_error", "" if check_workshop else "조회 안 함")
        desired = result["workshop_desired"]
        current = result["workshop_current"]
        if current is None:
            result["workshop_missing"] = None
        else:
            result["workshop_missing"] = [desired[k] for k in sorted(desired)
                                          if k not in current]
            result["workshop_extra"] = sorted(current - set(desired))
    return results


def build_report(results, excluded, mods_root):
    lines = []
    lines.append(f"RimWorld 모드 의존관계 감사  {datetime.now():%Y-%m-%d %H:%M}")
    lines.append(f"Mods 폴더: {mods_root}")
    lines.append(f"대상 모드 {len(results)}개 / 제외 {len(excluded)}개"
                 f" ({', '.join(excluded)})")
    lines.append("")

    def section(title, rows):
        lines.append(f"== {title} ({len(rows)}건) ==")
        lines.extend(rows if rows else ["  없음"])
        lines.append("")

    missing_about, missing_url, missing_load_after = [], [], []
    candidates, optionals, unknown = [], [], []
    workshop_missing, workshop_unknown, workshop_extra = [], [], []
    parse_errors = []

    for result in results:
        mod = result["mod"]
        label = f"{mod['folder']} ({mod['name'] or mod['packageId']})"
        if mod["parse_error"]:
            parse_errors.append(f"  {label}: About.xml 파싱 실패 {mod['parse_error']}")
        for dep in result["deps"]:
            ev = "; ".join(dep["evidence"][:3])
            if dep["level"] == "confirmed" and not dep["declared"]:
                missing_about.append(
                    f"  {label} -> {dep['displayName']} ({dep['packageId']})"
                    f" 창작마당 {dep['workshop_id'] or 'id 모름'} | {ev}")
            elif dep["level"] == "candidate":
                candidates.append(
                    f"  {label} -> {dep['displayName']} ({dep['packageId']}) | {ev}")
            elif dep["level"] == "optional":
                optionals.append(
                    f"  {label} -> {dep['displayName']} ({dep['packageId']}) | {ev}")
            if (dep["declared"] and dep["missing_steam_url"]
                    and dep["packageId"].lower() not in IGNORE_PACKAGE_IDS):
                missing_url.append(
                    f"  {label} -> {dep['displayName']} ({dep['packageId']})"
                    f" steamWorkshopUrl 없음"
                    f" (알려진 id: {dep['workshop_id'] or '모름'})")
            if (dep["level"] in ("declared", "confirmed")
                    and not dep["in_load_after"]
                    and dep["packageId"].lower() not in IGNORE_PACKAGE_IDS):
                missing_load_after.append(
                    f"  {label} -> {dep['displayName']} ({dep['packageId']})")
            if not dep["known"] and dep["level"] in ("confirmed", "candidate"):
                unknown.append(
                    f"  {label} -> {dep['packageId']} (표시 이름/창작마당 id 확인 필요)")
        if mod["published_id"]:
            if result["workshop_missing"] is None:
                if result["workshop_desired"]:
                    workshop_unknown.append(
                        f"  {label} id={mod['published_id']}:"
                        f" {result['workshop_error']}")
            else:
                for dep in result["workshop_missing"]:
                    workshop_missing.append(
                        f"  {label} id={mod['published_id']} ->"
                        f" {dep['displayName']} (창작마당 {dep['workshop_id']})")
                for extra in result.get("workshop_extra", []):
                    workshop_extra.append(
                        f"  {label} id={mod['published_id']} -> 창작마당 {extra}"
                        f" (About 의존성에 없음, 제거 여부는 직접 판단)")

    section("About에 없는 확정 의존성 (적용 대상)", missing_about)
    section("선언됐지만 steamWorkshopUrl 없는 의존성", missing_url)
    section("loadAfter에 없는 확정/선언 의존성", missing_load_after)
    section("창작마당 필요항목 누락", workshop_missing)
    section("창작마당 확인 불가", workshop_unknown)
    section("창작마당에만 있는 필요항목", workshop_extra)
    section("후보 (자동 적용 안 함, 검토 필요)", candidates)
    section("선택 의존 (MayRequire 등, 필수 아님)", optionals)
    section("알 수 없는 packageId", unknown)
    section("About 파싱 오류", parse_errors)
    return "\n".join(lines) + "\n", {
        "missing_about": len(missing_about),
        "missing_url": len(missing_url),
        "missing_load_after": len(missing_load_after),
        "workshop_missing": len(workshop_missing),
        "candidates": len(candidates),
    }


def xml_escape(text):
    return (text.replace("&", "&amp;").replace("<", "&lt;")
            .replace(">", "&gt;").replace('"', "&quot;"))


def dependency_li(dep, indent):
    parts = [f"{indent}<li>",
             f"{indent}  <packageId>{xml_escape(dep['packageId'])}</packageId>",
             f"{indent}  <displayName>{xml_escape(dep['displayName'])}</displayName>"]
    if dep["workshop_id"]:
        parts.append(
            f"{indent}  <steamWorkshopUrl>steam://url/CommunityFilePage/"
            f"{dep['workshop_id']}</steamWorkshopUrl>")
    if dep["download_url"]:
        parts.append(
            f"{indent}  <downloadUrl>{xml_escape(dep['download_url'])}</downloadUrl>")
    parts.append(f"{indent}</li>")
    return "\n".join(parts)


def mask_xml_comments(text):
    """주석 구간을 같은 길이 공백으로 가려, 주석 안 태그를 찾지 않게 한다."""
    return re.sub(r"<!--.*?-->",
                  lambda m: " " * len(m.group(0)), text, flags=re.S)


def insert_before_tag(text, tag, insertion):
    """주석 밖에 있는 첫 </tag> 앞에 insertion을 넣는다. 없으면 None."""
    masked = mask_xml_comments(text)
    idx = masked.find(f"</{tag}>")
    if idx < 0:
        return None
    return text[:idx] + insertion + text[idx:]



def apply_about(results, backup_root):
    """확정 누락 의존성 + steamWorkshopUrl + loadAfter를 About.xml에 반영한다."""
    changed = []
    for result in results:
        mod = result["mod"]
        to_add = [d for d in result["deps"]
                  if d["level"] == "confirmed" and not d["declared"]]
        url_fill = [d for d in result["deps"]
                    if d["declared"] and d["missing_steam_url"] and d["workshop_id"]
                    and d["packageId"].lower() not in IGNORE_PACKAGE_IDS]
        load_after_add = [d for d in result["deps"]
                          if d["level"] in ("declared", "confirmed")
                          and not d["in_load_after"]
                          and d["packageId"].lower() not in IGNORE_PACKAGE_IDS]
        if not (to_add or url_fill or load_after_add):
            continue

        about_path = mod["about_path"]
        raw = about_path.read_bytes()
        bom = raw.startswith(b"\xef\xbb\xbf")
        text = raw.decode("utf-8-sig")
        newline = "\r\n" if "\r\n" in text else "\n"
        original = text

        # 기존 의존성에 steamWorkshopUrl 채우기: 해당 packageId li 안에 삽입
        for dep in url_fill:
            pattern = re.compile(
                r"(<packageId>\s*" + re.escape(dep["packageId"]) +
                r"\s*</packageId>(?:(?!</li>).)*?)(</li>)", re.S)
            def repl(m, dep=dep):
                inner = m.group(1)
                if "steamWorkshopUrl" in inner:
                    return m.group(0)
                return (inner + newline + "      <steamWorkshopUrl>"
                        f"steam://url/CommunityFilePage/{dep['workshop_id']}"
                        "</steamWorkshopUrl>" + newline + "    " + m.group(2))
            text, count = pattern.subn(repl, text, count=1)
            if count == 0:
                print(f"  [경고] {mod['folder']}: {dep['packageId']} li를 찾지 못해"
                      " steamWorkshopUrl을 넣지 못했습니다.")

        # 새 의존성 추가
        if to_add:
            block = newline.join(dependency_li(d, "    ") for d in to_add)
            inserted = insert_before_tag(
                text, "modDependencies", block + newline + "  ")
            if inserted is not None:
                text = inserted
            else:
                new_block = ("  <modDependencies>" + newline + block + newline
                             + "  </modDependencies>" + newline)
                anchor = re.search(r"</supportedVersions>\s*\n", text)
                if anchor:
                    text = text[:anchor.end()] + new_block + text[anchor.end():]
                elif "<description" in text:
                    idx = text.index("<description")
                    line_start = text.rfind("\n", 0, idx) + 1
                    text = text[:line_start] + new_block + text[line_start:]
                else:
                    text = text.replace("</ModMetaData>",
                                        new_block + "</ModMetaData>", 1)

        # loadAfter 추가
        if load_after_add:
            items = newline.join(
                f"    <li>{xml_escape(d['packageId'])}</li>" for d in load_after_add)
            inserted = insert_before_tag(
                text, "loadAfter", items + newline + "  ")
            if inserted is not None:
                text = inserted
            else:
                new_block = ("  <loadAfter>" + newline + items + newline
                             + "  </loadAfter>" + newline)
                masked = mask_xml_comments(text)
                if "</modDependencies>" in masked:
                    idx = masked.index("</modDependencies>") + len("</modDependencies>")
                    text = text[:idx] + newline + new_block.rstrip("\r\n") + text[idx:]
                elif "<description" in text:
                    idx = text.index("<description")
                    line_start = text.rfind("\n", 0, idx) + 1
                    text = text[:line_start] + new_block + text[line_start:]
                else:
                    text = text.replace("</ModMetaData>",
                                        new_block + "</ModMetaData>", 1)

        if text == original:
            continue
        # XML 파싱 검증 후에만 쓴다.
        try:
            ET.fromstring(text)
        except Exception as exc:  # noqa: BLE001
            print(f"  [실패] {mod['folder']}: 수정 후 XML 파싱 실패 {exc} - 건너뜀")
            continue
        backup_path = backup_root / mod["folder"] / "About.xml"
        backup_path.parent.mkdir(parents=True, exist_ok=True)
        backup_path.write_bytes(raw)
        about_path.write_bytes(
            (b"\xef\xbb\xbf" if bom else b"") + text.encode("utf-8"))
        changed.append(mod["folder"])
        print(f"  [수정] {mod['folder']}: 의존성 {len(to_add)}개 추가,"
              f" URL {len(url_fill)}개 보충, loadAfter {len(load_after_add)}개 추가")
    return changed


def find_mods_root(argv):
    args = [a for a in argv if not a.startswith("--")]
    if args:
        return Path(args[0])
    here = Path(__file__).resolve().parent
    # RimWorldModBase\tools 에 있으면 Mods는 두 단계 위다.
    if here.name == "tools" and here.parent.name == "RimWorldModBase":
        return here.parent.parent
    return Path.cwd()


def main(argv):
    apply_mode = "--apply-about" in argv
    check_workshop = "--no-workshop" not in argv
    mods_root = find_mods_root(argv)
    if not mods_root.is_dir():
        print(f"Mods 폴더를 찾지 못했습니다: {mods_root}")
        return 1

    mods, excluded = collect_mods(mods_root)
    registry = build_registry(mods)
    subscribed = add_subscribed_registry(registry, mods_root)
    if subscribed:
        print(f"구독 창작마당 폴더에서 packageId {subscribed}개의 id를 확인했습니다.")
    print(f"대상 모드 {len(mods)}개 스캔 중... (제외 {len(excluded)}개)")
    results = analyze(mods, registry, check_workshop=check_workshop)
    report, counts = build_report(results, excluded, mods_root)

    out_dir = Path(__file__).resolve().parent
    report_path = out_dir / "dependency_report.txt"
    report_path.write_text(report, encoding="utf-8")
    json_path = out_dir / "dependency_report.json"
    serializable = []
    for result in results:
        serializable.append({
            "folder": result["mod"]["folder"],
            "name": result["mod"]["name"],
            "packageId": result["mod"]["packageId"],
            "author": result["mod"]["author"],
            "published_id": result["mod"]["published_id"],
            "deps": result["deps"],
            "workshop_current": (sorted(result["workshop_current"])
                                 if result["workshop_current"] is not None else None),
            "workshop_error": result["workshop_error"],
            "workshop_missing": ([d["workshop_id"]
                                  for d in result["workshop_missing"]]
                                 if result["workshop_missing"] is not None else None),
        })
    json_path.write_text(json.dumps(serializable, ensure_ascii=False, indent=2),
                         encoding="utf-8")

    # 창작마당 필요항목 작업 목록 (페이지 링크 + 추가할 항목)
    todo_lines = []
    for result in results:
        if not result["workshop_missing"]:
            continue
        mod = result["mod"]
        todo_lines.append(
            f"{mod['folder']}  https://steamcommunity.com/sharedfiles/"
            f"filedetails/?id={mod['published_id']}")
        for dep in result["workshop_missing"]:
            todo_lines.append(
                f"  추가: {dep['displayName']}  https://steamcommunity.com/"
                f"sharedfiles/filedetails/?id={dep['workshop_id']}")
    # Steamworks 도우미(WorkshopDeps)용 원하는 필요항목 쌍
    desired_pairs = []
    for result in results:
        mod = result["mod"]
        if not mod["published_id"]:
            continue
        for dep in result["deps"]:
            if (dep["level"] in ("declared", "confirmed") and dep["workshop_id"]
                    and dep["workshop_id"] != mod["published_id"]):
                desired_pairs.append(f"{mod['published_id']} {dep['workshop_id']}"
                                     f"  # {mod['folder']} -> {dep['displayName']}")
    desired_path = out_dir / "workshop_desired.txt"
    desired_path.write_text("\n".join(sorted(set(desired_pairs))) + "\n",
                            encoding="utf-8")
    todo_path = out_dir / "workshop_required_todo.txt"
    todo_path.write_text("\n".join(todo_lines) + ("\n" if todo_lines else "없음\n"),
                         encoding="utf-8")

    print(report)
    print(f"보고서: {report_path}")
    print(f"JSON: {json_path}")
    print(f"창작마당 작업 목록: {todo_path}")
    print(f"원하는 필요항목 쌍: {desired_path} ({len(set(desired_pairs))}쌍)")
    print(f"요약: About 누락 {counts['missing_about']}건 /"
          f" URL 누락 {counts['missing_url']}건 /"
          f" loadAfter 누락 {counts['missing_load_after']}건 /"
          f" 창작마당 누락 {counts['workshop_missing']}건 /"
          f" 후보 {counts['candidates']}건")

    if not apply_mode:
        print("\n미리보기만 했습니다. About.xml에 적용하려면"
              " apply_mod_dependencies.bat 를 실행하세요.")
        return 0

    if not (counts["missing_about"] or counts["missing_url"]
            or counts["missing_load_after"]):
        print("\n적용할 About 변경이 없습니다.")
        return 0
    answer = input("\n위 확정 항목만 About.xml에 적용합니다. 계속하려면 YES 입력: ")
    if answer.strip() != "YES":
        print("취소했습니다. 파일은 수정하지 않았습니다.")
        return 0
    backup_root = out_dir / f"dependency_backup_{datetime.now():%Y%m%d_%H%M%S}"
    changed = apply_about(results, backup_root)
    print(f"\nAbout.xml 수정 {len(changed)}개 모드. 백업: {backup_root}")
    print("버전과 CHANGELOG는 건드리지 않았습니다."
          " 커밋할 때 commit_all_mods가 함께 맞춥니다.")
    print("창작마당 필요항목은 workshop_required_todo.txt 목록대로"
          " 각 항목 페이지의 Add/Remove Required Items에서 추가해야 합니다.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
