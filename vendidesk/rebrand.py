#!/usr/bin/env python3
"""VendiDesk branding for the app - the one place it is defined.

VendiDesk is a modified version of CrossDesk (GPL-3.0-only).
Run again after taking changes from upstream:

    python3 vendidesk/rebrand.py

It re-applies the brand and stops with an error if an upstream line it expects
has changed, so nothing is silently left un-branded.

Scope of this step ("light rebrand", desktop app, Windows first):
  * built-in server address, update check, web links, sponsor panel
  * the product name people see on screen and in the Windows installer
  * icons (same file names, new pictures)

Program file names, the Windows service, data folders and registry keys are
renamed by the next step, vendidesk/rename_identity.py (run it after this one).
Still not changed: the `crossdesk` code namespace, protocol labels, the
"CrossDesk Message Spacing" font, and the Android / iOS / HarmonyOS apps.
"""
from pathlib import Path
import json
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
HERE = Path(__file__).resolve().parent

# ---- brand values -----------------------------------------------------------
NAME = "VendiDesk"
UPSTREAM = "CrossDesk"
SERVER_HOST = "vendidesk.tech360.com.fj"  # built-in server address
# The built-in port (443) and English default were set by hand on 2026-12-15
# (config_center.h/.cpp, runtime_state.h, controller_session.h); see CHANGES.md.
PROJECT_URL = "https://github.com/DIV35H/crossdesk"
ISSUES_URL = PROJECT_URL + "/issues"
# -----------------------------------------------------------------------------

D = "apps/desktop/src/"
UI = D + "gui/ui/"
NSI = "apps/desktop/scripts/windows/nsis_script.nsi"

# (file, old text, new text, how many times old must appear upstream)
EDITS = [
    # --- built-in server: never the original developer's cloud ---------------
    (D + "config_center/config_center.h", 'signal_server_host_default_ = "api.crossdesk.cn";', f'signal_server_host_default_ = "{SERVER_HOST}";', 1),
    (D + "gui/runtime/runtime_state.h", 'signal_server_ip_[256] = "api.crossdesk.cn";', f'signal_server_ip_[256] = "{SERVER_HOST}";', 1),
    ("libs/controller/include/controller_session.h", 'std::string host = "api.crossdesk.cn", log_directory;', f'std::string host = "{SERVER_HOST}", log_directory;', 1),
    # --- update check: switched off (it asked version.crossdesk.cn and would
    #     offer official CrossDesk builds to VendiDesk users) ------------------
    (D + "version_checker/version_checker.h", 'kUpdateServerHost[] = "version.crossdesk.cn";', 'kUpdateServerHost[] = "";  // VendiDesk: empty = update check disabled', 1),
    (D + "version_checker/version_checker.cpp",
     "UpdateCheckResult CheckUpdateViaProxy(const HttpProxyRoute& proxy) {\n",
     "UpdateCheckResult CheckUpdateViaProxy(const HttpProxyRoute& proxy) {\n"
     "  if (kUpdateServerHost[0] == '\\0') return UpdateCheckError::Failed;  // VendiDesk: disabled\n", 1),
    (D + "version_checker/version_checker.cpp",
     "UpdateCheckResult CheckUpdate() {\n",
     "UpdateCheckResult CheckUpdate() {\n"
     "  if (kUpdateServerHost[0] == '\\0') return UpdateCheckError::Failed;  // VendiDesk: disabled\n", 1),
    # --- web links -----------------------------------------------------------
    (D + "gui/application/gui_application.cpp", ': "https://crossdesk.cn");', f': "{PROJECT_URL}");', 1),
    (D + "gui/application/gui_application.cpp", 'OpenUrl("https://crossdesk.cn");', f'OpenUrl("{PROJECT_URL}");', 1),
    (D + "gui/application/gui_application.cpp", '"https://github.com/kunkundi/crossdesk/issues/new/choose"', f'"{ISSUES_URL}"', 1),
    (D + "gui/application/gui_application.cpp", 'OpenUrl("https://afdian.com/a/kunkundi");', "// VendiDesk: sponsor link removed (afdian.com)", 1),
    (D + "gui/application/gui_application.cpp", 'OpenUrl("https://github.com/sponsors/kunkundi");', "// VendiDesk: sponsor link removed (github.com)", 1),
    (D + "gui/application/gui_application.cpp", 'OpenUrl("https://ko-fi.com/kunkundi");', "// VendiDesk: sponsor link removed (ko-fi.com)", 1),
    (UI + "about_panel.slint", 'root.open-link("https://crossdesk.cn");', f'root.open-link("{PROJECT_URL}");', 1),
    (UI + "main_window.slint", 'UiStrings.access-website + "https://crossdesk.cn";', f'UiStrings.access-website + "{PROJECT_URL}";', 1),
    # --- product name typed directly into screens ----------------------------
    (UI + "clipboard_file_notification.slint", f'title: "{UPSTREAM}";', f'title: "{NAME}";', 1),
    (UI + "file_transfer_notification.slint", f'title: "{UPSTREAM}";', f'title: "{NAME}";', 1),
    (UI + "feedback_panel.slint", f'"Save {UPSTREAM} and MiniRTC logs', f'"Save {NAME} and MiniRTC logs', 1),
    (UI + "stream_window.slint", f'session-title: "{UPSTREAM}";', f'session-title: "{NAME}";', 1),
    (UI + "main_window.slint", f'"Install {UPSTREAM} Service"', f'"Install {NAME} Service"', 1),
    (UI + "main_window.slint", f'"Repair {UPSTREAM} Service"', f'"Repair {NAME} Service"', 1),
    (UI + "main_window.slint", f'? "{UPSTREAM} " + GalleryStrings.texts[54] : "{UPSTREAM}";', f'? "{NAME} " + GalleryStrings.texts[54] : "{NAME}";', 1),
    (UI + "main_window.slint", f'header-status: "{UPSTREAM} " + root.current-version;', f'header-status: "{NAME} " + root.current-version;', 1),
    (UI + "main_window.slint", f'text: "{UPSTREAM}"; font-size: 16px; font-weight: 600;', f'text: "{NAME}"; font-size: 16px; font-weight: 600;', 1),
    # --- Windows program details (right-click > Properties > Details) --------
    ("apps/desktop/resources/windows/version_info.rcinc", f'VALUE "CompanyName", "{UPSTREAM}\\0"', f'VALUE "CompanyName", "{NAME}\\0"', 1),
    ("apps/desktop/resources/windows/version_info.rcinc", f'VALUE "ProductName", "{UPSTREAM}\\0"', f'VALUE "ProductName", "{NAME}\\0"', 1),
    ("apps/desktop/resources/windows/version_info.rcinc", f'"Copyright (C) {UPSTREAM} contributors\\0"',
     f'"Copyright (C) {UPSTREAM} contributors. Modified by {NAME}.\\0"', 1),
    # --- Windows installer: what the person installing sees ------------------
    (NSI, f'!define PRODUCT_NAME "{UPSTREAM}"\n',
     f'!define PRODUCT_NAME "{UPSTREAM}"\n; VendiDesk: name shown to people. PRODUCT_NAME above stays, because registry\n'
     f'; keys shared with the program are built from it.\n!define BRAND_NAME "{NAME}"\n', 1),
    (NSI, f'!define PRODUCT_PUBLISHER "{UPSTREAM}"', f'!define PRODUCT_PUBLISHER "{NAME}"', 1),
    (NSI, '!define PRODUCT_WEB_SITE "https://www.crossdesk.cn/"', f'!define PRODUCT_WEB_SITE "{PROJECT_URL}"', 1),
    (NSI, '"Run ${PRODUCT_NAME}"', '"Run ${BRAND_NAME}"', 1),
    (NSI, 'Name "${PRODUCT_NAME} ${PRODUCT_VERSION}"', 'Name "${BRAND_NAME} ${PRODUCT_VERSION}"', 1),
    (NSI, f'"CompanyName" "{UPSTREAM}"', f'"CompanyName" "{NAME}"', 1),
    (NSI, f'"FileDescription" "{UPSTREAM} Installer"', f'"FileDescription" "{NAME} Installer"', 1),
    (NSI, f'"LegalCopyright" "Copyright (C) {UPSTREAM} contributors"', f'"LegalCopyright" "Copyright (C) {UPSTREAM} contributors. Modified by {NAME}."', 1),
    (NSI, '"ProductName" "${PRODUCT_NAME}"', '"ProductName" "${BRAND_NAME}"', 1),
    (NSI, '"DisplayName" "${PRODUCT_NAME}"', '"DisplayName" "${BRAND_NAME}"', 1),
    (NSI, '"$DESKTOP\\${PRODUCT_NAME}.lnk"', '"$DESKTOP\\${BRAND_NAME}.lnk"', 2),
    (NSI, '"$SMPROGRAMS\\${PRODUCT_NAME}.lnk"', '"$SMPROGRAMS\\${BRAND_NAME}.lnk"', 2),
]

SPONSOR_FILE = UI + "sponsor_strip.slint"


def apply_edits(problems):
    for rel, old, new, count in EDITS:
        path = ROOT / rel
        text = path.read_text(encoding="utf-8-sig" if rel.endswith(".nsi") else "utf-8")
        bom = rel.endswith(".nsi")
        found = text.count(old)
        if found == count and new not in text:
            path.write_text(text.replace(old, new), encoding="utf-8-sig" if bom else "utf-8")
            print(f"branded   {rel}: {old[:60]!r}")
        elif new in text:
            print(f"already   {rel}: {old[:60]!r}")
        else:
            problems.append(f"{rel}: expected {count}x {old[:70]!r}, found {found}")


def empty_sponsors(problems):
    """The sponsor strip hides itself when the list is empty."""
    path = ROOT / SPONSOR_FILE
    text = path.read_text(encoding="utf-8")
    start = text.find("    in-out property <[Sponsor]> special: [")
    end = text.find("    ];\n", start)
    if "special: [];" in text:
        print(f"already   {SPONSOR_FILE}: sponsor list empty")
    elif start < 0 or end < 0:
        problems.append(f"{SPONSOR_FILE}: sponsor list not found")
    else:
        path.write_text(text[:start] + "    in-out property <[Sponsor]> special: [];  // VendiDesk: no sponsors\n" + text[end + 7:], encoding="utf-8")
        print(f"branded   {SPONSOR_FILE}: sponsor list emptied")


def catalog(problems):
    """All on-screen text comes from localization/catalog.json. Only the
    translated values change; the keys are looked up by the program."""
    path = ROOT / "localization/catalog.json"
    data = json.loads(path.read_text(encoding="utf-8"))
    changed = 0
    for translations in data["strings"].values():
        for language, value in translations.items():
            if isinstance(value, str) and UPSTREAM in value:
                translations[language] = value.replace(UPSTREAM, NAME)
                changed += 1
    if changed:
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{'branded' if changed else 'already'}   localization/catalog.json: {changed} texts")
    result = subprocess.run([sys.executable, str(ROOT / "localization/generate.py")], cwd=ROOT, capture_output=True, text=True)
    if result.returncode != 0:
        problems.append("localization/generate.py failed:\n" + (result.stderr or result.stdout)[-1500:])
    else:
        print("generated localization files")


def icons():
    targets = {"crossdesk.ico": "apps/desktop/resources/windows/crossdesk.ico",
               "crossdesk.icns": "apps/desktop/resources/macos/crossdesk.icns"}
    for src in sorted((HERE / "icons").iterdir()):
        dest = targets.get(src.name) or f"apps/desktop/resources/linux/{src.name}"
        shutil.copyfile(src, ROOT / dest)
    print("branded   icons (pictures replaced, file names unchanged)")


def main():
    problems = []
    apply_edits(problems)
    empty_sponsors(problems)
    catalog(problems)
    icons()
    if problems:
        sys.exit("NOT fully branded - upstream changed these lines:\n  " + "\n  ".join(problems))
    print("Done.")


if __name__ == "__main__":
    main()
