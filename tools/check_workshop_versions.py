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
  Mods폴더를 생략하면 스크립트 위치 기준 상대경로(. / .. / ../..) 순으로 찾는다.
  결과는 화면 출력 + 스크립트 옆 workshop_version_report.txt 에 저장.
  화면 표시는 콘솔 창 가로 칸수에 맞춘다(못 읽으면 80칸, --width로 강제 가능).
  이름은 최대 30칸이고, 좁으면 출처 표기를 빼거나 이름 폭을 조금 줄여
  한 줄이 창 너비를 넘지 않게 한다. 전체 이름/id/출처는 CSV에 그대로 남는다.
표준 라이브러리만 사용. 수정/업로드는 하지 않는다.
"""
import csv
import io
import json
import os
import re
import shutil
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
SCRIPT_DIR = Path(__file__).resolve().parent
# tools\check_workshop_versions.py -> ..\.. is the Mods folder.
DEFAULT_MODS = (SCRIPT_DIR / ".." / "..").resolve()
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
        elif a in ("--steamcmd", "--width"):
            skip_next = True
        elif not a.startswith("--"):
            positional.append(a)
    if positional:
        return Path(positional[0])
    here = SCRIPT_DIR
    for cand in (here, here.parent, here.parent.parent):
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
        mods.append({"folder": folder.name, "name": name or folder.name,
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
    found = shutil.which("steamcmd") or shutil.which("steamcmd.exe")
    if found:
        return found
    # Relative to this script: check every ancestor folder for
    # steamcmd.exe or steamcmd\steamcmd.exe (this finds e.g.
    # <drive>\steamcmd\steamcmd.exe without hardcoding a drive).
    for ancestor in (SCRIPT_DIR, *SCRIPT_DIR.parents):
        for cand in (ancestor / "steamcmd.exe",
                     ancestor / "steamcmd" / "steamcmd.exe"):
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
            for m in same + unknown + diff:
                w.writerow([m["folder"], m["name"], m["local"], m["workshop"],
                            m["pid"], m["source"], m["note"],
                            version_diff(m["local"], m["workshop"])])
        print()
        for line in wrap_display(f"저장: {out} / {csv_out}", width):
            print(line)
    except OSError as e:
        print(f"\n보고서 저장 실패: {e}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
