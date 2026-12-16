param(
    [string]$GodotPath = "",
    [switch]$Quick
)

$ErrorActionPreference = "Continue"
$ProjectRoot = Split-Path -Parent $PSScriptRoot

function Resolve-GodotExecutable {
    param([string]$ExplicitPath)
    if ($ExplicitPath -and (Test-Path $ExplicitPath)) {
        return $ExplicitPath
    }
    if ($env:GODOT_EXE -and (Test-Path $env:GODOT_EXE)) {
        return $env:GODOT_EXE
    }
    $candidates = @(
        "C:\Users\Oyama\Desktop\Godot_v4.8-stable_win64_console.exe",
        "C:\Users\Oyama\Desktop\Godot_v4.7.2-stable_win64_console.exe",
        (Join-Path $ProjectRoot "..\Godot_v4.7.2-stable_win64_console.exe"),
        (Join-Path $ProjectRoot "..\Godot_v4.8-stable_win64_console.exe")
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return (Resolve-Path $c).Path }
    }
    $cmd = Get-Command "godot" -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    throw "Godot console executable not found. Pass -GodotPath or set GODOT_EXE."
}

$GodotExe = Resolve-GodotExecutable -ExplicitPath $GodotPath
Write-Host ("Godot: " + $GodotExe)

$coreScripts = @(
    "res://tools/validate_map_2_0.gd",
    "res://tools/verify_gta6_systems.gd",
    "res://tools/verify_gta_upgrade.gd",
    "res://tools/verify_cutscenes.gd",
    "res://tools/verify_weapons.gd",
    "res://tools/verify_chapter1_and_safehouse.gd",
    "res://tools/verify_chapter2.gd",
    "res://tools/verify_chapter3_and_fixes.gd",
    "res://tools/verify_chapter4_and_fixes.gd"
)

$extraScripts = @(
    "res://tools/verify_stage1_foundation.gd",
    "res://tools/verify_bugfixes_6.gd",
    "res://tools/verify_vehicle_damage.gd"
)

$scripts = if ($Quick) { $coreScripts } else { $coreScripts + $extraScripts }

$results = @()
Push-Location $ProjectRoot
try {
    foreach ($script in $scripts) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        Write-Host ("`n=== RUN: " + $script + " ===")
        $output = ((& $GodotExe --headless --path . --script $script 2>&1) | ForEach-Object { $_.ToString() }) -join "`n"
        $exitCode = $LASTEXITCODE
        $sw.Stop()

        $leakedObj = 0
        $leakedRes = 0
        if ($output -match "(\d+)\s+ObjectDB instances (?:were )?leaked") {
            $leakedObj = [int]$Matches[1]
        }
        if ($output -match "(\d+)\s+resources? still in use at exit") {
            $leakedRes = [int]$Matches[1]
        }
        $scriptErrors = ([regex]::Matches($output, "SCRIPT ERROR:")).Count
        $engineErrors = ([regex]::Matches($output, "(?m)^ERROR:")).Count

        $status = if ($exitCode -eq 0 -and $scriptErrors -eq 0) { "PASS" } else { "FAIL" }
        Write-Host ("Result: " + $status + " (exit=" + $exitCode + ", time=" + [math]::Round($sw.Elapsed.TotalSeconds, 1) + "s, obj_leak=" + $leakedObj + ", res_leak=" + $leakedRes + ", script_err=" + $scriptErrors + ", err=" + $engineErrors + ")")

        if ($status -ne "PASS") {
            Write-Host "--- TAIL OUTPUT ---"
            ($output -split "`r?`n" | Select-Object -Last 25) | ForEach-Object { Write-Host $_ }
        }

        $results += [PSCustomObject]@{
            Script    = ($script -replace "res://tools/", "")
            Status    = $status
            Exit      = $exitCode
            Sec       = [math]::Round($sw.Elapsed.TotalSeconds, 1)
            ObjLeak   = $leakedObj
            ResLeak   = $leakedRes
            ScriptErr = $scriptErrors
            EngineErr = $engineErrors
        }
    }
} finally {
    Pop-Location
}

Write-Host "`n=== SMOKE SUITE SUMMARY ==="
$results | Format-Table -AutoSize

$failed = ($results | Where-Object { $_.Status -ne "PASS" }).Count
if ($failed -gt 0) {
    exit 1
}
exit 0
