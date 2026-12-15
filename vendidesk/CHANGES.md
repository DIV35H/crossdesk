# Changes made by VendiDesk to CrossDesk

Based on CrossDesk commit 69dbbf47 (app version 1.7.10).

## 2026-12-11 – Light rebrand, desktop app (VendiDesk Phase 3)

All branding is defined in, and applied by, `vendidesk/rebrand.py`.

- **Built-in server.** The default server is our own (`172.16.1.189`, port 9099)
  instead of `api.crossdesk.cn`, in the desktop app and the command-line client.
- **Update check switched off.** The app no longer contacts
  `version.crossdesk.cn`, so it is never offered official CrossDesk builds.
  A manual "check for updates" reports that the check failed.
- **Links.** Website and feedback links point to this repository. Sponsor
  links and the sponsor panel are removed.
- **Name on screen.** "CrossDesk" is replaced by "VendiDesk" in all translated
  texts (`localization/catalog.json`, 12 languages, generated files refreshed)
  and in the few screens where it was typed directly.
- **Windows.** Program details (company, product, copyright line) and the
  installer's displayed name, publisher, shortcuts and "Apps & features" entry
  say VendiDesk. The copyright line keeps "CrossDesk contributors" and adds
  "Modified by VendiDesk".
- **Icons** replaced on Windows, macOS and Linux (same file names, new pictures).
- Added `vendidesk/NOTICE.md`, this file, and a notice at the top of `README.md`.

### Not changed yet

These still carry the original internal names. Until they are changed,
**VendiDesk and CrossDesk cannot be installed on the same computer**:

- program file names (`CrossDesk.exe`, `crossdesk_service.exe`, ...), the
  install folder, and the installer file name;
- the Windows service (`CrossDeskService`), registry keys, data folders and
  the login-screen component identifier;
- (the installer wizard text was translated to English on 2026-12-15);
- the Android, iOS and HarmonyOS apps (their translated texts were refreshed
  by the generator, nothing else), the MCP plug-in, and the documents in `docs/`.

Not changed, on purpose: the `crossdesk` code namespace, build option names
(`CROSSDESK_*`), protocol labels and message names, and the font named
"CrossDesk Message Spacing".

## 2026-12-14 – Enrolment and library devices (VendiDesk Phase 4, step 8, part 1)

- `apps/desktop/src/common/vendidesk_managed.{h,cpp}` (new): stores an
  enrolment code (`%ProgramData%\VendiDesk\enrol-code`, readable only by
  administrators and SYSTEM) and whether this device is in the VendiDesk
  device library (`%ProgramData%\VendiDesk\managed`).
- `apps/desktop/src/app/main.cpp`: new command `CrossDesk.exe --enrol CODE`
  (administrator only).
- `apps/desktop/src/gui/runtime/peer_event_handler.{h,cpp}`: after signing in
  to the server, the device sends a stored code once (`vendidesk_enrol`); it
  follows the server's `vendidesk_device` message about library membership.
  The code is never written to the log.
- `apps/desktop/src/config_center/config_center.{h,cpp}`,
  `gui/runtime/lan_runtime.cpp`: a device in the library never uses direct
  LAN access (it would bypass the server's technician checks); the setting is
  forced off and the LAN listener stops.
- `apps/desktop/scripts/windows/nsis_script.nsi`: silent install switches
  `/UNATTENDED` (runs `--unattended-enable`) and `/ENROL=CODE` (runs
  `--enrol`, then `--unattended-enable`). The code is checked against the code
  alphabet before use.
- `apps/desktop/xmake/targets.lua`: builds the new file into `private_file`.

Not done yet: technician sign-in inside the app (needed before temporary
access from the app can require a sign-in) and "Open in app" from the portal.

## 2026-12-15 – Installer in English

- `apps/desktop/scripts/windows/nsis_script.nsi`: the installer and
  uninstaller wizard is now English (upstream: Simplified Chinese). All
  messages are translated, and the product is called VendiDesk in them. The
  welcome page says VendiDesk is a modified version of CrossDesk. The Start
  menu repair shortcut is now "VendiDesk Service Repair"; the old Chinese-named
  shortcut is removed on upgrade and uninstall.
- `Repair-CrossDesk-Service.cmd.in`: messages translated to English.
- Unchanged on purpose: the install folder, file names, service name and
  registry keys, so upgrades over existing installs keep working.

## 2026-12-15 – Public server address, English by default, certificate name check

- **Built-in server** is now `vendidesk.tech360.com.fj`, port 443 (through
  the Cloudflare tunnel, with a publicly trusted certificate), instead of
  `172.16.1.189:9099`, whose self-made certificate Windows does not trust and
  which is reachable only on the office network. Files:
  `config_center/config_center.h`, `gui/runtime/runtime_state.h`,
  `libs/controller/include/controller_session.h`, and the default of the
  `CROSSDESK_PUBLIC_PROXY_WSS_PORT` build option (`xmake/options.lua`,
  `xmake/targets.lua`).
- **English by default.** New installs start in English. Existing installs
  switch to English once (setting `vendidesk_language_set`); a language
  chosen afterwards in Settings is kept (`config_center.{h,cpp}`).
- **Certificate name check** (`vendidesk/patches/minirtc-verify-hostname.patch`,
  applied to the MiniRTC submodule by the Windows build workflow): the app
  now always checks that the server's certificate is issued for the address
  it connects to. Upstream checked this only when a web proxy was used, so on
  a direct connection any publicly trusted certificate would have been
  accepted.

## 2026-12-15 – IP mode removed, server fixed

- `config_center/config_center.{h,cpp}`: IP (direct LAN) connection mode is
  off for every device and cannot be turned on; every connection goes through
  our server, which checks who may connect. The server cannot be changed:
  the app always uses the built-in address (`IsSelfHosted()` is always false).
- `gui/ui/main_window.slint`: the network-mode choice, "listen on all
  addresses" and the self-hosted server switch are disabled in Settings, and
  the server "Edit" button is hidden. The ID/IP switch on the main screen is
  hidden because IP mode is off.
