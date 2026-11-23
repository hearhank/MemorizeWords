# Run local unit tests and fail on test-level failures.
# hvigor returns BUILD SUCCESSFUL even when some cases fail, so the
# authoritative result is the "Tests run:" summary in test_result.txt.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$hvigor = 'C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat'

if (!(Test-Path $hvigor)) {
  Write-Host "hvigorw not found: $hvigor"
  exit 2
}

$env:DEVECO_SDK_HOME = 'C:\Program Files\Huawei\DevEco Studio\sdk'
$env:JAVA_HOME = 'C:\Program Files\Huawei\DevEco Studio\jbr'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"

$resultFile = Join-Path $root 'Words\.test\default\intermediates\test\coverage_data\test_result.txt'
# 删除旧结果，避免本轮测试被跳过时误读上一次的通过记录
Remove-Item $resultFile -ErrorAction SilentlyContinue

Push-Location $root
try {
  & $hvigor --mode module -p product=default -p module=Words@default -p buildMode=debug test --no-daemon
  $buildExit = $LASTEXITCODE
} finally {
  Pop-Location
}

if (!(Test-Path $resultFile)) {
  Write-Host "test result not found, build exit: $buildExit"
  exit 1
}

$lines = Get-Content $resultFile
$current = ''
$failed = @()
foreach ($line in $lines) {
  if ($line -like 'test=*') {
    $current = $line.Substring(5)
  } elseif ($line -eq 'result=Failure') {
    $failed += $current
  }
}

$summary = $null
foreach ($line in $lines) {
  if ($line -like 'Tests run:*') {
    $summary = $line
  }
}
if ($null -eq $summary) {
  Write-Host "no 'Tests run' summary found"
  exit 1
}

Write-Host $summary
foreach ($name in $failed) {
  Write-Host "FAILED: $name"
}

if ($summary -match 'Failure:\s*0,\s*Error:\s*0' -and $failed.Count -eq 0 -and $buildExit -eq 0) {
  Write-Host 'TESTS PASSED'
  exit 0
}
Write-Host 'TESTS FAILED'
exit 1
