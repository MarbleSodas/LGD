<#
.SYNOPSIS
Launch Kohya sd-scripts SD 3.5 Medium LoRA fine-tuning for LGD.

.PARAMETER Preset
Training config preset: standard (AdamW8bit r16), prodigy (auto-LR r16), or highcap (AdamW8bit r32).

.PARAMETER DatasetDir
Directory containing dataset_config.toml and images/ (default: C:\ai-studio\datasets\lgd_pastel_v1).

.PARAMETER PrepareDataset
Run prepare_lora_dataset.py before launching training.

.PARAMETER OutputName
Optional override for the saved LoRA filename stem.

.PARAMETER DryRun
Validate paths and print the exact accelerate command without running GPU training.
#>
[CmdletBinding()]
param(
    [ValidateSet("standard", "prodigy", "highcap")]
    [string]$Preset = "standard",
    [string]$DatasetDir = "C:\ai-studio\datasets\lgd_pastel_v1",
    [string]$ModelsRoot = "C:\ai-studio\models",
    [string]$KohyaRoot = "C:\ai-studio\kohya_ss",
    [switch]$PrepareDataset,
    [string]$OutputName = "",
    [int]$BlocksToSwap = -1,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$configMap = @{
    "standard" = (Join-Path $scriptDir "configs\sd35m_pastel_style.toml")
    "prodigy"  = (Join-Path $scriptDir "configs\sd35m_pastel_style_prodigy.toml")
    "highcap"  = (Join-Path $scriptDir "configs\sd35m_pastel_style_highcap.toml")
}

$configPath = $configMap[$Preset]
$kohyaPython = Join-Path $KohyaRoot ".venv\Scripts\python.exe"
$accelerateExe = Join-Path $KohyaRoot ".venv\Scripts\accelerate.exe"
$trainScript = Join-Path $KohyaRoot "sd-scripts\sd3_train_network.py"
$ckptPath = Join-Path $ModelsRoot "checkpoints\sd3.5_medium_dit_vae.safetensors"
$clipLPath = Join-Path $ModelsRoot "text_encoders\clip_l.safetensors"
$clipGPath = Join-Path $ModelsRoot "text_encoders\clip_g.safetensors"
$t5Path = Join-Path $ModelsRoot "text_encoders\t5xxl_fp8_e4m3fn.safetensors"
$datasetToml = Join-Path $DatasetDir "dataset_config.toml"

if ($PrepareDataset) {
    $prepScript = Join-Path $scriptDir "prepare_lora_dataset.py"
    Write-Host "Preparing curated LoRA dataset at $DatasetDir..." -ForegroundColor Cyan
    if (-not $DryRun) {
        & python $prepScript --output-dir $DatasetDir
        if ($LASTEXITCODE -ne 0) {
            throw "prepare_lora_dataset.py failed."
        }
    } else {
        Write-Host "[DryRun] Would run: python `"$prepScript`" --output-dir `"$DatasetDir`""
    }
}

Write-Host "=== SD 3.5 Medium LoRA Preflight ($Preset) ===" -ForegroundColor Cyan
$checks = @(
    @{ Label = "Config TOML";       Path = $configPath;    Required = $true },
    @{ Label = "Kohya Python";      Path = $kohyaPython;   Required = $true },
    @{ Label = "Accelerate CLI";    Path = $accelerateExe; Required = $true },
    @{ Label = "sd3_train_network"; Path = $trainScript;   Required = $true },
    @{ Label = "Dataset TOML";      Path = $datasetToml;   Required = $true },
    @{ Label = "SD 3.5 DiT+VAE";    Path = $ckptPath;      Required = (-not $DryRun) },
    @{ Label = "CLIP-L encoder";    Path = $clipLPath;     Required = (-not $DryRun) },
    @{ Label = "CLIP-G encoder";    Path = $clipGPath;     Required = (-not $DryRun) },
    @{ Label = "Unscaled T5-XXL";   Path = $t5Path;        Required = (-not $DryRun) }
)

$missingRequired = @()
foreach ($c in $checks) {
    $ok = Test-Path $c.Path
    $tag = if ($ok) { "OK" } elseif ($c.Required) { "MISSING" } else { "MISSING (download/split needed)" }
    $color = if ($ok) { "Green" } elseif ($c.Required) { "Red" } else { "Yellow" }
    Write-Host ("[{0}] {1}: {2}" -f $tag, $c.Label, $c.Path) -ForegroundColor $color
    if (-not $ok -and $c.Required) {
        $missingRequired += $c.Path
    }
}

if ($missingRequired.Count -gt 0) {
    throw "Missing required files:`n - $($missingRequired -join "`n - ")`nRun download_sd35_models.ps1, split_sd35_for_kohya.py, and/or prepare_lora_dataset.py first."
}

$cmdArgs = @(
    "launch",
    "--num_cpu_threads_per_process", "1",
    "--mixed_precision", "bf16",
    $trainScript,
    "--config_file", $configPath,
    "--dataset_config", $datasetToml
)
if ($OutputName -ne "") {
    $cmdArgs += @("--output_name", $OutputName)
}
if ($BlocksToSwap -ge 0) {
    $cmdArgs += @("--blocks_to_swap", "$BlocksToSwap")
}

Write-Host "`nCommand:" -ForegroundColor Cyan
Write-Host ("`"$accelerateExe`" " + ($cmdArgs | ForEach-Object { if ($_ -match "\s") { "`"$_`"" } else { $_ } } | Join-String -Separator " "))

if ($DryRun) {
    Write-Host "`n[DryRun] Preflight complete. No training started." -ForegroundColor Yellow
    exit 0
}

New-Item -ItemType Directory -Force -Path "C:\ai-studio\models\loras" | Out-Null
New-Item -ItemType Directory -Force -Path "C:\ai-studio\logs\sd35_lora" | Out-Null

$env:PYTORCH_CUDA_ALLOC_CONF = "expandable_segments:True"
Push-Location (Join-Path $KohyaRoot "sd-scripts")
try {
    & $accelerateExe @cmdArgs
    if ($LASTEXITCODE -ne 0) {
        throw "SD 3.5 LoRA training exited with code $LASTEXITCODE"
    }
} finally {
    Pop-Location
}

Write-Host "SD 3.5 LoRA training complete." -ForegroundColor Green
