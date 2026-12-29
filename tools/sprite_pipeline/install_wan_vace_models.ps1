[CmdletBinding()]
param(
	[string]$LabRoot = $(if ($env:LGD_SPRITE_LAB) { $env:LGD_SPRITE_LAB } else { Join-Path $env:USERPROFILE "AI\LGD-SpriteLab" })
)

$ErrorActionPreference = "Stop"
$comfyRoot = Join-Path $LabRoot "ComfyUI"
if (-not (Test-Path -LiteralPath (Join-Path $comfyRoot "main.py"))) {
	throw "ComfyUI was not found at $comfyRoot"
}

$revision = "06e001fc51048fb03433a6fb25334de7836704a5"
$repository = "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/$revision/split_files"
$models = @(
	@{
		RelativePath = "models\diffusion_models\wan2.1_vace_1.3B_fp16.safetensors"
		Url = "$repository/diffusion_models/wan2.1_vace_1.3B_fp16.safetensors"
		Bytes = 4309519800
		Sha256 = "640ccc0577e6a5d4bb15cd91b11b699ef914fc55f126c5a1c544e152130784f2"
	},
	@{
		RelativePath = "models\text_encoders\umt5_xxl_fp8_e4m3fn_scaled.safetensors"
		Url = "$repository/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
		Bytes = 6735906897
		Sha256 = "c3355d30191f1f066b26d93fba017ae9809dce6c627dda5f6a66eaa651204f68"
	},
	@{
		RelativePath = "models\vae\wan_2.1_vae.safetensors"
		Url = "$repository/vae/wan_2.1_vae.safetensors"
		Bytes = 253815318
		Sha256 = "2fc39d31359a4b0a64f55876d8ff7fa8d780956ae2cb13463b0223e15148976b"
	}
)

function Test-ModelFile {
	param(
		[string]$Path,
		[long]$ExpectedBytes,
		[string]$ExpectedSha256
	)
	if (-not (Test-Path -LiteralPath $Path)) {
		return $false
	}
	$item = Get-Item -LiteralPath $Path
	if ($item.Length -ne $ExpectedBytes) {
		return $false
	}
	$actualHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
	return $actualHash -eq $ExpectedSha256
}

foreach ($model in $models) {
	$destination = Join-Path $comfyRoot $model.RelativePath
	$destinationDirectory = Split-Path -Parent $destination
	New-Item -ItemType Directory -Path $destinationDirectory -Force | Out-Null

	if (Test-ModelFile -Path $destination -ExpectedBytes $model.Bytes -ExpectedSha256 $model.Sha256) {
		Write-Host "Verified existing model: $destination"
		continue
	}
	if (Test-Path -LiteralPath $destination) {
		throw "Existing model failed size or SHA-256 validation: $destination"
	}

	$partial = "$destination.partial"
	Write-Host "Downloading $($model.Url)"
	& curl.exe --fail --location --retry 5 --retry-delay 5 --continue-at - --output $partial $model.Url
	if ($LASTEXITCODE -ne 0) {
		throw "Download failed; resumable partial file remains at $partial"
	}
	if (-not (Test-ModelFile -Path $partial -ExpectedBytes $model.Bytes -ExpectedSha256 $model.Sha256)) {
		throw "Downloaded file failed size or SHA-256 validation: $partial"
	}
	Move-Item -LiteralPath $partial -Destination $destination
	Write-Host "Installed and verified: $destination"
}

Write-Host "Wan2.1-VACE 1.3B model stack is installed and verified."
