@rem asmgz
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
setlocal EnableExtensions
cd /d "%~dp0"

set "TARGET_ARG=%TARGET%"
set "TOOLCHAIN_ARG=%TOOLCHAIN%"
set "FALLBACK=0"
set "CONFIG=0"
set "CLEAN=0"

:parse_args
if "%~1"=="" goto parse_done
set "ARG=%~1"
if /i "%ARG%"=="--fallback" (
    set "FALLBACK=1"
    shift
    goto parse_args
)
if /i "%ARG%"=="--config" (
    set "CONFIG=1"
    shift
    goto parse_args
)
if /i "%ARG%"=="--clean" (
    set "CLEAN=1"
    shift
    goto parse_args
)
if /i "%ARG%"=="--help" goto print_help
if /i "%ARG%"=="-h" goto print_help
if /i "%ARG%"=="--target" goto opt_target
if /i "%ARG:~0,9%"=="--target=" goto opt_target_eq
if /i "%ARG%"=="--toolchain" goto opt_toolchain
if /i "%ARG:~0,12%"=="--toolchain=" goto opt_toolchain_eq
if "%ARG:~0,2%"=="--" goto error_unknown_option
goto error_unknown_arg

:opt_target
if "%~2"=="" goto error_target_value
set "TARGET_ARG=%~2"
shift
shift
goto parse_args

:opt_target_eq
set "TARGET_ARG=%ARG:~9%"
if not defined TARGET_ARG goto error_target_value
shift
goto parse_args

:opt_toolchain
if "%~2"=="" goto error_toolchain_value
set "TOOLCHAIN_ARG=%~2"
shift
shift
goto parse_args

:opt_toolchain_eq
set "TOOLCHAIN_ARG=%ARG:~12%"
if not defined TOOLCHAIN_ARG goto error_toolchain_value
shift
goto parse_args

:print_help
call :usage_text
exit /b 0

:parse_done
if "%CONFIG%"=="1" if "%CLEAN%"=="1" goto error_config_clean
if not defined TOOLCHAIN_ARG set "TOOLCHAIN_ARG=auto"

set "CPU=x64"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "CPU=arm64"
if /i "%PROCESSOR_ARCHITEW6432%"=="ARM64" set "CPU=arm64"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if not defined PROCESSOR_ARCHITEW6432 set "CPU=x86"

if defined TARGET_ARG goto have_target
set "TARGET_ARG=win64"
if /i "%CPU%"=="arm64" set "TARGET_ARG=winarm64"
if /i "%CPU%"=="x86" set "TARGET_ARG=win32"

:have_target
if /i "%TARGET_ARG%"=="win64" goto target_win64
if /i "%TARGET_ARG%"=="win32" goto target_win32
if /i "%TARGET_ARG%"=="winarm64" goto target_winarm64
if /i "%TARGET_ARG%"=="linux-x86_64" goto error_posix_target
if /i "%TARGET_ARG%"=="linux-i686" goto error_posix_target
if /i "%TARGET_ARG%"=="linux-arm64" goto error_posix_target
if /i "%TARGET_ARG%"=="macos-arm64" goto error_posix_target
if /i "%TARGET_ARG%"=="ios-arm64" goto error_posix_target
if /i "%TARGET_ARG%"=="android-arm64" goto error_posix_target
goto error_bad_target

:target_win64
set "TARGET_ARG=win64"
set "OUT=build\win64"
set "SRC=src\win64"
set "TRIPLE=x86_64-w64-windows-gnu"
set "MACHINE=x64"
set "SAFESEH="
set "MSVC_ASM_FLAGS="
goto target_ready

:target_win32
set "TARGET_ARG=win32"
set "OUT=build\win32"
set "SRC=src\win32"
set "TRIPLE=i686-w64-windows-gnu"
set "MACHINE=x86"
set "SAFESEH=/safeseh:no"
set "MSVC_ASM_FLAGS=/coff"
goto target_ready

:target_winarm64
set "TARGET_ARG=winarm64"
set "OUT=build\winarm64"
set "SRC=src\winarm64"
set "TRIPLE="
set "MACHINE=arm64"
set "SAFESEH="
set "MSVC_ASM_FLAGS="
goto target_ready

:target_ready
if /i "%TOOLCHAIN_ARG%"=="auto" goto tc_ok
if /i "%TOOLCHAIN_ARG%"=="msvc" set "TOOLCHAIN_ARG=msvc"
if /i "%TOOLCHAIN_ARG%"=="llvm" set "TOOLCHAIN_ARG=llvm"
if /i "%TOOLCHAIN_ARG%"=="mingw" set "TOOLCHAIN_ARG=mingw"
if /i "%TOOLCHAIN_ARG%"=="gnu" set "TOOLCHAIN_ARG=gnu"
if /i "%TOOLCHAIN_ARG%"=="cc" set "TOOLCHAIN_ARG=cc"
if /i "%TOOLCHAIN_ARG%"=="auto" goto tc_ok
if /i "%TOOLCHAIN_ARG%"=="msvc" goto tc_ok
if /i "%TOOLCHAIN_ARG%"=="llvm" goto tc_ok
if /i "%TOOLCHAIN_ARG%"=="mingw" goto tc_ok
if /i "%TOOLCHAIN_ARG%"=="gnu" goto tc_ok
if /i "%TOOLCHAIN_ARG%"=="cc" goto tc_ok
goto error_bad_toolchain

:tc_ok
if /i "%TOOLCHAIN_ARG%"=="auto" goto compat_ok
if /i "%TARGET_ARG%"=="winarm64" goto compat_winarm64
if /i "%TOOLCHAIN_ARG%"=="msvc" goto compat_ok
if /i "%TOOLCHAIN_ARG%"=="llvm" goto compat_ok
if /i "%TOOLCHAIN_ARG%"=="mingw" goto compat_ok
if /i "%TOOLCHAIN_ARG%"=="gnu" goto error_bad_combo
if /i "%TOOLCHAIN_ARG%"=="cc" goto error_bad_combo
goto error_bad_toolchain

:compat_winarm64
if /i not "%TOOLCHAIN_ARG%"=="msvc" goto error_bad_combo

:compat_ok
if "%CLEAN%"=="1" goto do_clean

if /i not "%TOOLCHAIN_ARG%"=="auto" goto explicit_toolchain
if /i "%TARGET_ARG%"=="winarm64" goto auto_msvc
call :try_msvc
if not errorlevel 1 goto detected
call :try_llvm
if not errorlevel 1 goto detected
call :try_mingw
if not errorlevel 1 goto detected
goto error_no_toolchain

:auto_msvc
call :try_msvc
if not errorlevel 1 goto detected
goto error_no_toolchain

:explicit_toolchain
if /i "%TOOLCHAIN_ARG%"=="msvc" goto explicit_msvc
if /i "%TOOLCHAIN_ARG%"=="llvm" goto explicit_llvm
if /i "%TOOLCHAIN_ARG%"=="mingw" goto explicit_mingw
goto error_bad_toolchain

:explicit_msvc
call :try_msvc
if errorlevel 1 goto error_explicit_tool
goto detected

:explicit_llvm
call :try_llvm
if errorlevel 1 goto error_explicit_tool
goto detected

:explicit_mingw
call :try_mingw
if errorlevel 1 goto error_explicit_tool
goto detected

:detected
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" set "OBJEXT=obj"
if /i not "%TOOLCHAIN_RESOLVED%"=="msvc" set "OBJEXT=o"
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" set "STATIC_LIB=libasmgz.lib"
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" set "IMPLIB=libasmgz.dll.lib"
if /i not "%TOOLCHAIN_RESOLVED%"=="msvc" set "STATIC_LIB=libasmgz.a"
if /i not "%TOOLCHAIN_RESOLVED%"=="msvc" set "IMPLIB=libasmgz.dll.a"
set "OUTPUTS=crc.%OBJEXT% inflate.%OBJEXT% deflate.%OBJEXT% tables.%OBJEXT% %STATIC_LIB% libasmgz.dll %IMPLIB%"
if "%CONFIG%"=="1" goto do_config
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" goto build_msvc
if /i "%TOOLCHAIN_RESOLVED%"=="llvm" goto build_llvm
if /i "%TOOLCHAIN_RESOLVED%"=="mingw" goto build_mingw
goto error_no_toolchain

:do_config
call :config_info
exit /b 0

:do_clean
call :clean_outputs
exit /b 0

:build_msvc
if not exist "%OUT%" (
    mkdir "%OUT%"
    if errorlevel 1 exit /b 1
)
set "MSVC_FB_FLAG="
if "%FALLBACK%"=="1" set "MSVC_FB_FLAG=/DASMGZ_FORCE_CRC_TABLE"
if /i "%TARGET_ARG%"=="winarm64" goto build_msvc_arm64
for %%F in (crc inflate deflate tables) do (
    if exist "%OUT%\%%F.obj" del /q "%OUT%\%%F.obj"
    "%ASM_PATH%" /nologo /c %MSVC_ASM_FLAGS% %ASFLAGS% %MSVC_FB_FLAG% /Fo"%OUT%\%%F.obj" "%SRC%\%%F.asm"
    if errorlevel 1 exit /b 1
)
goto build_msvc_link

:build_msvc_arm64
if "%FALLBACK%"=="1" goto build_msvc_arm64_fb
for %%F in (crc inflate deflate tables) do (
    if exist "%OUT%\%%F.obj" del /q "%OUT%\%%F.obj"
    "%ASM_PATH%" -nologo -I "%SRC%" %ASFLAGS% -o "%OUT%\%%F.obj" "%SRC%\%%F.asm"
    if errorlevel 1 exit /b 1
)
goto build_msvc_link

:build_msvc_arm64_fb
for %%F in (crc inflate deflate tables) do (
    if exist "%OUT%\%%F.obj" del /q "%OUT%\%%F.obj"
    "%ASM_PATH%" -nologo -I "%SRC%" %ASFLAGS% -PreDefine "ASMGZ_FORCE_CRC_TABLE SETL {TRUE}" -o "%OUT%\%%F.obj" "%SRC%\%%F.asm"
    if errorlevel 1 exit /b 1
)

:build_msvc_link
for %%L in (%STATIC_LIB% libasmgz.dll %IMPLIB% libasmgz.dll.exp) do (
    if exist "%OUT%\%%L" del /q "%OUT%\%%L"
)
"%AR_PATH%" /nologo /out:"%OUT%\%STATIC_LIB%" "%OUT%\crc.obj" "%OUT%\inflate.obj" "%OUT%\deflate.obj" "%OUT%\tables.obj"
if errorlevel 1 exit /b 1
"%LD_PATH%" /nologo /dll /noentry /nodefaultlib /machine:%MACHINE% %SAFESEH% %LDFLAGS% /out:"%OUT%\libasmgz.dll" /implib:"%OUT%\%IMPLIB%" /def:src\asmgz.def "%OUT%\crc.obj" "%OUT%\inflate.obj" "%OUT%\deflate.obj" "%OUT%\tables.obj"
if errorlevel 1 exit /b 1
if exist "%OUT%\libasmgz.dll.exp" del /q "%OUT%\libasmgz.dll.exp"
echo built %OUT%\%STATIC_LIB%
echo built %OUT%\libasmgz.dll
echo built %OUT%\%IMPLIB%
exit /b 0

:build_llvm
if not exist "%OUT%" (
    mkdir "%OUT%"
    if errorlevel 1 exit /b 1
)
for %%F in (crc inflate deflate tables) do (
    if exist "%OUT%\%%F.o" del /q "%OUT%\%%F.o"
)
if /i "%CC_KIND%"=="clangcl" goto build_llvm_cl
set "LLVM_FB_FLAG="
if "%FALLBACK%"=="1" set "LLVM_FB_FLAG=-Wa,-defsym,ASMGZ_FORCE_CRC_TABLE=1"
for %%F in (crc inflate deflate tables) do (
    "%CC_PATH%" --target=%TRIPLE% %CFLAGS% %ASFLAGS% %LLVM_FB_FLAG% -c "%SRC%\%%F.s" -o "%OUT%\%%F.o"
    if errorlevel 1 exit /b 1
)
goto build_llvm_archive

:build_llvm_cl
set "LLVM_CL_FB_FLAG="
if "%FALLBACK%"=="1" set "LLVM_CL_FB_FLAG=/clang:-Wa,-defsym,ASMGZ_FORCE_CRC_TABLE=1"
for %%F in (crc inflate deflate tables) do (
    "%CC_PATH%" /nologo /c /Fo"%OUT%\%%F.o" /clang:--target=%TRIPLE% %LLVM_CL_FB_FLAG% %CFLAGS% %ASFLAGS% "%SRC%\%%F.s"
    if errorlevel 1 exit /b 1
)

:build_llvm_archive
for %%L in (libasmgz.a libasmgz.dll libasmgz.dll.a) do (
    if exist "%OUT%\%%L" del /q "%OUT%\%%L"
)
"%AR_PATH%" rcs "%OUT%\libasmgz.a" "%OUT%\crc.o" "%OUT%\inflate.o" "%OUT%\deflate.o" "%OUT%\tables.o"
if errorlevel 1 exit /b 1
"%LD_PATH%" /nologo /dll /noentry /nodefaultlib /machine:%MACHINE% %SAFESEH% %LDFLAGS% /out:"%OUT%\libasmgz.dll" /implib:"%OUT%\libasmgz.dll.a" /def:src\asmgz.def "%OUT%\crc.o" "%OUT%\inflate.o" "%OUT%\deflate.o" "%OUT%\tables.o"
if errorlevel 1 exit /b 1
echo built %OUT%\libasmgz.a
echo built %OUT%\libasmgz.dll
echo built %OUT%\libasmgz.dll.a
exit /b 0

:build_mingw
if not exist "%OUT%" (
    mkdir "%OUT%"
    if errorlevel 1 exit /b 1
)
set "MINGW_FB_FLAG="
if "%FALLBACK%"=="1" set "MINGW_FB_FLAG=-Wa,-defsym,ASMGZ_FORCE_CRC_TABLE=1"
for %%F in (crc inflate deflate tables) do (
    if exist "%OUT%\%%F.o" del /q "%OUT%\%%F.o"
    "%CC_PATH%" -c %CFLAGS% %ASFLAGS% %MINGW_FB_FLAG% "%SRC%\%%F.s" -o "%OUT%\%%F.o"
    if errorlevel 1 exit /b 1
)
for %%L in (libasmgz.a libasmgz.dll libasmgz.dll.a) do (
    if exist "%OUT%\%%L" del /q "%OUT%\%%L"
)
"%AR_PATH%" rcs "%OUT%\libasmgz.a" "%OUT%\crc.o" "%OUT%\inflate.o" "%OUT%\deflate.o" "%OUT%\tables.o"
if errorlevel 1 exit /b 1
"%CC_PATH%" -shared -nostdlib -nodefaultlibs %LDFLAGS% -o "%OUT%\libasmgz.dll" "%OUT%\crc.o" "%OUT%\inflate.o" "%OUT%\deflate.o" "%OUT%\tables.o" src\asmgz.def "-Wl,--out-implib,%OUT%\libasmgz.dll.a" -Wl,-e,0
if errorlevel 1 exit /b 1
echo built %OUT%\libasmgz.a
echo built %OUT%\libasmgz.dll
echo built %OUT%\libasmgz.dll.a
exit /b 0

:config_info
echo OS: windows
echo CPU: %CPU%
echo Target: %TARGET_ARG%
echo Toolchain: %TOOLCHAIN_RESOLVED%
if /i "%TOOLCHAIN_RESOLVED%"=="msvc" goto config_msvc
echo Compiler: %CC_PATH%
echo Assembler: (via compiler)
echo Archiver: %AR_PATH%
if /i "%TOOLCHAIN_RESOLVED%"=="llvm" goto config_llvm_ld
echo Linker: (via compiler)
goto config_outputs
:config_llvm_ld
echo Linker: %LD_PATH%
goto config_outputs
:config_msvc
echo Compiler: (not used)
echo Assembler: %ASM_PATH%
echo Archiver: %AR_PATH%
echo Linker: %LD_PATH%
:config_outputs
echo Output dir: %OUT%
echo Outputs: %OUTPUTS%
if "%FALLBACK%"=="1" echo Fallback: yes
if "%FALLBACK%"=="0" echo Fallback: no
exit /b 0

:clean_outputs
for %%F in (crc inflate deflate tables) do (
    if exist "%OUT%\%%F.o" del /q "%OUT%\%%F.o"
    if exist "%OUT%\%%F.obj" del /q "%OUT%\%%F.obj"
)
for %%L in (libasmgz.a libasmgz.lib libasmgz.dll libasmgz.dll.lib libasmgz.dll.a libasmgz.dll.exp) do (
    if exist "%OUT%\%%L" del /q "%OUT%\%%L"
)
exit /b 0

:find_tool
set "TOOL_PATH="
if exist "%~1" set "TOOL_PATH=%~1"
if defined TOOL_PATH exit /b 0
for /f "delims=" %%I in ('where "%~1" 2^>nul') do if not defined TOOL_PATH set "TOOL_PATH=%%I"
if not defined TOOL_PATH exit /b 1
exit /b 0

:try_msvc
set "CC_PATH="
set "AS_PATH="
set "ASM_PATH="
set "AR_PATH="
set "LD_PATH="
set "CC_KIND="
if /i "%TARGET_ARG%"=="winarm64" set "DEF_ASM=armasm64.exe"
if /i "%TARGET_ARG%"=="win64" set "DEF_ASM=ml64.exe"
if /i "%TARGET_ARG%"=="win32" set "DEF_ASM=ml.exe"
if defined AS set "CAND=%AS%"
if not defined AS set "CAND=%DEF_ASM%"
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "ASM_PATH=%TOOL_PATH%"
if defined AR set "CAND=%AR%"
if not defined AR set "CAND=lib.exe"
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "AR_PATH=%TOOL_PATH%"
if defined LD set "CAND=%LD%"
if not defined LD set "CAND=link.exe"
call :find_tool "%CAND%"
if errorlevel 1 exit /b 1
set "LD_PATH=%TOOL_PATH%"
set "TOOLCHAIN_RESOLVED=msvc"
exit /b 0

:try_llvm
set "CC_PATH="
set "AS_PATH="
set "ASM_PATH="
set "AR_PATH="
set "LD_PATH="
set "CC_KIND="
if defined CC goto llvm_cc_override
call :find_tool clang.exe
if not errorlevel 1 goto llvm_cc_found
call :find_tool clang-cl.exe
if not errorlevel 1 goto llvm_cc_found
exit /b 1
:llvm_cc_override
call :find_tool "%CC%"
if errorlevel 1 exit /b 1
:llvm_cc_found
set "CC_PATH=%TOOL_PATH%"
set "CC_EXE="
for %%I in ("%CC_PATH%") do set "CC_EXE=%%~nxI"
if not defined CC_EXE exit /b 1
set "CC_KIND="
echo "%CC_EXE%" | findstr /i /c:"clang-cl" >nul
if not errorlevel 1 set "CC_KIND=clangcl"
if defined CC_KIND goto llvm_kind_ok
echo "%CC_EXE%" | findstr /i /c:"clang" >nul
if not errorlevel 1 set "CC_KIND=clang"
:llvm_kind_ok
if not defined CC_KIND exit /b 1
if defined LD goto llvm_ld_override
call :find_tool lld-link.exe
if not errorlevel 1 goto llvm_ld_found
exit /b 1
:llvm_ld_override
call :find_tool "%LD%"
if errorlevel 1 exit /b 1
:llvm_ld_found
set "LD_PATH=%TOOL_PATH%"
if defined AR goto llvm_ar_override
call :find_tool llvm-ar.exe
if not errorlevel 1 goto llvm_ar_found
call :find_tool ar.exe
if not errorlevel 1 goto llvm_ar_found
exit /b 1
:llvm_ar_override
call :find_tool "%AR%"
if errorlevel 1 exit /b 1
:llvm_ar_found
set "AR_PATH=%TOOL_PATH%"
set "TOOLCHAIN_RESOLVED=llvm"
exit /b 0

:try_mingw
set "CC_PATH="
set "AS_PATH="
set "ASM_PATH="
set "AR_PATH="
set "LD_PATH="
set "CC_KIND="
if /i "%TARGET_ARG%"=="win64" set "MINGW_PREFIX=x86_64-w64-mingw32"
if /i "%TARGET_ARG%"=="win64" set "MINGW_ARCH=x86_64"
if /i not "%TARGET_ARG%"=="win64" set "MINGW_PREFIX=i686-w64-mingw32"
if /i not "%TARGET_ARG%"=="win64" set "MINGW_ARCH=i686"
if defined CC goto mingw_cc_override
set "CAND=%MINGW_PREFIX%-gcc.exe"
call :find_tool "%CAND%"
if not errorlevel 1 goto mingw_cc_found
call :find_tool gcc.exe
if not errorlevel 1 goto mingw_cc_found
exit /b 1
:mingw_cc_override
call :find_tool "%CC%"
if errorlevel 1 exit /b 1
:mingw_cc_found
set "CC_PATH=%TOOL_PATH%"
set "GCC_MACHINE="
for /f "usebackq delims=" %%M in (`""%CC_PATH%" -dumpmachine" 2^>nul`) do set "GCC_MACHINE=%%M"
if not defined GCC_MACHINE exit /b 1
echo %GCC_MACHINE% | findstr /i /c:"mingw" >nul
if errorlevel 1 exit /b 1
echo %GCC_MACHINE% | findstr /i /c:"%MINGW_ARCH%" >nul
if errorlevel 1 exit /b 1
if defined AR goto mingw_ar_override
set "CAND=%MINGW_PREFIX%-ar.exe"
call :find_tool "%CAND%"
if not errorlevel 1 goto mingw_ar_found
call :find_tool ar.exe
if not errorlevel 1 goto mingw_ar_found
exit /b 1
:mingw_ar_override
call :find_tool "%AR%"
if errorlevel 1 exit /b 1
:mingw_ar_found
set "AR_PATH=%TOOL_PATH%"
set "LD_PATH=%CC_PATH%"
set "TOOLCHAIN_RESOLVED=mingw"
exit /b 0

:usage_text
echo usage: build.bat [options]
echo(
echo Options:
echo   --target NAME        select target (default: host target)
echo                        win64, win32, winarm64, linux-x86_64, linux-i686,
echo                        linux-arm64, macos-arm64, ios-arm64, android-arm64
echo   --toolchain NAME     select tool set (default: auto)
echo                        auto, msvc, llvm, mingw, gnu, cc
echo   --fallback           use the CRC byte table (no hardware CRC check)
echo   --config             print detected platform, tools, and outputs
echo   --clean              remove output files for the selected target
echo   --help, -h           print this help
echo(
echo Environment:
echo   CC, AS, AR, LD       override tools used by the selected tool set
echo   ASFLAGS, CFLAGS, LDFLAGS
echo                        add assemble/compile flags or link flags
echo   TARGET, TOOLCHAIN    default values for --target and --toolchain
exit /b 0

:error_unknown_option
echo error: unknown option: "%ARG%" (see --help)
exit /b 1

:error_unknown_arg
echo error: unknown argument: "%ARG%" (positional arguments are not supported; see --help)
exit /b 1

:error_target_value
echo error: --target needs a value
exit /b 1

:error_toolchain_value
echo error: --toolchain needs a value
exit /b 1

:error_config_clean
echo error: --config and --clean cannot be used together
exit /b 1

:error_bad_target
echo error: unknown target: "%TARGET_ARG%" (use win64, win32, or winarm64)
exit /b 1

:error_posix_target
echo error: target "%TARGET_ARG%" uses build.sh on POSIX
exit /b 1

:error_bad_toolchain
echo error: unknown toolchain: "%TOOLCHAIN_ARG%" (use auto, msvc, llvm, mingw, gnu, or cc)
exit /b 1

:error_bad_combo
echo error: toolchain "%TOOLCHAIN_ARG%" is not supported for target "%TARGET_ARG%"
exit /b 1

:error_no_toolchain
echo error: no supported toolchain found for "%TARGET_ARG%" (use --toolchain=NAME)
exit /b 1

:error_explicit_tool
echo error: required tools for "%TOOLCHAIN_ARG%" were not found in PATH
exit /b 1
