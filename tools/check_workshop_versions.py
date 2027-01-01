#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Mods 폴더의 About.xml <modVersion>과 Steam 창작마당에 올라간 버전 비교.

창작마당 버전 확인 순서:
  1. 로컬 창작마당 다운로드 폴더
     (<SteamLibrary>\\steamapps\\workshop\\content\\294100\\<PublishedFileId>\\About\\About.xml)
  2. Steam Web API GetPublishedFileDetails 의 file_url(zip)을 받아
     그 안의 About/About.xml <modVersion> 읽기
  3. file_url이 없는 SteamPipe 항목은 steamcmd.exe가 있으면
     workshop_download_item(anonymous)으로 임시 폴더에 받아 About.xml 읽기
  4. 그래도 안 되면 '확인 불가'로 표시

사용법:
  python check_workshop_versions.py [Mods폴더] [--steamcmd 경로] [--no-steamcmd]
                                    [--width 칸수]
  python check_workshop_versions.py --upload-diff [--allow-downgrade]
                                    [--steam-user 계정명] [--dry-run]
  Mods폴더를 생략하면 스크립트 위치 / 그 상위 폴더 / 기본 G: 경로 순으로 찾는다.
  결과는 화면 출력 + 스크립트 옆 workshop_version_report.txt 에 저장.
  화면 표시는 콘솔 창 가로 칸수에 맞춘다(못 읽으면 80칸, --width로 강제 가능).
  이름은 최대 30칸이고, 좁으면 출처 표기를 빼거나 이름 폭을 조금 줄여
  한 줄이 창 너비를 넘지 않게 한다. 전체 이름/id/출처는 CSV에 그대로 남는다.

기본 실행은 비교만 한다. --upload-diff를 줄 때만, 로컬/창작마당 버전이
둘 다 확인되고 서로 다른 항목만 steamcmd workshop_build_item으로 올린다.
PublishedFileId가 없거나 창작마당 버전을 확인 못 한 항목은 올리지 않으며
새 창작마당 항목도 만들지 않는다. 로컬이 더 낮은 항목은 기본 제외하고
--allow-downgrade일 때만 포함한다. 업로드 전 목록을 보여주고 YES가 필요하다.
제목/설명/태그는 VDF에 넣지 않아 기존 창작마당 설명을 덮어쓰지 않는다.
로그인은 steamcmd 캐시 세션을 먼저 쓴다. 캐시된 계정명을 steamcmd
설정(config/loginusers.vdf, config/config.vdf의 Accounts)에서 자동으로
읽어 +login <계정>으로 재사용하므로 계정명을 묻지 않는다. 캐시가 없거나
만료됐을 때만 계정명을 한 번 입력받아 대화형 로그인한다.
--steam-user는 계정을 강제 지정할 때만 쓴다. 비밀번호는 읽거나 저장하지
않으며 steamcmd가 직접 묻는다.
--dry-run은 스테이징/VDF 생성까지만 하고 로그인/업로드는 하지 않는다.
표준 라이브러리만 사용.
"""
import csv
import datetime
import fnmatch
import io
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import unicodedata
import urllib.parse
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import xml.etree.ElementTree as ET

APP_ID = "294100"  # RimWorld
API_URL = "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/"
DEFAULT_MODS = Path(r"G:\SteamLibrary\steamapps\common\RimWorld\Mods")
DEFAULT_STEAMCMD = Path(r"G:\steamcmd\steamcmd.exe")
NAME_WIDTH = 30        # 이름 표시 최대 칸수
DEFAULT_WIDTH = 80     # 콘솔 너비를 못 읽을 때 기준 칸수


def terminal_width(argv):
    """--width 값, 없으면 콘솔 창 가로 칸수(못 읽으면 80)."""
    for i, a in enumerate(argv):
        value = None
        if a == "--width" and i + 1 < len(argv):
            value = argv[i + 1]
        elif a.startswith("--width="):
            value = a.split("=", 1)[1]
        if value is not None:
            try:
                return max(50, min(200, int(value)))
            except ValueError:
                break
    try:
        return max(50, min(200, shutil.get_terminal_size(
            fallback=(DEFAULT_WIDTH, 24)).columns))
    except OSError:
        return DEFAULT_WIDTH


def find_mods_root(argv):
    positional = []
    skip_next = False
    for a in argv[1:]:
        if skip_next:
            skip_next = False
        elif a in ("--steamcmd", "--width", "--steam-user"):
            skip_next = True
        elif not a.startswith("--"):
            positional.append(a)
    if positional:
        return Path(positional[0])
    here = Path(__file__).resolve().parent
    for cand in (here, here.parent, here.parent.parent, DEFAULT_MODS):
        # 하위 폴더 중 About/About.xml 이 있으면 Mods 루트로 본다
        try:
            if any((p / "About" / "About.xml").is_file()
                   for p in cand.iterdir() if p.is_dir()):
                return cand
        except OSError:
            pass
    return DEFAULT_MODS


def parse_about(path_or_bytes):
    """About.xml 에서 (name, modVersion) 추출. 실패 시 (None, None)."""
    try:
        if isinstance(path_or_bytes, (bytes, bytearray)):
            text = bytes(path_or_bytes).decode("utf-8-sig", errors="replace")
        else:
            text = Path(path_or_bytes).read_text(encoding="utf-8-sig", errors="replace")
    except OSError:
        return None, None
    name = version = None
    try:
        root = ET.fromstring(text)
        for tag in ("name", "modVersion"):
            el = root.find(tag)
            if el is not None and el.text and el.text.strip():
                if tag == "name":
                    name = el.text.strip()
                else:
                    version = el.text.strip()
    except ET.ParseError:
        pass
    if name is None:
        m = re.search(r"<name>(.*?)</name>", text, re.S)
        if m:
            name = m.group(1).strip()
    if version is None:
        m = re.search(r"<modVersion[^>]*>(.*?)</modVersion>", text, re.S)
        if m:
            version = m.group(1).strip()
    return name, version


def scan_local(mods_root):
    mods = []
    for folder in sorted(p for p in mods_root.iterdir() if p.is_dir()):
        about = folder / "About" / "About.xml"
        if not about.is_file():
            continue
        name, version = parse_about(about)
        pid_file = folder / "About" / "PublishedFileId.txt"
        pid = None
        if pid_file.is_file():
            raw = pid_file.read_text(encoding="utf-8-sig", errors="replace").strip()
            m = re.search(r"\d{6,}", raw)
            if m:
                pid = m.group(0)
        mods.append({"folder": folder.name, "path": folder,
                     "name": name or folder.name,
                     "local": version, "pid": pid, "workshop": None,
                     "source": None, "note": ""})
    return mods


def workshop_content_root(mods_root):
    # ...\steamapps\common\RimWorld\Mods -> ...\steamapps\workshop\content\294100
    for parent in mods_root.parents:
        cand = parent / "workshop" / "content" / APP_ID
        if cand.is_dir():
            return cand
        cand2 = parent.parent / "workshop" / "content" / APP_ID
        if cand2.is_dir():
            return cand2
    return None


def fetch_details(pids):
    """Steam API 일괄 조회. {pid: detail} 반환."""
    details = {}
    for i in range(0, len(pids), 50):
        chunk = pids[i:i + 50]
        form = {"itemcount": str(len(chunk))}
        for j, pid in enumerate(chunk):
            form[f"publishedfileids[{j}]"] = pid
        data = urllib.parse.urlencode(form).encode()
        req = urllib.request.Request(API_URL, data=data,
                                     headers={"User-Agent": "check_workshop_versions/1.0"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            payload = json.load(resp)
        for d in payload.get("response", {}).get("publishedfiledetails", []):
            details[str(d.get("publishedfileid"))] = d
    return details


def version_from_zip_url(url):
    req = urllib.request.Request(url, headers={"User-Agent": "check_workshop_versions/1.0"})
    with urllib.request.urlopen(req, timeout=120) as resp:
        blob = resp.read()
    with zipfile.ZipFile(io.BytesIO(blob)) as zf:
        cands = [n for n in zf.namelist()
                 if n.replace("\\", "/").lower().endswith("about/about.xml")]
        if not cands:
            return None
        cands.sort(key=lambda n: (n.count("/"), len(n)))
        return parse_about(zf.read(cands[0]))[1]


def find_steamcmd(argv):
    if "--no-steamcmd" in argv:
        return None
    for i, a in enumerate(argv):
        if a == "--steamcmd" and i + 1 < len(argv):
            return argv[i + 1]
    env = os.environ.get("STEAMCMD")
    if env:
        return env
    if DEFAULT_STEAMCMD.is_file():
        return str(DEFAULT_STEAMCMD)
    found = shutil.which("steamcmd") or shutil.which("steamcmd.exe")
    if found:
        return found
    here = Path(__file__).resolve().parent
    for cand in (here / "steamcmd.exe", here.parent / "steamcmd.exe",
                 Path(r"C:\steamcmd\steamcmd.exe")):
        if cand.is_file():
            return str(cand)
    return None


def steamcmd_versions(steamcmd, pids):
    """steamcmd로 창작마당 항목을 임시 폴더에 받아 {pid: version} 반환."""
    versions = {}
    if not steamcmd or not pids:
        return versions
    with tempfile.TemporaryDirectory(prefix="workshop_versions_") as tmp:
        for i in range(0, len(pids), 10):
            chunk = pids[i:i + 10]
            cmd = [steamcmd, "+force_install_dir", tmp, "+login", "anonymous"]
            for pid in chunk:
                cmd += ["+workshop_download_item", APP_ID, pid]
            cmd += ["+quit"]
            print(f"steamcmd 다운로드 중... {i + len(chunk)}/{len(pids)}")
            try:
                subprocess.run(cmd, timeout=1800, check=False,
                               stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
            except Exception as e:
                print(f"steamcmd 실행 실패: {e}")
                break
            root = Path(tmp) / "steamapps" / "workshop" / "content" / APP_ID
            for pid in chunk:
                about = root / pid / "About" / "About.xml"
                if about.is_file():
                    _, ver = parse_about(about)
                    if ver:
                        versions[pid] = ver
    return versions



def resolve_one(mod, content_root, details, steamcmd_versions_map=None):
    if not mod["pid"]:
        mod["note"] = "PublishedFileId.txt 없음"
        return mod
    # 1) 로컬 창작마당 다운로드 폴더
    if content_root is not None:
        about = content_root / mod["pid"] / "About" / "About.xml"
        if about.is_file():
            _, ver = parse_about(about)
            if ver:
                mod["workshop"], mod["source"] = ver, "로컬 창작마당 폴더"
                return mod
    # 2) Steam API file_url zip
    d = details.get(mod["pid"])
    if not d or str(d.get("result")) != "1":
        mod["note"] = "창작마당 항목 없음/비공개"
        return mod
    url = (d.get("file_url") or "").strip()
    if url:
        try:
            ver = version_from_zip_url(url)
        except Exception as e:  # 다운로드/zip 오류는 항목별로 표시
            mod["note"] = f"다운로드 실패: {e}"
            return mod
        if ver:
            mod["workshop"], mod["source"] = ver, "Steam API zip"
        else:
            mod["note"] = "zip 안에 About.xml/modVersion 없음"
        return mod
    if steamcmd_versions_map and mod["pid"] in steamcmd_versions_map:
        mod["workshop"] = steamcmd_versions_map[mod["pid"]]
        mod["source"] = "steamcmd 다운로드"
        return mod
    mod["note"] = ("file_url 없음(SteamPipe) - steamcmd 설치 후 재실행하거나 "
                   "구독해 로컬 창작마당 폴더로 확인 필요")
    return mod


def norm(v):
    return v.strip().lstrip("vV") if v else None


def _display_width(text):
    return sum(2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1
               for ch in text)


def _char_width(ch):
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def truncate_display(text, width):
    """표시 폭 width칸을 넘으면 …를 붙여 자른다."""
    text = str(text or "")
    if _display_width(text) <= width:
        return text
    out, used = "", 0
    for ch in text:
        if used + _char_width(ch) > width - 1:
            break
        out += ch
        used += _char_width(ch)
    return out + "…"


def fixed_name(name, width=NAME_WIDTH):
    """이름을 표시 폭 width칸(기본 30) 고정폭으로 자르거나 공백으로 채운다."""
    text = truncate_display(name, width)
    return text + " " * (width - _display_width(text))


def wrap_display(text, width, indent="  "):
    """표시 폭 기준으로 width칸 안에 들어가게 접는다(긴 토큰은 중간에서 자름)."""
    if _display_width(text) <= width:
        return [text]
    lines, cur = [], ""
    for word in str(text).split(" "):
        while _display_width(word) > width - _display_width(indent):
            room = width - _display_width(cur) - (1 if cur else 0)
            if room <= 0:
                lines.append(cur)
                cur = indent
                continue
            piece = truncate_display(word, room + 1)[:-1]  # … 없이 room칸만
            cur = f"{cur} {piece}" if cur.strip() else f"{cur}{piece}"
            lines.append(cur)
            word = word[len(piece):]
            cur = indent
        cand = f"{cur} {word}" if cur and not cur.endswith(" ") else f"{cur}{word}"
        if _display_width(cand) <= width:
            cur = cand
        else:
            lines.append(cur.rstrip())
            cur = indent + word
    if cur.strip():
        lines.append(cur.rstrip())
    return lines


_SHORT_SOURCE = {
    "로컬 창작마당 폴더": "로컬",
    "Steam API zip": "API",
    "steamcmd 다운로드": "steamcmd",
}


def _short_source(source):
    return _SHORT_SOURCE.get(source or "", source or "")


def _short_note(note):
    note = str(note or "")
    for prefix, short in (
            ("PublishedFileId.txt 없음", "id 없음"),
            ("창작마당 항목 없음/비공개", "항목 없음/비공개"),
            ("zip 안에 About.xml/modVersion 없음", "zip에 modVersion 없음"),
            ("file_url 없음", "SteamPipe"),
            ("다운로드 실패", "다운로드 실패")):
        if note.startswith(prefix):
            return short
    return note


def version_diff(local, workshop):
    """로컬 - 창작마당 버전 차이. 자리별 부호 있는 값으로 표시한다.

    예: 로컬 3.3.0, 창작마당 3.2.9 -> +0.+1.-9 / 같으면 0 /
    한쪽이라도 없거나 숫자로 못 읽으면 확인불가.
    """
    def parts(v):
        v = norm(v)
        if not v or not re.fullmatch(r"\d+(?:\.\d+)*", v):
            return None
        return [int(p) for p in v.split(".")]

    local_parts, workshop_parts = parts(local), parts(workshop)
    if local_parts is None or workshop_parts is None:
        return "확인불가"
    size = max(len(local_parts), len(workshop_parts))
    local_parts += [0] * (size - len(local_parts))
    workshop_parts += [0] * (size - len(workshop_parts))
    diffs = [a - b for a, b in zip(local_parts, workshop_parts)]
    if not any(diffs):
        return "0"
    return ".".join(f"{d:+d}" for d in diffs)


def format_report(mods_root, mods, pids, diff, same, unknown, width):
    """창 가로 width칸에 맞춘 보고서 줄 목록.

    이름은 최대 30칸. 넓으면 id와 출처까지, 좁으면 출처를 빼고
    그래도 넘치면 이름 폭을 조금(최소 24칸까지) 줄여 한 줄로 맞춘다.
    버전 차이값은 각 줄 맨뒤에 둔다.
    """
    def suffix(m, kind, with_source):
        if kind == "diff":
            parts = [f"{m['local']} != {m['workshop']}"]
        else:
            parts = [str(m["local"])]
        parts.append(f"id={m['pid']}")
        if with_source and m["source"]:
            parts.append(f"[{_short_source(m['source'])}]")
        parts.append(version_diff(m["local"], m["workshop"]))
        return " ".join(parts)

    main_mods = [(m, "diff") for m in diff] + [(m, "same") for m in same]
    name_width, with_source = NAME_WIDTH, True
    for source_flag in (True, False):
        if not main_mods:
            break
        longest = max(_display_width(suffix(m, kind, source_flag))
                      for m, kind in main_mods)
        # "- " + 이름 + " " + 나머지 <= width
        fit_name = width - 3 - longest
        if fit_name >= NAME_WIDTH:
            name_width, with_source = NAME_WIDTH, source_flag
            break
        if not source_flag:
            with_source = False
            name_width = max(20, min(NAME_WIDTH, fit_name))

    lines = []
    lines += wrap_display(f"Mods: {mods_root}", width)
    lines += wrap_display(
        f"About 있는 모드 {len(mods)}개 / PublishedFileId {len(pids)}개"
        " / 맨뒤는 버전 차이(로컬-창작마당)", width)
    lines.append("")
    lines.append(f"[버전 같음] {len(same)}개")
    for m in same:
        lines += wrap_display(
            f"- {fixed_name(m['folder'], name_width)} "
            f"{suffix(m, 'same', with_source)}", width)
    lines.append("")
    lines.append(f"[확인 불가] {len(unknown)}개")
    for m in unknown:
        head = (f"- {fixed_name(m['folder'], name_width)} "
                f"로컬 {m['local'] or '-'} id={m['pid'] or '-'}")
        tail = version_diff(m["local"], m["workshop"])
        note = _short_note(m["note"])
        # 비고가 길면 차이값이 맨뒤에 남도록 비고만 줄여 한 줄로 맞춘다.
        room = width - _display_width(head) - _display_width(tail) - 2
        if note and room >= 4:
            note = truncate_display(note, room)
            line = f"{head} {note} {tail}"
        elif note:
            line = f"{head} {note} {tail}"
        else:
            line = f"{head} {tail}"
        lines += wrap_display(line, width)
    lines.append("")
    lines.append(f"[버전 다름] {len(diff)}개")
    for m in diff:
        lines += wrap_display(
            f"- {fixed_name(m['folder'], name_width)} "
            f"{suffix(m, 'diff', with_source)}", width)
    return lines


# ---- 업로드 (--upload-diff) ----
# 스테이징에서 제외할 개발 파일. 루트 폴더명/파일명 패턴 기준이며,
# .git 같은 VCS 폴더는 어느 깊이에 있어도 제외한다.
EXCLUDE_DIRS_ANYWHERE = {".git", ".github", ".vs", ".idea", "__pycache__",
                         "node_modules"}
EXCLUDE_ROOT_DIRS = {"tools", "docs", "doc", "backup", "backups", "bak"}
EXCLUDE_FILE_PATTERNS = (".gitignore", ".gitattributes", ".gitmodules",
                         ".DS_Store", "Thumbs.db", "Desktop.ini",
                         "*.pyc", "*.pyo", "*.sln", "*.csproj", "*.user",
                         "*.bat", "*.bat.txt", "*.ps1", "*.py",
                         "workshop_version_report.txt",
                         "workshop_version_report.csv",
                         "workshop_upload_log.txt")
EXCLUDE_DESCRIPTION = (
    "제외: .git/.github/.vs/.idea/__pycache__/node_modules (어느 깊이든), "
    "루트 tools/docs/doc/backup/backups/bak 폴더, "
    ".gitignore 등 VCS 파일, *.pyc/*.sln/*.csproj, 루트 스크립트(*.bat/*.ps1/*.py 등), "
    "이 스크립트의 보고서/로그")


def get_option(argv, name):
    for i, a in enumerate(argv):
        if a == name and i + 1 < len(argv):
            return argv[i + 1]
        if a.startswith(name + "="):
            return a.split("=", 1)[1]
    return None


def version_tuple(v):
    v = norm(v)
    if not v or not re.fullmatch(r"\d+(?:\.\d+)*", v):
        return None
    return tuple(int(p) for p in v.split("."))


def compare_versions(local, workshop):
    """1=로컬이 높음, -1=로컬이 낮음, 0=같음, None=숫자로 판단 불가."""
    a, b = version_tuple(local), version_tuple(workshop)
    if a is None or b is None:
        return None
    size = max(len(a), len(b))
    a += (0,) * (size - len(a))
    b += (0,) * (size - len(b))
    return (a > b) - (a < b)


def is_excluded(rel_path):
    """rel_path: 모드 폴더 기준 상대 Path. 스테이징 제외 여부."""
    parts = rel_path.parts
    if any(p in EXCLUDE_DIRS_ANYWHERE for p in parts[:-1]):
        return True
    name = parts[-1]
    if len(parts) == 1 and name in EXCLUDE_DIRS_ANYWHERE | EXCLUDE_ROOT_DIRS:
        return True
    # 스크립트/프로젝트 파일 패턴은 루트에서만 제외한다
    # (하위 폴더의 동명 파일은 모드 데이터일 수 있어 남긴다).
    if len(parts) == 1 and any(fnmatch.fnmatch(name, pat)
                               for pat in EXCLUDE_FILE_PATTERNS):
        return True
    if name in (".DS_Store", "Thumbs.db", "Desktop.ini") or \
            name.endswith((".pyc", ".pyo")):
        return True
    return False


def build_staging(mod_path, staging_root):
    """모드 폴더를 스테이징으로 하드링크(안 되면 복사). (파일수, 제외목록) 반환."""
    dest = staging_root / mod_path.name
    dest.mkdir(parents=True)
    count, excluded = 0, []
    for src in sorted(mod_path.rglob("*")):
        rel = src.relative_to(mod_path)
        if is_excluded(rel):
            if len(rel.parts) == 1:
                excluded.append(rel.as_posix() + ("/" if src.is_dir() else ""))
            continue
        target = dest / rel
        if src.is_dir():
            target.mkdir(parents=True, exist_ok=True)
        elif src.is_file():
            target.parent.mkdir(parents=True, exist_ok=True)
            try:
                os.link(src, target)  # 같은 드라이브면 하드링크
            except OSError:
                shutil.copy2(src, target)  # 다른 드라이브/권한 문제면 복사
            count += 1
    return dest, count, excluded


def vdf_escape(value):
    return str(value).replace("\\", "\\\\").replace('"', '\\"')


def write_vdf(path, mod, content_folder):
    preview = content_folder / "About" / "Preview.png"
    lines = ['"workshopitem"', "{"]
    lines.append(f'\t"appid"\t\t"{APP_ID}"')
    lines.append(f'\t"publishedfileid"\t\t"{mod["pid"]}"')
    # 끝 백슬래시가 따옴표를 이스케이프하지 않도록 제거한다.
    content = str(content_folder).rstrip("\\/")
    lines.append(f'\t"contentfolder"\t\t"{vdf_escape(content)}"')
    if preview.is_file():
        lines.append(f'\t"previewfile"\t\t"{vdf_escape(preview)}"')
    note = f'Update to v{norm(mod["local"])}'
    lines.append(f'\t"changenote"\t\t"{vdf_escape(note)}"')
    lines.append("}")
    text = "\n".join(lines) + "\n"
    path.write_text(text, encoding="utf-8")
    return text


def _rmtree(path):
    def on_error(func, p, _exc):
        try:
            os.chmod(p, stat.S_IWRITE)
            func(p)
        except OSError:
            pass
    shutil.rmtree(path, onerror=on_error)


def _vdf_unescape(value):
    return value.replace('\\"', '"').replace("\\\\", "\\")


def _accounts_from_config_vdf(text):
    """config.vdf의 Accounts 섹션 키(계정명)만 추출. 값은 읽지 않는다."""
    accounts = []
    for m in re.finditer(r'"Accounts"\s*\{', text):
        depth = 1
        expect_key = True
        pos = m.end()
        token_re = re.compile(r'"((?:\\.|[^"\\])*)"|([{}])')
        for tok in token_re.finditer(text, pos):
            if tok.group(2) == "{":
                depth += 1
                expect_key = False
            elif tok.group(2) == "}":
                depth -= 1
                if depth == 0:
                    break
                if depth == 1:
                    expect_key = True
            elif depth == 1 and expect_key:
                name = _vdf_unescape(tok.group(1)).strip()
                if name:
                    accounts.append(name)
                expect_key = False
    return accounts


def _accounts_from_loginusers_vdf(text):
    """loginusers.vdf에서 AccountName만 추출(MostRecent 우선)."""
    names = [_vdf_unescape(n).strip()
             for n in re.findall(r'"AccountName"\s+"((?:\\.|[^"\\])*)"', text)]
    recent = [_vdf_unescape(n).strip() for n in re.findall(
        r'"AccountName"\s+"((?:\\.|[^"\\])*)"'
        r'(?:(?!"AccountName").)*?"MostRecent"\s+"1"', text, re.S)]
    return recent + names


def cached_steam_users(steamcmd):
    """steamcmd 폴더의 캐시 설정에서 계정명 목록을 읽는다.

    비밀번호/토큰 값은 추출하지 않는다. 계정명만 돌려준다.
    Steam 클라이언트 캐시는 steamcmd 세션과 별개라 보지 않는다.
    """
    if not steamcmd:
        return []
    base = Path(steamcmd).resolve().parent
    found = []
    for rel, parser in ((Path("config") / "loginusers.vdf",
                         _accounts_from_loginusers_vdf),
                        (Path("config") / "config.vdf",
                         _accounts_from_config_vdf),
                        (Path("loginusers.vdf"),
                         _accounts_from_loginusers_vdf),
                        (Path("config.vdf"), _accounts_from_config_vdf)):
        path = base / rel
        try:
            if path.is_file():
                found += parser(path.read_text(encoding="utf-8",
                                               errors="replace"))
        except OSError:
            continue
    users, seen = [], set()
    for name in found:
        key = name.lower()
        if name and key != "anonymous" and key not in seen:
            seen.add(key)
            users.append(name)
    return users


_LOGIN_FAIL_MARKERS = (
    "login failure", "failed to login", "invalid password",
    "incorrect password", "account logon denied", "steam guard",
    "two-factor", "two factor", "password:", "enter the current code",
    "access denied", "cached credentials not found", "failed (",
)


def _login_output_ok(returncode, output):
    low = (output or "").lower()
    if any(marker in low for marker in _LOGIN_FAIL_MARKERS):
        return False
    if "logged in ok" in low or "waiting for user info...ok" in low:
        return True
    return returncode == 0


def _try_cached_login(steamcmd, user):
    """입력 없이 캐시 세션만으로 로그인되는지 확인. 비밀번호를 묻지 않는다."""
    try:
        proc = subprocess.run(
            [steamcmd, "+login", user, "+quit"],
            stdin=subprocess.DEVNULL, capture_output=True, text=True,
            errors="replace", timeout=300)
    except Exception:
        return False
    return _login_output_ok(proc.returncode,
                            (proc.stdout or "") + (proc.stderr or ""))


def _clear_cached_login(steamcmd, user):
    """거부된 캐시 로그인을 치운다. 캐시가 남아 있으면 steamcmd가
    비밀번호를 묻지 않고 Access Denied로 그냥 종료해 버린다.
    +logout만으로는 거부된 캐시가 지워지지 않아(2026-12-30 실측),
    토큰이 든 config.vdf/loginusers.vdf를 백업 이름으로 옮겨 둔다.
    로그인에 성공하면 steamcmd가 새 파일을 만든다."""
    try:
        subprocess.run(
            [steamcmd, "+login", user, "+logout", "+quit"],
            stdin=subprocess.DEVNULL, capture_output=True, text=True,
            errors="replace", timeout=300)
    except Exception:
        pass
    base = Path(steamcmd).resolve().parent
    stamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    for rel in (Path("config") / "config.vdf",
                Path("config") / "loginusers.vdf",
                Path("config.vdf"), Path("loginusers.vdf")):
        path = base / rel
        if not path.is_file():
            continue
        backup = path.with_name(path.name + f".bak-{stamp}")
        try:
            path.rename(backup)
            print(f"거부된 로그인 캐시 백업: {backup}")
        except OSError as e:
            print(f"로그인 캐시를 치우지 못했습니다: {path} ({e})")


def _interactive_login(steamcmd, user):
    """대화형 로그인. 비밀번호/Guard는 steamcmd가 직접 묻고 캐시를 만든다."""
    print("캐시 로그인이 거부돼 캐시를 지우고 비밀번호 입력을 띄웁니다.")
    _clear_cached_login(steamcmd, user)
    print(f"steamcmd 로그인 중: {user}"
          " (별도 창이 아니라 이 창에 password: 가 뜹니다)")
    try:
        proc = subprocess.run([steamcmd, "+login", user, "+quit"])
    except Exception as e:
        print(f"steamcmd 실행 실패: {e}")
        return False
    if proc.returncode != 0:
        return False
    # 캐시가 생겼는지 입력 없이 다시 확인한다.
    return _try_cached_login(steamcmd, user)


def steamcmd_login(steamcmd, argv):
    """캐시 세션 우선 로그인. 성공한 계정명 또는 None 반환.

    --steam-user가 있으면 그 계정만 쓴다. 없으면 캐시된 계정명을
    자동으로 읽어 묻지 않고, 캐시가 없거나 만료됐을 때만 계정명을
    한 번 입력받는다.
    """
    forced = get_option(argv, "--steam-user")
    cached = [] if forced else cached_steam_users(steamcmd)
    candidates = [forced] if forced else cached
    for user in candidates:
        print(f"steamcmd 캐시 로그인 시도: {user}")
        if _try_cached_login(steamcmd, user):
            print(f"캐시 세션으로 로그인됨: {user}")
            return user
    if candidates:
        print("캐시 세션이 없거나 만료됐습니다. 대화형 로그인으로 갱신합니다.")
        user = candidates[0]
        if _interactive_login(steamcmd, user):
            return user
        if forced:
            print("steamcmd 로그인 실패. 업로드를 시작하지 않았습니다.")
            return None
        print("그 계정으로 로그인하지 못했습니다.")
    else:
        print("steamcmd 캐시 계정을 찾지 못했습니다."
              " 한 번만 로그인하면 다음부터 캐시를 씁니다.")
    user = input("Steam 계정명: ").strip()
    if not user:
        print("계정명이 없어 취소했습니다.")
        return None
    if _try_cached_login(steamcmd, user):
        print(f"캐시 세션으로 로그인됨: {user}")
        return user
    if _interactive_login(steamcmd, user):
        return user
    print("steamcmd 로그인 실패. 업로드를 시작하지 않았습니다.")
    return None


def upload_diff(mods_root, diff, same, unknown, argv):
    """버전 차이나는 항목만 업로드. 종료 코드 반환."""
    allow_downgrade = "--allow-downgrade" in argv
    dry_run = "--dry-run" in argv
    targets, downgrades, unjudgeable = [], [], []
    for m in diff:
        cmp = compare_versions(m["local"], m["workshop"])
        if cmp is None:
            unjudgeable.append(m)
        elif cmp < 0 and not allow_downgrade:
            downgrades.append(m)
        else:
            targets.append(m)
    no_id = [m for m in unknown if not m["pid"]]
    unknown_rest = [m for m in unknown if m["pid"]]

    print()
    print("=" * 60)
    print("[업로드 미리보기] 버전 차이나는 것만 올립니다. 없는 건 안 올립니다.")
    print(f"대상 {len(targets)}개:")
    for m in targets:
        print(f"- {m['folder']}  창작마당 {m['workshop']} -> 로컬 {m['local']}"
              f"  id={m['pid']}")
    print(f"제외: 버전 같음 {len(same)}개 / PublishedFileId 없음 {len(no_id)}개"
          f" / 창작마당 버전 확인 불가 {len(unknown_rest)}개"
          f" / 로컬이 낮음(다운그레이드) {len(downgrades)}개"
          f" / 숫자 버전이 아니어서 판단 불가 {len(unjudgeable)}개")
    for m in downgrades:
        print(f"  다운그레이드 제외: {m['folder']}"
              f"  창작마당 {m['workshop']} -> 로컬 {m['local']}  id={m['pid']}")
    for m in unjudgeable:
        print(f"  판단 불가 제외: {m['folder']}"
              f"  창작마당 {m['workshop']} -> 로컬 {m['local']}  id={m['pid']}")
    print(EXCLUDE_DESCRIPTION)
    print("제목/설명/태그는 넣지 않아 기존 창작마당 설명을 덮어쓰지 않습니다.")
    print("주의: 업로드하면 창작마당 파일이 스테이징 내용으로 교체됩니다."
          " 제외된 파일은 창작마당 항목에서도 빠집니다.")
    if not targets:
        print("올릴 대상이 없습니다.")
        return 0
    if not dry_run:
        answer = input(f"위 {len(targets)}개를 업로드하려면 YES 입력: ").strip()
        if answer != "YES":
            print("취소했습니다. 업로드하지 않았습니다.")
            return 0

    steamcmd = find_steamcmd(argv)
    if not dry_run and not steamcmd:
        print("steamcmd.exe를 찾지 못했습니다. --steamcmd 경로로 지정하세요.")
        return 2

    # 스테이징은 Mods 폴더 밖, 같은 드라이브에 만들어 하드링크를 쓴다.
    staging_root = None
    for base in (mods_root.parent, None):
        try:
            staging_root = Path(tempfile.mkdtemp(
                prefix=".workshop_upload_staging_", dir=base))
            break
        except OSError:
            continue
    if staging_root is None:
        print("스테이징 임시 폴더를 만들지 못했습니다.")
        return 2

    results = []  # (mod, 성공여부 또는 None=dry-run, 메시지)
    try:
        prepared = []
        for m in targets:
            try:
                content, count, excluded = build_staging(m["path"], staging_root)
                vdf_path = staging_root / f"{m['folder']}.vdf"
                vdf_text = write_vdf(vdf_path, m, content)
                prepared.append((m, vdf_path))
                print(f"스테이징: {m['folder']} 파일 {count}개"
                      + (f", 제외 {', '.join(excluded)}" if excluded else ""))
                if dry_run:
                    print(vdf_text)
            except OSError as e:
                results.append((m, False, f"스테이징 실패: {e}"))
                print(f"[실패] {m['folder']}: 스테이징 실패: {e}")

        if dry_run:
            for m, _ in prepared:
                results.append((m, None, "dry-run: VDF 생성까지만 확인"))
            forced = get_option(argv, "--steam-user")
            cached = cached_steam_users(steamcmd) if steamcmd else []
            if forced:
                print(f"dry-run 로그인 예정: --steam-user 지정 계정 {forced}"
                      " (캐시 우선 시도)")
            elif cached:
                print(f"dry-run 로그인 예정: 캐시 계정 {cached[0]}"
                      " (계정명 묻지 않음)")
            else:
                print("dry-run 로그인 예정: 캐시 계정 없음"
                      " (실행 시 계정명을 한 번만 입력)")
            print("dry-run이라 로그인/업로드는 하지 않았습니다.")
        elif prepared:
            # 캐시 세션 우선. 계정명은 캐시에서 자동으로 읽고,
            # 없을 때만 한 번 입력받는다. 비밀번호는 steamcmd가 직접 묻는다.
            user = steamcmd_login(steamcmd, argv)
            if not user:
                for m, _ in prepared:
                    results.append((m, False, "로그인 실패로 미실행"))
            else:
                for m, vdf_path in prepared:
                    print(f"업로드 중: {m['folder']} (id={m['pid']}) ...")
                    try:
                        proc = subprocess.run(
                            [steamcmd, "+login", user,
                             "+workshop_build_item", str(vdf_path), "+quit"],
                            capture_output=True, text=True,
                            errors="replace", timeout=3600)
                        out = (proc.stdout or "") + (proc.stderr or "")
                    except Exception as e:
                        results.append((m, False, f"steamcmd 실행 실패: {e}"))
                        print(f"[실패] {m['folder']}: {e}")
                        continue
                    ok = ("success" in out.lower()
                          and "error" not in out.lower())
                    tail = "\n".join(out.strip().splitlines()[-5:])
                    results.append((m, ok, tail))
                    print(f"[{'성공' if ok else '실패'}] {m['folder']}"
                          f"  창작마당 {m['workshop']} -> 로컬 {m['local']}")
                    if not ok:
                        print(tail)
    finally:
        _rmtree(staging_root)

    succeeded = [r for r in results if r[1] is True]
    failed = [r for r in results if r[1] is False]
    skipped = [r for r in results if r[1] is None]
    print()
    print(f"[업로드 결과] 성공 {len(succeeded)}개 / 실패 {len(failed)}개"
          + (f" / dry-run {len(skipped)}개" if skipped else ""))
    for m, ok, _msg in results:
        label = "성공" if ok else ("dry-run" if ok is None else "실패")
        print(f"- [{label}] {m['folder']}"
              f"  창작마당 {m['workshop']} -> 로컬 {m['local']}  id={m['pid']}")

    log_path = Path(__file__).resolve().parent / "workshop_upload_log.txt"
    try:
        stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
        with log_path.open("a", encoding="utf-8") as f:
            f.write(f"\n[{stamp}] upload-diff"
                    f"{' (dry-run)' if dry_run else ''}"
                    f" 성공 {len(succeeded)} / 실패 {len(failed)}"
                    f" / dry-run {len(skipped)}\n")
            for m, ok, msg in results:
                label = "성공" if ok else ("dry-run" if ok is None else "실패")
                f.write(f"- [{label}] {m['folder']}"
                        f"  {m['workshop']} -> {m['local']}  id={m['pid']}\n")
                if ok is False and msg:
                    f.write("  " + msg.replace("\n", "\n  ") + "\n")
        print(f"로그: {log_path}")
    except OSError as e:
        print(f"로그 저장 실패: {e}")
    return 1 if failed else 0


def main():
    mods_root = find_mods_root(sys.argv)
    if not mods_root.is_dir():
        print(f"Mods 폴더를 찾을 수 없습니다: {mods_root}")
        return 2
    mods = scan_local(mods_root)
    content_root = workshop_content_root(mods_root)
    pids = [m["pid"] for m in mods if m["pid"]]
    details = {}
    # 로컬 폴더로 해결 안 되는 것만 API 조회
    need_api = [m["pid"] for m in mods if m["pid"] and not (
        content_root and (content_root / m["pid"] / "About" / "About.xml").is_file())]
    if need_api:
        try:
            details = fetch_details(need_api)
        except Exception as e:
            print(f"Steam API 조회 실패(로컬 폴더 결과만 표시): {e}")
    # file_url 없는 항목은 steamcmd로 받아 본다
    steamcmd_map = {}
    no_url = [m["pid"] for m in mods if m["pid"] and m["pid"] in need_api
              and str(details.get(m["pid"], {}).get("result")) == "1"
              and not (details.get(m["pid"], {}).get("file_url") or "").strip()]
    steamcmd = find_steamcmd(sys.argv)
    if no_url and steamcmd:
        steamcmd_map = steamcmd_versions(steamcmd, no_url)
    elif no_url:
        print(f"file_url 없는 항목 {len(no_url)}개: steamcmd.exe를 찾지 못해 "
              "그 항목들은 확인 불가로 표시됩니다.")
    with ThreadPoolExecutor(max_workers=8) as ex:
        mods = list(ex.map(
            lambda m: resolve_one(m, content_root, details, steamcmd_map), mods))

    diff, same, unknown = [], [], []
    for m in mods:
        if m["workshop"] and m["local"]:
            (same if norm(m["workshop"]) == norm(m["local"]) else diff).append(m)
        else:
            unknown.append(m)

    width = terminal_width(sys.argv)
    lines = format_report(mods_root, mods, pids, diff, same, unknown, width)
    report = "\n".join(lines)
    print(report)
    out = Path(__file__).resolve().parent / "workshop_version_report.txt"
    try:
        out.write_text(report + "\n", encoding="utf-8")
        csv_out = out.with_suffix(".csv")
        with csv_out.open("w", newline="", encoding="utf-8-sig") as f:
            w = csv.writer(f)
            w.writerow(["folder", "name", "local_version", "workshop_version",
                        "published_file_id", "source", "note", "version_diff"])
            for m in mods:
                w.writerow([m["folder"], m["name"], m["local"], m["workshop"],
                            m["pid"], m["source"], m["note"],
                            version_diff(m["local"], m["workshop"])])
        print()
        for line in wrap_display(f"저장: {out} / {csv_out}", width):
            print(line)
    except OSError as e:
        print(f"\n보고서 저장 실패: {e}")
    if "--upload-diff" in sys.argv:
        return upload_diff(mods_root, diff, same, unknown, sys.argv)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
