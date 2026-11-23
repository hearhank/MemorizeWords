# i18n sanity check: empty/identical Chinese branch in tr(...), or raw English UI text
# Usage: powershell -ExecutionPolicy Bypass -File scripts/check-i18n.ps1
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\Words\src\main\ets'
# Form widgets (widget/pages) read data from LocalStorage and have no store/language; tracked separately.
$files = Get-ChildItem -Path $root -Recurse -Filter *.ets | Where-Object { $_.FullName -notmatch '\\widget\\pages\\' }
# Values intentionally identical in both languages: brand, POS abbreviation, dictionary sample,
# typed confirmation keyword, native language name.
$allowed = @('Memorize', 'n.', 'N/A', 'DELETE', 'English', 'apple',
  'a round fruit with red or green skin', 'I eat an apple every day.')

foreach ($file in $files) {
  $text = Get-Content -Raw -Path $file.FullName
  $lines = Get-Content -Path $file.FullName

  # tr(...) / this.t(...) may span lines
  foreach ($m in [regex]::Matches($text, "(?:this\.t|tr)\s*\(\s*'([^']*)'\s*,\s*'([^']*)'\s*\)")) {
    $en = $m.Groups[1].Value
    $zh = $m.Groups[2].Value
    if ($allowed -contains $en) { continue }
    $lineNo = ($text.Substring(0, $m.Index) -split "`n").Count
    if ($zh.Trim().Length -eq 0) {
      Write-Output "$($file.Name):$lineNo empty zh branch: $en"
      $script:fail = 1
    } elseif ($zh -eq $en) {
      Write-Output "$($file.Name):$lineNo zh equals en: $en"
      $script:fail = 1
    }
  }

  # template-string variant: this.t(`en ${x}`, `zh ${x}`)
  foreach ($m in [regex]::Matches($text, '(?:this\.t|tr)\s*\(\s*`([^`]*)`\s*,\s*`([^`]*)`')) {
    $en = $m.Groups[1].Value
    $zh = $m.Groups[2].Value
    if ($zh.Trim().Length -eq 0 -or $zh -eq $en) {
      $lineNo = ($text.Substring(0, $m.Index) -split "`n").Count
      Write-Output "$($file.Name):$lineNo template zh missing or identical: $en"
      $script:fail = 1
    }
  }

  for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    $lineNo = $i + 1
    foreach ($m in [regex]::Matches($line, "Text\('([A-Za-z][^']{1,})'\)")) {
      if ($allowed -notcontains $m.Groups[1].Value) {
        Write-Output "$($file.Name):$lineNo hardcoded Text('$($m.Groups[1].Value)')"
        $script:fail = 1
      }
    }
    foreach ($m in [regex]::Matches($line, 'Text\(`([A-Za-z][^`]*)`\)')) {
      Write-Output "$($file.Name):$lineNo hardcoded Text template: $($m.Groups[1].Value)"
      $script:fail = 1
    }
    foreach ($m in [regex]::Matches($line, "label: '([A-Za-z][^']{1,})'")) {
      if ($allowed -notcontains $m.Groups[1].Value) {
        Write-Output "$($file.Name):$lineNo hardcoded label: '$($m.Groups[1].Value)'"
        $script:fail = 1
      }
    }
    foreach ($m in [regex]::Matches($line, "placeholder: '([A-Za-z][^']{1,})'")) {
      if ($allowed -notcontains $m.Groups[1].Value) {
        Write-Output "$($file.Name):$lineNo hardcoded placeholder: '$($m.Groups[1].Value)'"
        $script:fail = 1
      }
    }
    foreach ($m in [regex]::Matches($line, "toast\('([A-Za-z][^']{1,})'")) {
      if ($allowed -notcontains $m.Groups[1].Value) {
        Write-Output "$($file.Name):$lineNo hardcoded toast('$($m.Groups[1].Value)')"
        $script:fail = 1
      }
    }
  }
}

if ($script:fail -eq 1) {
  Write-Output 'i18n check failed'
  exit 1
}
Write-Output 'i18n check passed: no missing Chinese branch or hardcoded English UI text'
exit 0
