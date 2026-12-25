@rem asmgz
@rem Copyright (c) 2027 Tine Samir
@rem MIT License
@echo off
setlocal EnableExtensions
for %%I in ("%~dp0..") do set "ROOT=%%~fI"
cd /d "%ROOT%"

set "TARGET_ARG=%TARGET%"

:parse_args
if "%~1"=="" goto parse_done
set "ARG=%~1"
if /i "%ARG%"=="--help" goto print_help
if /i "%ARG%"=="-h" goto print_help
if /i "%ARG%"=="--target" goto opt_target
if /i "%ARG:~0,9%"=="--target=" goto opt_target_eq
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

:print_help
call :usage_text
exit /b 0

:parse_done
if not defined TARGET_ARG goto detect_target
goto have_target

:detect_target
set "TARGET_ARG=win64"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "TARGET_ARG=winarm64"
if /i "%PROCESSOR_ARCHITEW6432%"=="ARM64" set "TARGET_ARG=winarm64"
if /i "%PROCESSOR_ARCHITECTURE%"=="x86" if not defined PROCESSOR_ARCHITEW6432 set "TARGET_ARG=win32"

:have_target
if /i "%TARGET_ARG%"=="win64" goto target_ok
if /i "%TARGET_ARG%"=="win32" goto target_ok
if /i "%TARGET_ARG%"=="winarm64" goto target_ok
goto error_bad_target

:target_ok
if /i "%TARGET_ARG%"=="win64" set "CMAKE_ARCH=x64"
if /i "%TARGET_ARG%"=="win32" set "CMAKE_ARCH=Win32"
if /i "%TARGET_ARG%"=="winarm64" set "CMAKE_ARCH=ARM64"
set "ASMGZ_LIB=%ROOT%\build\%TARGET_ARG%\libasmgz.lib"

if defined ASMGZ_BENCH_DIR (
    set "BENCH_DIR=%ASMGZ_BENCH_DIR%\%TARGET_ARG%"
) else (
    set "BENCH_DIR=%ROOT%\build\bench-%TARGET_ARG%"
)
set "ZLIB_VER=1.3.1"
set "ZLIB_NG_VER=2.3.3"
set "MINIZ_VER=3.0.2"
set "ZLIB_URL=https://github.com/madler/zlib/releases/download/v%ZLIB_VER%/zlib-%ZLIB_VER%.tar.gz"
set "ZLIB_NG_URL=https://github.com/zlib-ng/zlib-ng/archive/refs/tags/%ZLIB_NG_VER%.tar.gz"
set "MINIZ_URL=https://github.com/richgel999/miniz/releases/download/%MINIZ_VER%/miniz-%MINIZ_VER%.zip"
set "ZLIB_TGZ=%BENCH_DIR%\zlib-%ZLIB_VER%.tar.gz"
set "ZLIB_NG_TGZ=%BENCH_DIR%\zlib-ng-%ZLIB_NG_VER%.tar.gz"
set "MINIZ_ZIP=%BENCH_DIR%\miniz-%MINIZ_VER%.zip"
set "ZLIB_DIR=%BENCH_DIR%\zlib-%ZLIB_VER%"
set "ZLIB_BUILD=%BENCH_DIR%\zbuild"
set "ZLIB_NG_DIR=%BENCH_DIR%\zlib-ng-%ZLIB_NG_VER%"
set "ZLIB_NG_BUILD=%BENCH_DIR%\zngbuild"
set "MINIZ_DIR=%BENCH_DIR%\miniz-%MINIZ_VER%"

call :need_tool cl.exe || exit /b 1
call :need_tool cmake.exe || exit /b 1
call :need_tool curl.exe || exit /b 1
call :need_tool tar.exe || exit /b 1

if not exist "%BENCH_DIR%" (
    mkdir "%BENCH_DIR%"
    if errorlevel 1 exit /b 1
)

if not exist "%ZLIB_TGZ%" (
    echo Downloading %ZLIB_URL%
    curl -fsSL --retry 3 -o "%ZLIB_TGZ%.part" "%ZLIB_URL%"
    if errorlevel 1 goto error_download
    move /y "%ZLIB_TGZ%.part" "%ZLIB_TGZ%" >nul
)
if not exist "%ZLIB_NG_TGZ%" (
    echo Downloading %ZLIB_NG_URL%
    curl -fsSL --retry 3 -o "%ZLIB_NG_TGZ%.part" "%ZLIB_NG_URL%"
    if errorlevel 1 goto error_download
    move /y "%ZLIB_NG_TGZ%.part" "%ZLIB_NG_TGZ%" >nul
)
if not exist "%MINIZ_ZIP%" (
    echo Downloading %MINIZ_URL%
    curl -fsSL --retry 3 -o "%MINIZ_ZIP%.part" "%MINIZ_URL%"
    if errorlevel 1 goto error_download
    move /y "%MINIZ_ZIP%.part" "%MINIZ_ZIP%" >nul
)

if not exist "%ZLIB_DIR%\zlib.h" (
    if exist "%ZLIB_DIR%" rmdir /s /q "%ZLIB_DIR%"
    tar -xzf "%ZLIB_TGZ%" -C "%BENCH_DIR%"
    if errorlevel 1 exit /b 1
)

if not exist "%ZLIB_BUILD%\Release\zlibstatic.lib" (
    echo Building zlib %ZLIB_VER%
    if exist "%ZLIB_BUILD%" rmdir /s /q "%ZLIB_BUILD%"
    cmake -S "%ZLIB_DIR%" -B "%ZLIB_BUILD%" -A %CMAKE_ARCH% -DZLIB_BUILD_EXAMPLES=OFF -DBUILD_SHARED_LIBS=OFF
    if errorlevel 1 exit /b 1
    cmake --build "%ZLIB_BUILD%" --config Release
    if errorlevel 1 exit /b 1
)

if not exist "%ZLIB_NG_DIR%\zlib-ng.h.in" (
    if exist "%ZLIB_NG_DIR%" rmdir /s /q "%ZLIB_NG_DIR%"
    tar -xzf "%ZLIB_NG_TGZ%" -C "%BENCH_DIR%"
    if errorlevel 1 exit /b 1
)

if not exist "%ZLIB_NG_BUILD%\Release\zlibstatic-ng.lib" (
    echo Building zlib-ng %ZLIB_NG_VER%
    if exist "%ZLIB_NG_BUILD%" rmdir /s /q "%ZLIB_NG_BUILD%"
    cmake -S "%ZLIB_NG_DIR%" -B "%ZLIB_NG_BUILD%" -A %CMAKE_ARCH% -DZLIB_COMPAT=OFF -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF
    if errorlevel 1 exit /b 1
    cmake --build "%ZLIB_NG_BUILD%" --config Release
    if errorlevel 1 exit /b 1
)

if not exist "%MINIZ_DIR%\miniz.h" (
    if exist "%MINIZ_DIR%" rmdir /s /q "%MINIZ_DIR%"
    mkdir "%MINIZ_DIR%"
    if errorlevel 1 exit /b 1
    tar -xf "%MINIZ_ZIP%" -C "%MINIZ_DIR%"
    if errorlevel 1 exit /b 1
)

if not exist "%MINIZ_DIR%\miniz.obj" (
    echo Building miniz %MINIZ_VER%
    cl /nologo /O2 /c /DMINIZ_NO_ZLIB_COMPATIBLE_NAMES /DMINIZ_NO_ARCHIVE_APIS /DMINIZ_NO_STDIO /I"%MINIZ_DIR%" "%MINIZ_DIR%\miniz.c" /Fo:"%MINIZ_DIR%\miniz.obj"
    if errorlevel 1 exit /b 1
)

echo Building asmgz (%TARGET_ARG%)
call "%ROOT%\build.bat" --target=%TARGET_ARG% --toolchain=msvc
if errorlevel 1 exit /b 1

set "BENCH_BIN=%BENCH_DIR%\bench_asmgz.exe"
echo Compiling benchmark
cl /nologo /O2 /std:c11 /I"%ROOT%\src" /I"%ZLIB_DIR%" /I"%ZLIB_BUILD%" /I"%ZLIB_NG_BUILD%" /I"%ZLIB_NG_DIR%" /I"%MINIZ_DIR%" "%ROOT%\tests\bench.c" "%ROOT%\tests\bench_zlibng.c" "%ASMGZ_LIB%" "%MINIZ_DIR%\miniz.obj" "%ZLIB_BUILD%\Release\zlibstatic.lib" "%ZLIB_NG_BUILD%\Release\zlibstatic-ng.lib" /Fe:"%BENCH_BIN%"
if errorlevel 1 exit /b 1

echo Running benchmark
cd /d "%ROOT%"
"%BENCH_BIN%" "%ROOT%\README.md" "%MINIZ_VER%"
exit /b %errorlevel%

:need_tool
for /f "delims=" %%I in ('where "%~1" 2^>nul') do exit /b 0
echo error: required tool not found in PATH: %~1
echo use an MSVC developer prompt with CMake in PATH
exit /b 1

:usage_text
echo usage: tests\bench.bat [options]
echo(
echo Options:
echo   --target NAME        select target: win64, win32, or winarm64 (default: host target)
echo   --help, -h           print this help
echo(
echo Requires an MSVC developer prompt for the selected target, CMake, curl, and tar.
echo Set ASMGZ_BENCH_DIR to change the download and build directory.
exit /b 0

:error_unknown_option
echo error: unknown option: "%ARG%" (see --help)
exit /b 1

:error_unknown_arg
echo error: unknown argument: "%ARG%" (see --help)
exit /b 1

:error_target_value
echo error: --target needs a value
exit /b 1

:error_bad_target
echo error: unknown target: "%TARGET_ARG%" (use win64, win32, or winarm64)
exit /b 1

:error_download
echo error: download failed
exit /b 1
