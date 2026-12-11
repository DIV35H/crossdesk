# Building the VendiDesk Windows installer

There are two ways. The first needs no Windows build machine.

## A. On GitHub (recommended)

1. Open https://github.com/DIV35H/crossdesk and go to the **Actions** tab.
   The first time, GitHub asks you to enable workflows for the fork; accept.
2. Choose **VendiDesk Windows installer** in the left list, then **Run workflow**,
   branch `vendidesk`. The first run takes roughly an hour; later runs are faster.
3. When it finishes, open the run and download the artifact
   `VendiDesk-win-x64-<version>-unsigned`. It contains the installer `.exe`.

The installer is **not code-signed**, so Windows SmartScreen will warn when it
is run. That is expected until VendiDesk has its own signing certificate.

## B. On a Windows 10/11 PC

Install once:

- Visual Studio 2022 with "Desktop development with C++", including the
  Windows SDK and the "C++ Clang Compiler for Windows" component
- Git, Xmake 3.1.1 or newer, and NSIS (so that `makensis` is on the PATH)

Then, in PowerShell:

```powershell
git clone --recurse-submodules -b vendidesk https://github.com/DIV35H/crossdesk.git
cd crossdesk
xmake f -c -p windows -a x64 -m release --CROSSDESK_VERSION=1.7.10 --USE_CUDA=false -y
xmake b -vy crossdesk
.\apps\desktop\scripts\windows\pkg.ps1 -Arch x64 -Version 1.7.10
```

The installer appears in `apps\desktop\scripts\windows\` as
`crossdesk-win-x64-1.7.10.exe` (the file name has not been rebranded yet).
The first build downloads and compiles all dependencies and takes a long time.
The original project's full instructions are in `docs/BUILD_EN.md`.

## Before installing on a test computer

- Uninstall the original CrossDesk first. VendiDesk still uses the same
  service name and data folders, so the two cannot be installed side by side.
- The computer must trust our server's root certificate
  (`api.crossdesk.cn_root.crt` from the server), exactly as in Phase 1.
- A fresh install connects to the built-in server `172.16.1.189:9099`; nothing
  needs to be typed into Settings.
