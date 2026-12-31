param(
 [Parameter(Mandatory=$true)][string]$Baseline,
 [Parameter(Mandatory=$true)][string]$Candidate
)
$ErrorActionPreference='Stop'
$base=(Resolve-Path -LiteralPath $Baseline).Path
$candidate=(Resolve-Path -LiteralPath $Candidate).Path
$files=@(Get-ChildItem -LiteralPath "$base\src\Server" -File -Recurse)+@(Get-ChildItem -LiteralPath "$base\src\Shared" -File -Recurse)
foreach($file in $files){
 $relative=$file.FullName.Substring($base.Length).TrimStart('\')
 $target=Join-Path $candidate $relative
 if(-not (Test-Path -LiteralPath $target -PathType Leaf)){throw "MISSING $relative"}
 if((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash){throw "AUTHORITY DIFF $relative"}
}
$baselineServer=@(Get-ChildItem -LiteralPath "$base\src\Server" -File -Recurse).Count
$candidateServer=@(Get-ChildItem -LiteralPath "$candidate\src\Server" -File -Recurse).Count
if($baselineServer -ne $candidateServer){throw 'SERVER FILE COUNT CHANGED'}
Write-Output "PASS $($files.Count) pre-existing Server/Shared files byte identical; no new server module"
