@echo off
rem Builds HunterSkinFix.dll into build\ (does not install it anywhere).
setlocal
cd /d "%~dp0"
if defined VSCMD_VER goto build
set "VCVARS="
for /d %%v in ("%ProgramFiles%\Microsoft Visual Studio\*") do for /d %%e in ("%%v\*") do if exist "%%e\VC\Auxiliary\Build\vcvars64.bat" set "VCVARS=%%e\VC\Auxiliary\Build\vcvars64.bat"
if not defined VCVARS (echo Visual Studio with C++ tools not found & exit /b 1)
set "PATH=%PATH%;%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
call "%VCVARS%" >nul || exit /b 1
:build
if not exist build mkdir build
cl /nologo /std:c++20 /EHsc /O2 /MT /W4 /wd4324 /utf-8 /DUNICODE /D_UNICODE /I. ^
   HunterSkinFix.cpp /LD /Fo"build\\" /Fe"build\HunterSkinFix.dll" ^
   /link kernel32.lib || exit /b 1
echo built build\HunterSkinFix.dll
