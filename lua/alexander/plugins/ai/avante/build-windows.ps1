# Builds Avante's native parts on Windows. lazy.nvim runs this in Avante's plugin folder (see ai/init.lua `build`).
#
# With Rust (cargo) installed: compile from source, as `make` does on macOS/Linux. Avante's own Build.ps1 does the
# work; this script first enters the Visual Studio developer environment, because on Windows on ARM the crates
# ring and aws-lc compile C for aarch64-pc-windows-msvc with clang / clang-cl, which need Visual Studio's INCLUDE and
# LIB settings, and another clang (e.g. LLVM-MinGW) may come first on PATH. Needs Visual Studio (Build Tools) with
# the C++ tools for this processor and, on ARM, the "C++ Clang Compiler for Windows" component.
# Without cargo: Avante's prebuilt download (older than the code this config follows; may lack parts).

$ErrorActionPreference = "Stop"
$pluginDir = (Get-Location).Path

$cargo = Get-Command cargo -ErrorAction SilentlyContinue
if (-not $cargo) {
    Write-Host "cargo not found: using Avante's prebuilt download."
    & (Join-Path $pluginDir "Build.ps1") -BuildFromSource false
    exit $LASTEXITCODE
}

$arch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
$vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
$vs = $null
if (Test-Path $vswhere) {
    $vs = & $vswhere -latest -products * -property installationPath | Select-Object -First 1
}
if ($vs) {
    Import-Module (Join-Path $vs "Common7\Tools\Microsoft.VisualStudio.DevShell.dll")
    try {
        Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -Arch $arch -HostArch $arch | Out-Null
    }
    catch {
        # Older Visual Studio versions don't accept every -HostArch value.
        Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -Arch $arch | Out-Null
    }
    # Visual Studio's own clang first, so cc-rs doesn't pick another clang without the MSVC headers.
    $llvmDir = if ($arch -eq "arm64") { "ARM64" } else { "x64" }
    $llvm = Join-Path $vs "VC\Tools\Llvm\$llvmDir\bin"
    if (Test-Path $llvm) {
        $env:PATH = "$llvm;$env:PATH"
    }
    Write-Host "Visual Studio environment: $vs ($arch)"
}
else {
    Write-Host "Visual Studio not found (vswhere): building without its environment."
}

Set-Location $pluginDir
& (Join-Path $pluginDir "Build.ps1") -BuildFromSource true
$code = $LASTEXITCODE
if ($code -eq 0) {
    # A source build doesn't write lua\.tag; an old one from a prebuilt download would claim a release version.
    Remove-Item (Join-Path $pluginDir "lua\.tag") -ErrorAction SilentlyContinue
}
exit $code
