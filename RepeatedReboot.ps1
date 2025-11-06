# RepeatedReboot.ps1
# Automated reboot test script
# Works from any directory. Run as Administrator.

# --- Dynamic paths ---
$ScriptPath = $MyInvocation.MyCommand.Definition
$ScriptDir  = Split-Path -Parent $ScriptPath
$StateFile  = Join-Path $ScriptDir "RebootCount.txt"
$ConfigFile = Join-Path $ScriptDir "RebootConfig.txt"
$LogFile    = Join-Path $ScriptDir "RebootLog.txt"

$RegPath    = "HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce"

# --- Initial setup ---
if (!(Test-Path $ConfigFile)) {
    Write-Host "=== Repeated Reboot Test Configuration ===" -ForegroundColor Cyan
    do {
        $inputReboots = Read-Host "Enter number of reboots to perform or Q to quit"
        if ($inputReboots -match "^[Qq]$") {
            Write-Host "❌ Script cancelled by user."
            exit
        }
    } until ($inputReboots -match "^\d+$" -and [int]$inputReboots -gt 0)

    $TargetReboots = [int]$inputReboots
    Set-Content -Path $ConfigFile -Value $TargetReboots
    Write-Host "✅ Number of reboots set to: $TargetReboots`n"
} else {
    $TargetReboots = [int](Get-Content $ConfigFile)
}

# --- Load current counter ---
if (Test-Path $StateFile) {
    $CurrentCount = [int](Get-Content $StateFile)
} else {
    $CurrentCount = 0
}

Write-Host "Current reboot count: $CurrentCount of $TargetReboots"
Write-Host "`n[ P ] Pause   [ R ] Resume   [ Q ] Quit`n" -ForegroundColor Yellow

# --- Check if test is complete ---
if ($CurrentCount -ge $TargetReboots) {
    Write-Host "✅ Completed $TargetReboots reboots. Cleaning up..." -ForegroundColor Green
    Remove-Item $StateFile, $ConfigFile -Force -ErrorAction SilentlyContinue
    Write-Host "Log saved to: $LogFile"
    
    # --- Ask user to display logs ---
    $showLogs = Read-Host "Display logs? (Y/N)"
    if ($showLogs -match "^[Yy]$") {
        if (Test-Path $LogFile) {
            Write-Host "`n--- Displaying Log File: $LogFile ---" -ForegroundColor Cyan
            Get-Content $LogFile
            Write-Host "--- End of Log ---" -ForegroundColor Cyan
        } else {
            Write-Host "Log file not found at $LogFile." -ForegroundColor Red
        }
    }
    Write-Host "`nExiting."
    # --- END ADDED SECTION ---
    
    exit
}

# --- Increment counter ---
$NextCount = $CurrentCount + 1
Set-Content -Path $StateFile -Value $NextCount
Write-Host "`nReboot #$NextCount of $TargetReboots in 10 seconds..." -ForegroundColor Cyan

# --- Key listener function ---
function Wait-KeyPress {
    param(
        [string]$Message = "Press P to pause, R to resume, Q to quit, or wait for reboot..."
    )
    Write-Host "`n$Message"
    $Paused = $false

    $timeout = [datetime]::Now.AddSeconds(10)  # 10 seconds before reboot
    while ([datetime]::Now -lt $timeout) {
        if ($Host.UI.RawUI.KeyAvailable) {
            $key = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown").Character.ToUpper()
            switch ($key) {
                "P" {
                    Write-Host "⏸️  Test paused. Press R to resume or Q to quit." -ForegroundColor Yellow
                    $Paused = $true
                    while ($Paused) {
                        Start-Sleep -Milliseconds 500
                        if ($Host.UI.RawUI.KeyAvailable) {
                            $innerKey = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown").Character.ToUpper()
                            switch ($innerKey) {
                                "R" {
                                    Write-Host "▶️  Test resumed." -ForegroundColor Green
                                    $Paused = $false
                                }
                                "Q" {
                                    Write-Host "❌ Test stopped by user." -ForegroundColor Red
                                    exit
                                }
                            }
                        }
                    }
                }
                "Q" {
                    Write-Host "❌ Test stopped by user." -ForegroundColor Red
                    exit
                }
            }
        }
        Start-Sleep -Milliseconds 200
    }
}

# --- Wait for user input before reboot ---
Wait-KeyPress

# --- Add RunOnce registry key to re-launch after reboot ---
$Command = "powershell.exe -ExecutionPolicy Bypass -File `"$ScriptPath`""
Set-ItemProperty -Path $RegPath -Name "AutoRebootTest" -Value $Command

# --- Log reboot timestamp ---
Add-Content $LogFile "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - Reboot #$NextCount"

# --- Trigger reboot ---
Restart-Computer -Force