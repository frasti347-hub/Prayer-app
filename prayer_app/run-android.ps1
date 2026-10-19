param(
    [string]$DeviceId,
    [string]$EmulatorId = 'Pixel_API_36'
)

$ErrorActionPreference = 'Stop'
$projectRoot = $PSScriptRoot
$flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
if ($flutterCommand) {
    $flutter = $flutterCommand.Source
} else {
    $flutterRoot = [Environment]::GetEnvironmentVariable('FLUTTER_ROOT', 'User')
    if (!$flutterRoot -or !(Test-Path -LiteralPath "$flutterRoot\bin\flutter.bat")) {
        throw 'Flutter was not found. Install Flutter and reopen your terminal.'
    }
    $flutter = "$flutterRoot\bin\flutter.bat"
}

if (!(Test-Path -LiteralPath "$projectRoot\.env")) {
    throw 'Copy .env.example to .env and configure Supabase before running.'
}

# Limit these flags to this invocation. Android builds do not require the
# Windows desktop plugin symlinks or Windows Developer Mode.
$previousWindows = $env:FLUTTER_WINDOWS
$previousLinux = $env:FLUTTER_LINUX
$env:FLUTTER_WINDOWS = 'false'
$env:FLUTTER_LINUX = 'false'
Push-Location $projectRoot
try {
    if (!$DeviceId) {
        $devices = & $flutter devices --machine
        if ($LASTEXITCODE -ne 0) { throw 'Could not list Flutter devices.' }
        $android = @(foreach ($device in ($devices | ConvertFrom-Json)) {
            if ($device.targetPlatform -like 'android-*' -and $device.isSupported) {
                $device
            }
        })
        if (!$android.Count) {
            Write-Host "Starting Android emulator $EmulatorId..."
            & $flutter emulators --launch $EmulatorId
            if ($LASTEXITCODE -ne 0) {
                throw 'Could not start the emulator. Connect a phone or check flutter emulators.'
            }
            $deadline = (Get-Date).AddMinutes(3)
            do {
                Start-Sleep -Seconds 3
                $devices = & $flutter devices --machine
                if ($LASTEXITCODE -ne 0) { throw 'Could not list Flutter devices.' }
                $android = @(foreach ($device in ($devices | ConvertFrom-Json)) {
                    if ($device.targetPlatform -like 'android-*' -and $device.isSupported) {
                        $device
                    }
                })
            } while (!$android.Count -and (Get-Date) -lt $deadline)
            if (!$android.Count) { throw 'The emulator did not become available within three minutes.' }
        }
        if ($android.Count -gt 1) {
            $ids = ($android | ForEach-Object { $_.id }) -join ', '
            throw "Multiple Android devices are connected. Run again with -DeviceId. Available IDs: $ids"
        }
        $DeviceId = $android[0].id
    }

    # Kotlin's incremental cache cannot relativize C: package sources against
    # a D: project. Forward the setting directly to this Gradle invocation.
    & $flutter run -d $DeviceId --dart-define-from-file=.env --android-project-arg=kotlin.incremental=false
    $runExitCode = $LASTEXITCODE
} finally {
    Pop-Location
    $env:FLUTTER_WINDOWS = $previousWindows
    $env:FLUTTER_LINUX = $previousLinux
}
exit $runExitCode
