<#
.SYNOPSIS
Downloads ungated Stable Diffusion 3.5 FP8/all-in-one weights from Comfy-Org/stable-diffusion-3.5-fp8.

.PARAMETER ModelsRoot
Base model directory (default: C:\ai-studio\models).

.PARAMETER IncludeLarge
Also download sd3.5_large_fp8_scaled.safetensors for optional high-detail concept generation.

.PARAMETER DryRun
Print planned downloads and target paths without downloading any files.
#>
[CmdletBinding()]
param(
    [string]$ModelsRoot = "C:\ai-studio\models",
    [string]$KohyaPython = "C:\ai-studio\kohya_ss\.venv\Scripts\python.exe",
    [switch]$IncludeLarge,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$repoId = "Comfy-Org/stable-diffusion-3.5-fp8"
$downloads = @(
    @{
        RepoFile = "sd3.5_medium_incl_clips_t5xxlfp8scaled.safetensors"
        DestPath = (Join-Path $ModelsRoot "checkpoints\sd3.5_medium_incl_clips_t5xxlfp8scaled.safetensors")
        Note     = "All-in-one SD 3.5 Medium (F16 MMDiT + BF16 VAE + CLIP-L/G + scaled FP8 T5-XXL) for ComfyUI inference & Kohya base"
    },
    @{
        RepoFile = "text_encoders/t5xxl_fp8_e4m3fn.safetensors"
        DestPath = (Join-Path $ModelsRoot "text_encoders\t5xxl_fp8_e4m3fn.safetensors")
        Note     = "Unscaled FP8 T5-XXL required by Kohya sd3_train_network.py (avoids ignored scale_weight tensors)"
    }
)

if ($IncludeLarge) {
    $downloads += @{
        RepoFile = "sd3.5_large_fp8_scaled.safetensors"
        DestPath = (Join-Path $ModelsRoot "checkpoints\sd3.5_large_fp8_scaled.safetensors")
        Note     = "Optional SD 3.5 Large FP8 checkpoint for ComfyUI concept exploration"
    }
}

Write-Host "=== SD 3.5 Model Download Plan ($repoId) ===" -ForegroundColor Cyan
foreach ($item in $downloads) {
    $exists = Test-Path $item.DestPath
    $state = if ($exists) { "EXISTS" } else { "MISSING" }
    Write-Host "[$state] $($item.RepoFile) -> $($item.DestPath)"
    Write-Host "         $($item.Note)"
}

if ($DryRun) {
    Write-Host "[DryRun] Skipping download and header verification." -ForegroundColor Yellow
    exit 0
}

if (-not (Test-Path $KohyaPython)) {
    throw "Kohya Python interpreter not found: $KohyaPython"
}

foreach ($item in $downloads) {
    $destDir = Split-Path -Parent $item.DestPath
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null

    if (Test-Path $item.DestPath) {
        Write-Host "Already present, verifying header: $($item.DestPath)" -ForegroundColor Green
        continue
    }

    Write-Host "Downloading $($item.RepoFile)..." -ForegroundColor Cyan
    $pyCode = @"
import os, shutil
from huggingface_hub import hf_hub_download
path = hf_hub_download(repo_id=r"$repoId", filename=r"$($item.RepoFile)")
dest = r"$($item.DestPath)"
os.makedirs(os.path.dirname(dest), exist_ok=True)
shutil.copy2(path, dest)
print("Saved:", dest, os.path.getsize(dest), "bytes")
"@
    & $KohyaPython -c $pyCode
    if ($LASTEXITCODE -ne 0) {
        throw "Failed downloading $($item.RepoFile)"
    }
}

Write-Host "Extracting clean standalone DiT+VAE, CLIP-L, and CLIP-G files for Kohya sd-scripts..." -ForegroundColor Cyan
$splitScript = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "split_sd35_for_kohya.py"
& $KohyaPython $splitScript --models-root $ModelsRoot
if ($LASTEXITCODE -ne 0) {
    throw "Failed splitting SD 3.5 Medium checkpoint for Kohya."
}

Write-Host "Verifying downloaded safetensors headers..." -ForegroundColor Cyan
$verifyScript = Join-Path (Split-Path -Parent $ModelsRoot) "scripts\verify-models.py"
if (Test-Path $verifyScript) {
    & $KohyaPython $verifyScript
    if ($LASTEXITCODE -ne 0) {
        throw "Model verification reported an issue."
    }
} else {
    Write-Host "verify-models.py not found at $verifyScript; running basic header check."
    $pathsJson = ($downloads | ForEach-Object { $_.DestPath }) | ConvertTo-Json -Compress
    & $KohyaPython -c "import json, os, struct; paths = json.loads(r'$pathsJson'); paths = [paths] if isinstance(paths, str) else paths; [print('OK', p, os.path.getsize(p)) for p in paths if struct.unpack('<Q', open(p,'rb').read(8))[0] > 0]"
}

Write-Host "SD 3.5 model setup complete." -ForegroundColor Green
