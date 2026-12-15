#!/usr/bin/env python3
"""VendiDesk: remove the CrossDesk name from everything a Windows user sees.

VendiDesk is a modified version of CrossDesk (GPL-3.0-only). This step
(2026-12-15, owner's request "nowhere should people see CrossDesk") goes
further than rebrand.py and renames, for the Windows app and installer:

  * program files      CrossDesk.exe -> VendiDesk.exe, crossdesk_*.exe/.dll ->
                       vendidesk_*.exe/.dll (build output names via
                       set_basename; the build's target names are unchanged)
  * Windows service    CrossDeskService / "CrossDesk Service" -> VendiDesk...
  * install folder, Apps & features entry, registry key (HKLM\\Software\\VendiDesk)
  * data folders and scheduled-task names (they come from the app name)
  * file properties, pop-up titles, lock-screen label and other on-screen text

Kept on purpose: the licence files and copyright notices (GPL/LGPL require
them; they are shown under About > licences), the `crossdesk` code namespace
and other names that never reach the screen (window classes, pipe names,
the embedded "CrossDesk Message Spacing" font), and macOS/Linux/mobile code,
which VendiDesk does not ship.

Run from the repository root after rebrand.py: python3 vendidesk/rename_identity.py
Running it twice changes nothing the second time.
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "apps/desktop"

# Program files: (old, new). Longest first so no name is replaced inside another.
FILES = [
    ("RuntimeBroker_crossdesk.exe", "RuntimeBroker_vendidesk.exe"),
    ("crossdesk_privacy_cursor_helper.exe", "vendidesk_privacy_cursor_helper.exe"),
    ("crossdesk_session_helper.exe", "vendidesk_session_helper.exe"),
    ("crossdesk_privacy_window.dll", "vendidesk_privacy_window.dll"),
    ("crossdesk_updater.exe", "vendidesk_updater.exe"),
    ("crossdesk_service.exe", "vendidesk_service.exe"),
    ("crossdesk_unlock.dll", "vendidesk_unlock.dll"),
    ("CrossDesk.exe", "VendiDesk.exe"),
    ("crossdesk.exe", "vendidesk.exe"),
]
# Build targets whose output file gets the new name.
BASENAMES = {
    "crossdesk": "vendidesk",
    "crossdesk_service": "vendidesk_service",
    "crossdesk_session_helper": "vendidesk_session_helper",
    "crossdesk_privacy_window": "vendidesk_privacy_window",
    "crossdesk_privacy_cursor_helper": "vendidesk_privacy_cursor_helper",
    "crossdesk_updater": "vendidesk_updater",
    "crossdesk_unlock": "vendidesk_unlock",
}

SKIP_DIRS = ("platform/macos", "platform/linux", "platform/android", "platform/ios")
SRC_EXT = {".cpp", ".h", ".hpp", ".cc"}

def text_files():
    out = []
    for p in (APP / "src").rglob("*"):
        rel = p.relative_to(APP / "src").as_posix()
        if p.suffix in SRC_EXT and not rel.startswith(SKIP_DIRS):
            out.append(p)
    out += sorted((APP / "resources/windows").glob("*.rc"))
    out += [APP / "resources/windows/version_info.rcinc"]
    out += sorted((APP / "scripts/windows").glob("*"))
    out += [APP / "tests/windows_manifest_resource_test.cpp",
            APP / "tests/windows_autostart_task_test.py"]
    return [p for p in out if p.is_file() and p.suffix not in {".ico", ".png", ".zip", ".dll"}]

STRING = re.compile(r'(L?)"((?:[^"\\\n]|\\.)*)"')
# The bare product word inside a string, not part of an internal identifier
# such as CrossDeskService pipes, CrossDesk.RuntimeDaemon window classes, or
# the embedded font "CrossDesk Message Spacing".
WORD = re.compile(r'(?<![A-Za-z0-9_.\\/-])CrossDesk(?![A-Za-z0-9_.\\-]| Message Spacing)')

def in_strings(text, fn):
    return STRING.sub(lambda m: m.group(1) + '"' + fn(m.group(2)) + '"', text)

def localization(text):
    # Entries look like {"key", {"zh", "en", ...}}: keys are lookup ids used in
    # code, so only the translated texts after the key are changed.
    def line(l):
        m = re.match(r'(\s*\{"(?:[^"\\]|\\.)*",)(.*)$', l)
        if not m:
            return l
        rest = m.group(2)
        for old, new in FILES:
            rest = rest.replace(old, new)
        return m.group(1) + in_strings(rest, lambda s: WORD.sub("VendiDesk", s))
    return "\n".join(line(l) for l in text.split("\n"))

def code(text):
    for old, new in FILES:
        text = text.replace(old, new)
    text = text.replace('L"CrossDeskService"', 'L"VendiDeskService"')
    text = text.replace('"Repair-CrossDesk-Service.cmd"', '"Repair-VendiDesk-Service.cmd"')
    text = text.replace('"Global\\\\CrossDeskUnattendedStop-"', '"Global\\\\VendiDeskUnattendedStop-"')
    # Never touch a copyright notice.
    return in_strings(text, lambda s: s if "opyright" in s else WORD.sub("VendiDesk", s))

def nsis(text):
    for old, new in FILES:
        text = text.replace(old, new)
    pairs = [
        ('!define PRODUCT_NAME "CrossDesk"', '!define PRODUCT_NAME "VendiDesk"'),
        ('!define APP_NAME "CrossDesk"', '!define APP_NAME "VendiDesk"'),
        ('!define UNINSTALL_REG_KEY "CrossDesk"', '!define UNINSTALL_REG_KEY "VendiDesk"'),
        ('!define PRODUCT_SERVICE_NAME "CrossDeskService"', '!define PRODUCT_SERVICE_NAME "VendiDeskService"'),
        ('!define REPAIR_FILENAME "Repair-CrossDesk-Service.cmd"', '!define REPAIR_FILENAME "Repair-VendiDesk-Service.cmd"'),
        ('"$PROGRAMFILES64\\CrossDesk"', '"$PROGRAMFILES64\\VendiDesk"'),
        ('"$PROGRAMFILES\\CrossDesk"', '"$PROGRAMFILES\\VendiDesk"'),
        ('"Software\\CrossDesk\\', '"Software\\VendiDesk\\'),
        ('HKLM\\SOFTWARE\\CrossDesk\\', 'HKLM\\SOFTWARE\\VendiDesk\\'),
        ('WriteRegStr HKLM "${UNLOCK_PROVIDER}" "" "CrossDesk"', 'WriteRegStr HKLM "${UNLOCK_PROVIDER}" "" "VendiDesk"'),
        ('remaining CrossDesk Autostart tasks', 'remaining VendiDesk Autostart tasks'),
        ('OutFile "crossdesk-win-', 'OutFile "VendiDesk-win-'),
        ('"OriginalFilename" "crossdesk-win-', '"OriginalFilename" "VendiDesk-win-'),
        ('"Copyright (C) CrossDesk contributors. Modified by VendiDesk."',
         '"GPL-3.0 licensed. Copyright notices: About > licences."'),
    ]
    for old, new in pairs:
        text = text.replace(old, new)
    return text

def main():
    changed = []
    for p in text_files():
        old = p.read_text(encoding="utf-8")
        if p.name == "localization_data.h":
            new = localization(old)
        elif p.suffix == ".nsi":
            new = nsis(old)
        elif p.suffix in {".ps1", ".in", ".py"}:
            new = old
            for a, b in FILES:
                new = new.replace(a, b)
            new = new.replace("Repair-CrossDesk-Service", "Repair-VendiDesk-Service") if p.suffix == ".in" else new
            new = new.replace('"crossdesk-win-$Arch-portable-', '"VendiDesk-win-$Arch-portable-')
        elif p.suffix == ".rcinc":
            new = code(old.replace(
                '"Copyright (C) CrossDesk contributors. Modified by VendiDesk.\\0"',
                '"GPL-3.0 licensed. Copyright notices: About > licences.\\0"'))
        else:
            new = code(old)
        # Registry keys in C++ (the installer writes the same ones).
        new = new.replace('Software\\\\CrossDesk', 'Software\\\\VendiDesk').replace('SOFTWARE\\\\CrossDesk', 'SOFTWARE\\\\VendiDesk')
        new = new.replace('Uninstall\\\\CrossDesk"', 'Uninstall\\\\VendiDesk"')
        if new != old:
            p.write_text(new, encoding="utf-8")
            changed.append(p.relative_to(ROOT).as_posix())

    targets = ROOT / "apps/desktop/xmake/targets.lua"
    t = targets.read_text(encoding="utf-8")
    for target, base in BASENAMES.items():
        pat = re.compile(r'(\n(\s*)target\("' + re.escape(target) + r'"\)\n)(?!\s*set_basename)')
        t, n = pat.subn(lambda m: m.group(1) + m.group(2) + '    set_basename("' + base + '")  -- VendiDesk\n', t)
        if n > 1:
            sys.exit(f"target {target} found {n} times")
        if n == 0 and f'set_basename("{base}")' not in t:
            sys.exit(f"target {target} not found in targets.lua")
    if t != targets.read_text(encoding="utf-8"):
        targets.write_text(t, encoding="utf-8")
        changed.append(targets.relative_to(ROOT).as_posix())

    print(f"{len(changed)} files changed")
    for c in changed:
        print("  " + c)

if __name__ == "__main__":
    main()
