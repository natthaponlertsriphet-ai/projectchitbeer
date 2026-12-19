@echo off
if not exist "pubspec.yaml" (
    if exist "worktime_mobile\pubspec.yaml" (
        pushd worktime_mobile
        "C:\flutter\bin\flutter.bat" %*
        set EXITCODE=%errorlevel%
        popd
        exit /b %EXITCODE%
    )
)
"C:\flutter\bin\flutter.bat" %*
