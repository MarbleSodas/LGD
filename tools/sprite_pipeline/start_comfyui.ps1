[CmdletBinding()]
param(
	[string]$LabRoot = $(if ($env:LGD_SPRITE_LAB) { $env:LGD_SPRITE_LAB } else { Join-Path $env:USERPROFILE "AI\LGD-SpriteLab" }),
	[int]$Port = 8188,
	[switch]$LowVram
)

$comfyRoot = Join-Path $LabRoot "ComfyUI"
$python = Join-Path $comfyRoot ".venv\Scripts\python.exe"
if (-not (Test-Path -LiteralPath $python)) {
	throw "ComfyUI environment not found at $comfyRoot"
}

$comfyArguments = @(
	(Join-Path $comfyRoot "main.py"),
	"--listen", "127.0.0.1",
	"--port", $Port,
	"--preview-method", "auto"
)
if ($LowVram) {
	$comfyArguments += "--lowvram"
}

& $python @comfyArguments
