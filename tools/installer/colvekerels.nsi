; The setup program of Colvekerels, for tools/maak_installer.slarp, which passes:
;   VERSIE       1.2.3, from slarp/gastheer/versie.slarp
;   SPEL         all that is in the folder with the game and its licences: that path, and /* or \*
;   LIJST        bestanden.nsh: a Delete or RMDir for every file of SPEL
;   ICOON        the .ico
;   UIT          the setup program to write
;
; It installs for the one user who runs it and asks no administrator rights.
; Silent: setup.exe /S [/D=C:\folder], and Verwijderen.exe /S.
; Exit codes: 0 done, 1 cancelled, 2 failed (the game runs, or the version
; that was there could not be removed).

Unicode true
SetCompressor /SOLID lzma
RequestExecutionLevel user
ManifestDPIAware true

!include MUI2.nsh
!include LogicLib.nsh
!include x64.nsh
!include WinVer.nsh
!include FileFunc.nsh

!define NAAM "Colvekerels"
!define PROGRAMMA "${NAAM}.exe"
!define VERWIJDERAAR "Verwijderen.exe"
!define APPS "Software\Microsoft\Windows\CurrentVersion\Uninstall\${NAAM}"
; Where the game keeps the progress, the hat, the settings and the worlds of the player (slarp/gastheer/bewaard.slarp), and where versions up to
; 0.5.1 did.
!define SPELGEGEVENS "$APPDATA\${NAAM}"
!define SPELGEGEVENS_OUD "$APPDATA\Godot\app_userdata\${NAAM}"

Name "${NAAM}"
OutFile "${UIT}"
InstallDir "$LOCALAPPDATA\Programs\${NAAM}"
InstallDirRegKey HKCU "${APPS}" "InstallLocation"
BrandingText "${NAAM} ${VERSIE}"

VIProductVersion "${VERSIE}.0"
VIFileVersion "${VERSIE}.0"
!macro VERSIE_INFO taal omschrijving
	VIAddVersionKey /LANG=${taal} "ProductName" "${NAAM}"
	VIAddVersionKey /LANG=${taal} "ProductVersion" "${VERSIE}"
	VIAddVersionKey /LANG=${taal} "FileVersion" "${VERSIE}"
	VIAddVersionKey /LANG=${taal} "CompanyName" "${NAAM}"
	VIAddVersionKey /LANG=${taal} "LegalCopyright" ""
	VIAddVersionKey /LANG=${taal} "FileDescription" "${omschrijving}"
!macroend

!define MUI_ICON "${ICOON}"
!define MUI_UNICON "${ICOON}"
!define MUI_ABORTWARNING
!define MUI_COMPONENTSPAGE_SMALLDESC
!define MUI_FINISHPAGE_RUN "$INSTDIR\${PROGRAMMA}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_COMPONENTS
!insertmacro MUI_UNPAGE_INSTFILES

; The language of Windows decides; the first is for everyone else.
!insertmacro MUI_LANGUAGE "Dutch"
!insertmacro MUI_LANGUAGE "English"
!insertmacro VERSIE_INFO ${LANG_DUTCH} "Installatie van ${NAAM}"
!insertmacro VERSIE_INFO ${LANG_ENGLISH} "${NAAM} setup"

LangString DEEL_SPEL ${LANG_DUTCH} "Het spel"
LangString DEEL_SPEL ${LANG_ENGLISH} "The game"
LangString DEEL_SPEL_UITLEG ${LANG_DUTCH} "Het spel zelf, met een snelkoppeling in het menu Start."
LangString DEEL_SPEL_UITLEG ${LANG_ENGLISH} "The game itself, with a shortcut in the Start menu."
LangString DEEL_BUREAUBLAD ${LANG_DUTCH} "Snelkoppeling op het bureaublad"
LangString DEEL_BUREAUBLAD ${LANG_ENGLISH} "Shortcut on the desktop"
LangString DEEL_GEGEVENS ${LANG_DUTCH} "Ook mijn voortgang en instellingen wissen"
LangString DEEL_GEGEVENS ${LANG_ENGLISH} "Also erase my progress and settings"
LangString DEEL_GEGEVENS_UITLEG ${LANG_DUTCH} "Wist wat het spel van je onthoudt: de veldtocht, je hoed en je instellingen. Dit kan niet ongedaan worden gemaakt."
LangString DEEL_GEGEVENS_UITLEG ${LANG_ENGLISH} "Erases what the game remembers of you: the campaign, your hat and your settings. This cannot be undone."
LangString SPEL_LOOPT ${LANG_DUTCH} "${NAAM} is nog open. Sluit het spel en probeer het opnieuw."
LangString SPEL_LOOPT ${LANG_ENGLISH} "${NAAM} is still running. Close the game and try again."
LangString OUDE_BLIJFT ${LANG_DUTCH} "De vorige versie kon niet worden verwijderd. Er is niets nieuws geïnstalleerd."
LangString OUDE_BLIJFT ${LANG_ENGLISH} "The previous version could not be removed. Nothing new was installed."
LangString TE_OUD ${LANG_DUTCH} "${NAAM} heeft een 64-bits Windows 10 of nieuwer nodig."
LangString TE_OUD ${LANG_ENGLISH} "${NAAM} needs a 64-bit Windows 10 or later."

; A program that runs cannot be opened for writing.
!macro WACHT_TOT_GESLOTEN map
	${If} ${FileExists} "${map}\${PROGRAMMA}"
		${Do}
			ClearErrors
			FileOpen $0 "${map}\${PROGRAMMA}" a
			${IfNot} ${Errors}
				FileClose $0
				${ExitDo}
			${EndIf}
			MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "$(SPEL_LOOPT)" /SD IDCANCEL IDRETRY +3
			SetErrorLevel 2
			Abort "$(SPEL_LOOPT)"
		${Loop}
	${EndIf}
!macroend

Section "$(DEEL_SPEL)" SEC_SPEL
	SectionIn RO
	; The version that is there takes itself away first, wherever it stands, so
	; nothing of it is left behind. The player's progress is not part of it.
	ReadRegStr $R0 HKCU "${APPS}" "InstallLocation"
	${If} $R0 != ""
	${AndIf} ${FileExists} "$R0\${VERWIJDERAAR}"
		!insertmacro WACHT_TOT_GESLOTEN "$R0"
		ClearErrors
		ExecWait '"$R0\${VERWIJDERAAR}" /S _?=$R0' $R1
		${If} ${Errors}
		${OrIf} $R1 != 0
			MessageBox MB_OK|MB_ICONSTOP "$(OUDE_BLIJFT)" /SD IDOK
			SetErrorLevel 2
			Abort "$(OUDE_BLIJFT)"
		${EndIf}
		Delete "$R0\${VERWIJDERAAR}"
		RMDir "$R0"
	${EndIf}
	!insertmacro WACHT_TOT_GESLOTEN "$INSTDIR"

	SetOutPath "$INSTDIR"
	File /r "${SPEL}"
	WriteUninstaller "$INSTDIR\${VERWIJDERAAR}"
	CreateShortcut "$SMPROGRAMS\${NAAM}.lnk" "$INSTDIR\${PROGRAMMA}"

	WriteRegStr HKCU "${APPS}" "DisplayName" "${NAAM}"
	WriteRegStr HKCU "${APPS}" "DisplayVersion" "${VERSIE}"
	WriteRegStr HKCU "${APPS}" "DisplayIcon" "$INSTDIR\${PROGRAMMA}"
	WriteRegStr HKCU "${APPS}" "Publisher" "${NAAM}"
	WriteRegStr HKCU "${APPS}" "InstallLocation" "$INSTDIR"
	WriteRegStr HKCU "${APPS}" "UninstallString" '"$INSTDIR\${VERWIJDERAAR}"'
	WriteRegStr HKCU "${APPS}" "QuietUninstallString" '"$INSTDIR\${VERWIJDERAAR}" /S'
	WriteRegDWORD HKCU "${APPS}" "NoModify" 1
	WriteRegDWORD HKCU "${APPS}" "NoRepair" 1
	SectionGetSize ${SEC_SPEL} $0
	WriteRegDWORD HKCU "${APPS}" "EstimatedSize" $0
SectionEnd

Section /o "$(DEEL_BUREAUBLAD)" SEC_BUREAUBLAD
	CreateShortcut "$DESKTOP\${NAAM}.lnk" "$INSTDIR\${PROGRAMMA}"
SectionEnd

Section "un.$(DEEL_SPEL)" UNSEC_SPEL
	SectionIn RO
	!insertmacro WACHT_TOT_GESLOTEN "$INSTDIR"
	Delete "$SMPROGRAMS\${NAAM}.lnk"
	Delete "$DESKTOP\${NAAM}.lnk"
	; Only what the setup program put there, file by file: the player chose the
	; folder, and there may be something else in it.
	!include "${LIJST}"
	Delete "$INSTDIR\${VERWIJDERAAR}"
	RMDir "$INSTDIR"
	DeleteRegKey HKCU "${APPS}"
SectionEnd

Section /o "un.$(DEEL_GEGEVENS)" UNSEC_GEGEVENS
	RMDir /r "${SPELGEGEVENS}"
	RMDir /r "${SPELGEGEVENS_OUD}"
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
	!insertmacro MUI_DESCRIPTION_TEXT ${SEC_SPEL} "$(DEEL_SPEL_UITLEG)"
	!insertmacro MUI_DESCRIPTION_TEXT ${SEC_BUREAUBLAD} "$(DEEL_BUREAUBLAD)"
!insertmacro MUI_FUNCTION_DESCRIPTION_END
!insertmacro MUI_UNFUNCTION_DESCRIPTION_BEGIN
	!insertmacro MUI_DESCRIPTION_TEXT ${UNSEC_SPEL} "$(DEEL_SPEL)"
	!insertmacro MUI_DESCRIPTION_TEXT ${UNSEC_GEGEVENS} "$(DEEL_GEGEVENS_UITLEG)"
!insertmacro MUI_UNFUNCTION_DESCRIPTION_END

Function .onInit
	${IfNot} ${RunningX64}
	${OrIfNot} ${AtLeastWin10}
		MessageBox MB_OK|MB_ICONSTOP "$(TE_OUD)" /SD IDOK
		SetErrorLevel 2
		Abort
	${EndIf}
	; An upgrade keeps the shortcut on the desktop when there is one.
	${If} ${FileExists} "$DESKTOP\${NAAM}.lnk"
		!insertmacro SelectSection ${SEC_BUREAUBLAD}
	${EndIf}
FunctionEnd
