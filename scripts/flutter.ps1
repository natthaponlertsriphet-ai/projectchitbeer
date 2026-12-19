if (-not (Test-Path "pubspec.yaml") -and (Test-Path "worktime_mobile\pubspec.yaml")) {
    Push-Location worktime_mobile
    try {
        & "C:\flutter\bin\flutter.bat" $args
    } finally {
        Pop-Location
    }
} else {
    & "C:\flutter\bin\flutter.bat" $args
}
