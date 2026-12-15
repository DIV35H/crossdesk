; Set search path
!addincludedir "${__FILEDIR__}"
!addplugindir /x86-unicode "${__FILEDIR__}"
!define /ifndef TARGET_ARCH x64
!define /ifndef APP_BUILD_DIR "..\..\..\..\build\windows\${TARGET_ARCH}\release"
!ifndef SERVICE_BUILD_ID
    !error "Package the installer with pkg.ps1 to supply the expected service build."
!endif

; Installer initial constants
!define PRODUCT_NAME "VendiDesk"
; VendiDesk: name shown to people. PRODUCT_NAME above stays, because registry
; keys shared with the program are built from it.
!define BRAND_NAME "VendiDesk"
!define PRODUCT_VERSION "${VERSION}"
!define PRODUCT_VERSION_NUMERIC "${VERSION_NUMERIC}"
!define PRODUCT_PUBLISHER "VendiDesk"
!define PRODUCT_WEB_SITE "https://github.com/DIV35H/crossdesk"
!define APP_NAME "VendiDesk"
!define UNINSTALL_REG_KEY "VendiDesk"
!define UNLOCK_CLSID "{FBEC31A3-7425-4EB0-9A95-C0F61B79CF3A}"
!define UNLOCK_PROVIDER "Software\Microsoft\Windows\CurrentVersion\Authentication\Credential Providers\${UNLOCK_CLSID}"
!define UNLOCK_COM "Software\Classes\CLSID\${UNLOCK_CLSID}"
!define PRODUCT_SERVICE_NAME "VendiDeskService"
!define REPAIR_FILENAME "Repair-VendiDesk-Service.cmd"
!define REPAIR_SHORTCUT "VendiDesk Service Repair.lnk"
; VendiDesk: name of the repair shortcut in upstream builds, removed on upgrade.
!define OLD_REPAIR_SHORTCUT "CrossDesk 服务修复.lnk"

; Installer icon path
!define MUI_ICON "${__FILEDIR__}\..\..\resources\windows\crossdesk.ico"

; Compression settings
SetCompressor /FINAL lzma

; Request admin privileges (needed to write HKLM)
RequestExecutionLevel admin

; ------ MUI Modern UI Definition ------
!include "MUI.nsh"
!include "nsDialogs.nsh"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TEXT "Setup will install ${BRAND_NAME} and prepare the Amyuni virtual display driver and the VB-CABLE virtual audio device from VB-Audio. Drivers that are already installed are reused.$\r$\n$\r$\nVB-CABLE is donationware: you can support its author or buy a licence at www.vb-cable.com.$\r$\n$\r$\n${BRAND_NAME} is free software under the GNU GPL-3.0 licence. Licence and copyright details: in the app, About > licences."
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES

; Add run-after-install option
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "Run ${BRAND_NAME}"
!define MUI_FINISHPAGE_RUN_FUNCTION LaunchApp
!define MUI_FINISHPAGE_NOREBOOTSUPPORT

!insertmacro MUI_PAGE_FINISH
UninstPage custom un.DataPage un.LeaveDataPage
!insertmacro MUI_UNPAGE_INSTFILES
; VendiDesk: English wizard (upstream: SimpChinese)
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_RESERVEFILE_INSTALLOPTIONS
; ------ End of MUI Definition ------

; Include LogicLib for process handling
!include "LogicLib.nsh"
!include "WinVer.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"
!include "StrFunc.nsh"
${StrLoc}
Var UpdateMode
; VendiDesk (Phase 4, step 8): silent set-up switches
;   /UNATTENDED          allow access before anyone signs in to Windows
;   /ENROL=K7Q2-M9XD-4HTR  add this PC to the device library (implies /UNATTENDED)
Var VendiDeskUnattended
Var VendiDeskEnrolCode
Var DriverSetupResult
Var UnattendedBeforeInstall
Var InstallFailureCode
Var PurgeCheckbox
Var PurgeLocalData

Function .onInit
    StrCpy $InstallFailureCode 1
    ${IfNot} ${AtLeastWin10}
        MessageBox MB_ICONSTOP|MB_OK "${BRAND_NAME} needs Windows 10 or later." /SD IDOK
        SetErrorLevel 1
        Abort
    ${EndIf}
    ; VendiDesk: builds before 2026-12-15 installed under the old internal
    ; name (folder, service and registry). Two copies would fight over the
    ; screen and the service, so ask for the old one to be removed first.
    SetRegView 32
    ReadRegStr $0 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\CrossDesk" "UninstallString"
    ${If} $0 == ""
    ${AndIf} ${RunningX64}
        SetRegView 64
        ReadRegStr $0 HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\CrossDesk" "UninstallString"
    ${EndIf}
    SetRegView 32
    ${If} $0 != ""
        MessageBox MB_ICONSTOP|MB_OK "An earlier version of ${BRAND_NAME} is installed on this PC.$\r$\n$\r$\nRemove it first: Settings > Apps > Installed apps > ${BRAND_NAME} > Uninstall. Then run this installer again." /SD IDOK
        SetErrorLevel 1
        Abort
    ${EndIf}
    !if "${TARGET_ARCH}" == "x64"
        ${IfNot} ${RunningX64}
            MessageBox MB_ICONSTOP|MB_OK "For 32-bit Windows, use the ${BRAND_NAME} x86 installer." /SD IDOK
            SetErrorLevel 1
            Abort
        ${EndIf}
    !endif
    ${GetParameters} $0
    ClearErrors
    ${GetOptions} $0 "/CROSSDESK_UPDATE" $1
    StrCpy $UpdateMode 0
    ${IfNot} ${Errors}
        StrCpy $UpdateMode 1
    ${EndIf}
    ; VendiDesk switches
    StrCpy $VendiDeskUnattended 0
    StrCpy $VendiDeskEnrolCode ""
    ClearErrors
    ${GetOptions} $0 "/UNATTENDED" $1
    ${IfNot} ${Errors}
        StrCpy $VendiDeskUnattended 1
    ${EndIf}
    ClearErrors
    ${GetOptions} $0 "/ENROL=" $1
    ${IfNot} ${Errors}
        StrCpy $R0 $1
        Call VendiDeskCheckEnrolCode
        ${If} $R1 != "ok"
            MessageBox MB_ICONSTOP|MB_OK "The enrolment code is not valid. Codes look like K7Q2-M9XD-4HTR." /SD IDOK
            SetErrorLevel 2
            Abort
        ${EndIf}
        StrCpy $VendiDeskEnrolCode $1
        StrCpy $VendiDeskUnattended 1
    ${EndIf}
FunctionEnd

; $R0: the code from the command line. $R1 = "ok" if it has 12-20 characters,
; all letters, digits or dashes from the code alphabet. Anything else (quotes,
; spaces, slashes) is refused, so it cannot add arguments to the command below.
Function VendiDeskCheckEnrolCode
    StrCpy $R1 ""
    StrLen $R2 $R0
    ${If} $R2 < 12
    ${OrIf} $R2 > 20
        Return
    ${EndIf}
    StrCpy $R3 0
    ${DoWhile} $R3 < $R2
        StrCpy $R4 $R0 1 $R3
        ${StrLoc} $R5 "23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz-" $R4 ">"
        ${If} $R5 == ""
            Return
        ${EndIf}
        IntOp $R3 $R3 + 1
    ${Loop}
    StrCpy $R1 "ok"
FunctionEnd

Name "${BRAND_NAME} ${PRODUCT_VERSION}"
OutFile "VendiDesk-win-${TARGET_ARCH}-${PRODUCT_VERSION}.exe"
VIProductVersion "${PRODUCT_VERSION_NUMERIC}"
VIAddVersionKey /LANG=1033 "CompanyName" "VendiDesk"
VIAddVersionKey /LANG=1033 "FileDescription" "VendiDesk Installer"
VIAddVersionKey /LANG=1033 "FileVersion" "${PRODUCT_VERSION}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "GPL-3.0 licensed. Copyright notices: About > licences."
VIAddVersionKey /LANG=1033 "OriginalFilename" "VendiDesk-win-${TARGET_ARCH}-${PRODUCT_VERSION}.exe"
VIAddVersionKey /LANG=1033 "ProductName" "${BRAND_NAME}"
VIAddVersionKey /LANG=1033 "ProductVersion" "${PRODUCT_VERSION}"
!if "${TARGET_ARCH}" == "x64"
    InstallDir "$PROGRAMFILES64\VendiDesk"
!else
    InstallDir "$PROGRAMFILES\VendiDesk"
!endif
InstallDirRegKey HKCU "Software\${PRODUCT_NAME}" "InstallDir"
ShowInstDetails show

Section "MainSection"
    ; The updater has already coordinated shutdown. Never kill unrelated
    ; instances by name during an unattended upgrade.
    ${If} $UpdateMode = 1
        Goto installApp
    ${EndIf}
    ; Check if CrossDesk is running
    StrCpy $1 "VendiDesk.exe"
    
    nsProcess::_FindProcess "$1"
    Pop $R0
    ${If} $R0 = 0  ;
        MessageBox MB_ICONQUESTION|MB_YESNO "${BRAND_NAME} is running. Do you want to close it and continue the installation?" IDYES closeApp IDNO cancelInstall
    ${Else}
        Goto installApp
    ${EndIf}

closeApp:
    nsProcess::_KillProcess "$1"
    Pop $R0
    Sleep 500
    Goto installApp

cancelInstall:
    SetDetailsPrint both
    MessageBox MB_ICONEXCLAMATION|MB_OK "Installation has been aborted."
    Abort

installApp:
    ${If} ${RunningX64}
        SetRegView 64
    ${EndIf}
    ReadRegDWORD $UnattendedBeforeInstall HKLM "Software\VendiDesk\Unattended" "Enabled"
    SetRegView 32
    Call StopInstalledService

    SetOutPath "$INSTDIR"
    ; The signed release determines file versions, not filesystem timestamps.
    SetOverwrite on

    ; Main application executable path
    File /oname=VendiDesk.exe "${APP_BUILD_DIR}\vendidesk.exe"
    File "${APP_BUILD_DIR}\vendidesk_updater.exe"
    ; Bundle service-side binaries required by the Windows service flow
    File "${APP_BUILD_DIR}\vendidesk_service.exe"
    File "${APP_BUILD_DIR}\vendidesk_session_helper.exe"
    ; Publish the repair entry before service registration or verification can fail.
    File "/oname=${REPAIR_FILENAME}" "${REPAIR_SCRIPT}"
    SetShellVarContext all
    Delete "$SMPROGRAMS\${OLD_REPAIR_SHORTCUT}"  ; VendiDesk
    CreateShortCut "$SMPROGRAMS\${REPAIR_SHORTCUT}" "$INSTDIR\${REPAIR_FILENAME}" "" "$INSTDIR\VendiDesk.exe"
    SetShellVarContext current
    File "${APP_BUILD_DIR}\vendidesk_privacy_cursor_helper.exe"
    File "${APP_BUILD_DIR}\vendidesk_privacy_window.dll"
    ; Require the Slint runtime so an incomplete build cannot be packaged.
    File "${APP_BUILD_DIR}\slint_cpp.dll"
    ; Bundle the remaining runtime DLLs from the release output directory
    File /x vendidesk_unlock.dll /x vendidesk_privacy_window.dll /x slint_cpp.dll "${APP_BUILD_DIR}\*.dll"
    ; Amyuni usbmmidd_v2 virtual display driver for headless hosts. xmake
    ; copies apps\desktop\resources\windows\usbmmidd_v2 into the release
    ; output directory after building crossdesk; its License.txt ships with it.
    File /r "${APP_BUILD_DIR}\usbmmidd_v2"
    File "${APP_BUILD_DIR}\VBCABLE_Driver_Pack46.zip"


    ; LogonUI loads this DLL as SYSTEM. Always use the native, protected
    ; system directory even when the user chooses a custom application folder.
    !if "${TARGET_ARCH}" == "x64"
        SetRegView 64
        ${DisableX64FSRedirection}
    !else
        ${IfNot} ${RunningX64}
    !endif
        SetOutPath "$SYSDIR"
        File "${APP_BUILD_DIR}\vendidesk_unlock.dll"
        WriteRegStr HKLM "${UNLOCK_COM}\InprocServer32" "" "$SYSDIR\vendidesk_unlock.dll"
        WriteRegStr HKLM "${UNLOCK_COM}\InprocServer32" "ThreadingModel" "Apartment"
        WriteRegStr HKLM "${UNLOCK_PROVIDER}" "" "VendiDesk"
        SetOutPath "$INSTDIR"
    !if "${TARGET_ARCH}" == "x64"
        ${EnableX64FSRedirection}
        SetRegView 32
    !else
        ${EndIf}
    !endif

    Call PrepareBundledDrivers
    Call RegisterInstalledService

    ; Import the previous user's startup preference after installing service
    ; binaries. The migration CLI also runs during a silent updater install.
    ClearErrors
    ExecWait '"$INSTDIR\VendiDesk.exe" --autostart-migrate' $0
    ${If} ${Errors}
    ${OrIf} $0 != 0
        DetailPrint "${BRAND_NAME} will retry auto-start migration on the next launch."
        IfSilent +2
        MessageBox MB_ICONEXCLAMATION|MB_OK "${BRAND_NAME} will retry auto-start migration when you next open it."
    ${EndIf}

    ; Write uninstall information
    WriteUninstaller "$INSTDIR\uninstall.exe"

    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "DisplayName" "${BRAND_NAME}"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "UninstallString" "$INSTDIR\uninstall.exe"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "DisplayVersion" "${PRODUCT_VERSION}"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "Publisher" "${PRODUCT_PUBLISHER}"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "URLInfoAbout" "${PRODUCT_WEB_SITE}"
    WriteRegStr HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "DisplayIcon" "$INSTDIR\VendiDesk.exe"
    WriteRegDWORD HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "NoModify" 1
    WriteRegDWORD HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}" "NoRepair" 1
    WriteRegStr HKCU "Software\${PRODUCT_NAME}" "InstallDir" "$INSTDIR"
    Call VerifyUnattendedUpgrade
    Call VendiDeskSetUp
SectionEnd

; VendiDesk: store the enrolment code first, then switch on unattended access,
; so the machine host finds the code when it first signs in to the server.
Function VendiDeskSetUp
    ${If} $VendiDeskEnrolCode != ""
        ClearErrors
        ExecWait '"$INSTDIR\VendiDesk.exe" --enrol $VendiDeskEnrolCode' $0
        ${If} ${Errors}
        ${OrIf} $0 != 0
            DetailPrint "VendiDesk: could not store the enrolment code."
            IfSilent +2
            MessageBox MB_ICONEXCLAMATION|MB_OK "VendiDesk could not store the enrolment code. Run VendiDesk.exe --enrol CODE from the VendiDesk folder as administrator."
            SetErrorLevel 3
        ${EndIf}
    ${EndIf}
    ${If} $VendiDeskUnattended = 1
        ClearErrors
        ExecWait '"$INSTDIR\VendiDesk.exe" --unattended-enable' $0
        ${If} ${Errors}
        ${OrIf} $0 != 0
            DetailPrint "VendiDesk: could not switch on unattended access."
            IfSilent +2
            MessageBox MB_ICONEXCLAMATION|MB_OK "VendiDesk could not switch on unattended access. Run VendiDesk.exe --unattended-enable from the VendiDesk folder as administrator."
            SetErrorLevel 4
        ${EndIf}
    ${EndIf}
FunctionEnd

Section -AdditionalIcons
    ; Desktop shortcut
    CreateShortCut "$DESKTOP\${BRAND_NAME}.lnk" "$INSTDIR\VendiDesk.exe" "" "$INSTDIR\VendiDesk.exe"

    ; Start menu shortcut
    CreateShortCut "$SMPROGRAMS\${BRAND_NAME}.lnk" "$INSTDIR\VendiDesk.exe" "" "$INSTDIR\VendiDesk.exe"
SectionEnd

Section "Uninstall"
    ; Check if CrossDesk is running
    StrCpy $1 "VendiDesk.exe"
    
    nsProcess::_FindProcess "$1"
    Pop $R0
    ${If} $R0 = 0
        MessageBox MB_ICONQUESTION|MB_YESNO "${BRAND_NAME} is running. Do you want to close it and uninstall?" IDYES closeApp IDNO cancelUninstall
    ${Else}
        Goto uninstallApp
    ${EndIf}

closeApp:
    nsProcess::_KillProcess "$1"
    Pop $R0
    Sleep 500
    Goto uninstallApp

cancelUninstall:
    SetDetailsPrint both
    MessageBox MB_ICONEXCLAMATION|MB_OK "Uninstallation has been aborted."
    Abort

uninstallApp:
    ClearErrors
    ExecWait '"$INSTDIR\VendiDesk.exe" --autostart-uninstall' $0
    ${If} ${Errors}
    ${OrIf} $0 != 0
        MessageBox MB_ICONEXCLAMATION|MB_OK "Could not remove ${BRAND_NAME} auto-start. Remove any remaining VendiDesk Autostart tasks in Task Scheduler."
    ${EndIf}

    ; LogonUI loads this DLL as SYSTEM. Always use the native, protected
    ; system directory even when the user chooses a custom application folder.
    !if "${TARGET_ARCH}" == "x64"
        SetRegView 64
        ${DisableX64FSRedirection}
    !else
        ${IfNot} ${RunningX64}
    !endif
        DeleteRegKey HKLM "${UNLOCK_PROVIDER}"
        DeleteRegKey HKLM "${UNLOCK_COM}"
        Delete /REBOOTOK "$SYSDIR\vendidesk_unlock.dll"
    !if "${TARGET_ARCH}" == "x64"
        ${EnableX64FSRedirection}
        SetRegView 32
    !else
        ${EndIf}
    !endif

    Call un.UnregisterInstalledService
    ${If} $PurgeLocalData == ${BST_CHECKED}
        ClearErrors
        ExecWait '"$INSTDIR\VendiDesk.exe" --purge-local-data' $0
        ${If} ${Errors}
        ${OrIf} $0 != 0
            MessageBox MB_ICONSTOP|MB_OK "Not all ${BRAND_NAME} data could be removed. Close any programs using these files, then run the uninstaller again." /SD IDOK
            SetErrorLevel 1
            Quit
        ${EndIf}
    ${EndIf}
    Call un.RemoveUsbmmiddDriver

    ; Delete main executable and uninstaller
    Delete "$INSTDIR\VendiDesk.exe"
    Delete "$INSTDIR\vendidesk_updater.exe"
    Delete "$INSTDIR\vendidesk_service.exe"
    Delete "$INSTDIR\vendidesk_session_helper.exe"
    Delete "$INSTDIR\vendidesk_privacy_cursor_helper.exe"
    Delete "$INSTDIR\vendidesk_privacy_window.dll"
    Delete "$INSTDIR\uninstall.exe"

    ; Leave the install directory before removing it
    SetOutPath "$TEMP"

    ; Recursively delete installation directory
    RMDir /r "$INSTDIR"

    ; Delete desktop and start menu shortcuts
    Delete "$DESKTOP\${BRAND_NAME}.lnk"
    Delete "$SMPROGRAMS\${BRAND_NAME}.lnk"
    SetShellVarContext all
    Delete "$SMPROGRAMS\${REPAIR_SHORTCUT}"
    Delete "$SMPROGRAMS\${OLD_REPAIR_SHORTCUT}"  ; VendiDesk
    SetShellVarContext current

    ; Delete registry uninstall entry
    DeleteRegKey HKLM "Software\Microsoft\Windows\CurrentVersion\Uninstall\${UNINSTALL_REG_KEY}"

    ; Delete remembered install dir
    DeleteRegKey HKCU "Software\${PRODUCT_NAME}"
SectionEnd

; ------ Functions ------
!macro PrepareDriver name argument
    DetailPrint "Preparing ${name}"
    ClearErrors
    ExecWait '"$INSTDIR\VendiDesk.exe" ${argument}' $0
    ${If} ${Errors}
        StrCpy $0 1603
    ${EndIf}
    ${If} $0 = 3010
        DetailPrint "${name} driver installed; waiting for Windows to finish setting up the device (3010)."
        ${If} $DriverSetupResult = 0
            StrCpy $DriverSetupResult 3010
        ${EndIf}
    ${ElseIf} $0 = 3017
        ${If} $DriverSetupResult != 1603
            StrCpy $DriverSetupResult 3017
        ${EndIf}
        DetailPrint "The old ${name} driver has not finished uninstalling; installation postponed (3017)."
    ${ElseIf} $0 != 0
        StrCpy $DriverSetupResult 1603
        DetailPrint "${name} driver setup failed, error code $0."
        MessageBox MB_ICONEXCLAMATION|MB_OK "${name} driver setup failed (error code $0). ${BRAND_NAME} setup will continue. You can run the installer again to retry." /SD IDOK
    ${Else}
        DetailPrint "${name} driver installed."
    ${EndIf}
!macroend

Function PrepareBundledDrivers
    StrCpy $DriverSetupResult 0
    !insertmacro PrepareDriver "Amyuni virtual display" "--install-display-driver"
    !insertmacro PrepareDriver "VB-CABLE" "--install-audio-driver"
FunctionEnd

Function .onInstSuccess
    ; Released CrossDesk updaters require zero after a successful app upgrade.
    ${If} $UpdateMode = 0
        IfSilent 0 +2
        SetErrorLevel $DriverSetupResult
    ${EndIf}
FunctionEnd

Function un.DataPage
    !insertmacro MUI_HEADER_TEXT "Uninstall ${BRAND_NAME}" "Local data is kept by default, for use if you reinstall."
    nsDialogs::Create 1018
    Pop $0
    ${If} $0 == error
        Abort
    ${EndIf}
    ${NSD_CreateCheckbox} 0 4u 100% 14u "Also delete ${BRAND_NAME} local data"
    Pop $PurgeCheckbox
    ${NSD_CreateLabel} 12u 23u 94% 42u "Deletes this PC's device ID, saved passwords, trusted devices, the current user's settings and connection history, and the app and service logs. This cannot be undone."
    Pop $0
    nsDialogs::Show
FunctionEnd

Function un.LeaveDataPage
    ${NSD_GetState} $PurgeCheckbox $PurgeLocalData
FunctionEnd

Function LaunchApp
    ${If} $UpdateMode = 1
        Return
    ${EndIf}
    Exec "$INSTDIR\VendiDesk.exe"
FunctionEnd

Function .onInstFailed
    SetErrorLevel $InstallFailureCode
FunctionEnd

Function StopInstalledService
    IfFileExists "$INSTDIR\VendiDesk.exe" 0 stop_with_sc
    IfFileExists "$INSTDIR\vendidesk_service.exe" 0 stop_with_sc

    DetailPrint "Stopping existing ${BRAND_NAME} service"
    ClearErrors
    ExecWait '"$INSTDIR\VendiDesk.exe" --service-stop' $0
    ${IfNot} ${Errors}
    ${AndIf} $0 = 0
        Return
    ${EndIf}

stop_with_sc:
    DetailPrint "Stopping existing ${BRAND_NAME} service via Service Control Manager"
    ClearErrors
    ExecWait '"$SYSDIR\sc.exe" stop ${PRODUCT_SERVICE_NAME}' $0
    ${If} ${Errors}
        StrCpy $0 -1
    ${EndIf}
    ${If} $0 != 0
    ${AndIf} $0 != 1060
    ${AndIf} $0 != 1062
        MessageBox MB_ICONSTOP|MB_OK "Failed to stop the existing ${BRAND_NAME} service. The installation will be aborted." /SD IDOK
        Abort
    ${EndIf}
    Sleep 1500
FunctionEnd

Function RegisterInstalledService
    IfFileExists "$INSTDIR\VendiDesk.exe" 0 missing_service_binary
    IfFileExists "$INSTDIR\vendidesk_service.exe" 0 missing_service_binary
    IfFileExists "$INSTDIR\vendidesk_session_helper.exe" 0 missing_service_binary

    DetailPrint "Registering ${BRAND_NAME} service"
    ClearErrors
    ExecWait '"$INSTDIR\VendiDesk.exe" --service-install' $0
    ${If} ${Errors}
    ${OrIf} $0 != 0
        DetailPrint "Failed to register the ${BRAND_NAME} service."
        ${If} $UnattendedBeforeInstall = 1
            Call FailUnattendedUpgrade
        ${EndIf}
        MessageBox MB_ICONSTOP|MB_OK "Failed to register the ${BRAND_NAME} service. The installation will be aborted." /SD IDOK
        Abort
    ${EndIf}

    DetailPrint "${BRAND_NAME} service registered"
    Return

missing_service_binary:
    MessageBox MB_ICONSTOP|MB_OK "${BRAND_NAME} service files are missing from the installer package. The installation will be aborted." /SD IDOK
    Abort
FunctionEnd

Function FailUnattendedUpgrade
    DetailPrint "The service upgrade did not finish. Open $\"VendiDesk Service Repair$\" from the Start menu, or double-click $INSTDIR\${REPAIR_FILENAME}."
    MessageBox MB_ICONSTOP|MB_OK "The service upgrade did not finish. Open $\"VendiDesk Service Repair$\" from the Start menu and allow the administrator prompt. You can also double-click this file:$\r$\n$INSTDIR\${REPAIR_FILENAME}" /SD IDOK
    StrCpy $InstallFailureCode 42
    SetErrorLevel 42
    Abort
FunctionEnd

Function VerifyUnattendedUpgrade
    ; Migration can enable a legacy installation. An existing opt-in must also
    ; be verified if the migration unexpectedly lost that preference.
    ${If} ${RunningX64}
        SetRegView 64
    ${EndIf}
    ReadRegDWORD $1 HKLM "Software\VendiDesk\Unattended" "Enabled"
    SetRegView 32
    ${If} $1 = 1
    ${OrIf} $UnattendedBeforeInstall = 1
        ClearErrors
        ExecWait '"$INSTDIR\VendiDesk.exe" --service-start' $0
        ${IfNot} ${Errors}
        ${AndIf} $0 = 0
            nsExec::ExecToLog '"$INSTDIR\vendidesk_service.exe" --verify-upgrade "${SERVICE_BUILD_ID}"'
            Pop $0
            StrCmp $0 "0" verified_upgrade
        ${EndIf}
        Call FailUnattendedUpgrade
    ${EndIf}
verified_upgrade:
FunctionEnd

Function un.UnregisterInstalledService
    ; Also disarm unattended startup when removal must fall back to sc.exe.
    ${If} ${RunningX64}
        SetRegView 64
    ${EndIf}
    DeleteRegKey HKLM "Software\VendiDesk\Unattended"
    SetRegView 32
    IfFileExists "$INSTDIR\VendiDesk.exe" 0 unregister_with_sc

    DetailPrint "Stopping ${BRAND_NAME} service"
    ExecWait '"$INSTDIR\VendiDesk.exe" --service-stop' $0
    ${If} $0 = 0
        DetailPrint "Removing ${BRAND_NAME} service"
        ExecWait '"$INSTDIR\VendiDesk.exe" --service-uninstall' $0
        ${If} $0 = 0
            Return
        ${EndIf}
    ${EndIf}

unregister_with_sc:
    DetailPrint "Removing ${BRAND_NAME} service via Service Control Manager"
    ExecWait '"$SYSDIR\sc.exe" stop ${PRODUCT_SERVICE_NAME}' $0
    ${If} $0 != 0
    ${AndIf} $0 != 1060
    ${AndIf} $0 != 1062
        MessageBox MB_ICONSTOP|MB_OK "Failed to stop the ${BRAND_NAME} service. Uninstall will be aborted."
        Abort
    ${EndIf}
    Sleep 1500

    ExecWait '"$SYSDIR\sc.exe" delete ${PRODUCT_SERVICE_NAME}' $0
    ${If} $0 != 0
    ${AndIf} $0 != 1060
        MessageBox MB_ICONSTOP|MB_OK "Failed to remove the ${BRAND_NAME} service. Uninstall will be aborted."
        Abort
    ${EndIf}
FunctionEnd

; The installer or first headless session records HKLM\SOFTWARE\VendiDesk\
; UsbmmiddDriverInstalled in the 64-bit registry view. Only a driver CrossDesk
; installed is removed here; one set up by the user for other software stays.
; The native driver installer resolves usbmmIdd.dll relative to the working
; directory, so run it from the driver folder. Failures are logged, not fatal:
; the driver can still be removed from Device Manager.
Function un.RemoveUsbmmiddDriver
    ${If} ${RunningX64}
        StrCpy $3 "$INSTDIR\usbmmidd_v2\deviceinstaller64.exe"
        SetRegView 64
    ${Else}
        StrCpy $3 "$INSTDIR\usbmmidd_v2\deviceinstaller.exe"
    ${EndIf}
    ClearErrors
    ReadRegDWORD $0 HKLM "Software\${PRODUCT_NAME}" "UsbmmiddDriverInstalled"
    ${If} ${Errors}
        Goto done
    ${EndIf}

    ; 1 = installed by CrossDesk, 2 = removal attempted or pending.
    ; A device with the same hardware ID may have been installed since the
    ; last uninstall. A pending marker permits only a read-only query.
    ${If} $0 == 1
        ; Record the attempt first so interruption cannot authorize another removal.
        ClearErrors
        WriteRegDWORD HKLM "Software\${PRODUCT_NAME}" "UsbmmiddDriverInstalled" 2
        ${If} ${Errors}
            DetailPrint "Could not record pending usbmmidd removal; leaving the driver untouched"
            Goto done
        ${EndIf}
    ${ElseIf} $0 != 2
        Goto done
    ${EndIf}

    IfFileExists "$3" 0 done
    SetOutPath "$INSTDIR\usbmmidd_v2"
    ${If} $0 == 2
        Goto confirm_absence
    ${EndIf}

    DetailPrint "Removing the usbmmidd virtual display driver installed by ${BRAND_NAME}"
    ; Unplug every virtual monitor first (the driver allows up to four).
    StrCpy $1 0
unplug_loop:
    nsExec::ExecToLog '"$3" enableidd 0'
    Pop $2
    IntOp $1 $1 + 1
    ${If} $2 = 0
    ${AndIf} $1 < 4
        Goto unplug_loop
    ${EndIf}
    nsExec::ExecToLog '"$3" stop usbmmidd'
    Pop $2
    nsExec::ExecToLog '"$3" remove usbmmidd'
    Pop $2
    ${If} $2 = 1
        DetailPrint "usbmmidd driver removal requires a restart; keeping its installation marker"
        Goto leave_driver_dir
    ${ElseIf} $2 != 0
        DetailPrint "usbmmidd driver removal returned $2; keeping its installation marker. Remove 'USB Mobile Monitor Virtual Display' from Device Manager if it remains"
        Goto leave_driver_dir
    ${EndIf}

confirm_absence:
    ; DevCon may return zero even when a per-device removal failed. Check all
    ; devices (including non-present ones) and require the bundled tool's exact
    ; absence message; errors, unknown or truncated output must keep ownership.
    nsExec::ExecToStack '"$3" findall usbmmidd'
    Pop $2
    Pop $4
    ${If} $2 != 0
    ${OrIf} $4 S!= "No matching devices found.$\r$\n"
        DetailPrint "Could not confirm usbmmidd removal (query returned $2); keeping its installation marker"
        DetailPrint "$4"
        Goto leave_driver_dir
    ${EndIf}

    DeleteRegValue HKLM "Software\${PRODUCT_NAME}" "UsbmmiddDriverInstalled"
    DeleteRegKey /ifempty HKLM "Software\${PRODUCT_NAME}"

leave_driver_dir:
    SetOutPath "$TEMP"
done:
    SetRegView 32
FunctionEnd
