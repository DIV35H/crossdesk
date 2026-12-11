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
- the installer's wizard text (Simplified Chinese, as upstream);
- the Android, iOS and HarmonyOS apps (their translated texts were refreshed
  by the generator, nothing else), the MCP plug-in, and the documents in `docs/`.

Not changed, on purpose: the `crossdesk` code namespace, build option names
(`CROSSDESK_*`), protocol labels and message names, and the font named
"CrossDesk Message Spacing".
