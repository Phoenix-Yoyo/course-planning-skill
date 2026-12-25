<#
.SYNOPSIS
  從國立臺北科技大學官網課程系統抓取指定「班級／課群」的開課清單（含 6 碼課號、7 碼課程代碼、學分、時數、時段、教室、人數、撤選與備註）。
  僅存取公開、免登入之官方課表頁（aps.ntut.edu.tw）。

.EXAMPLE
  pwsh -NoProfile -File ntut_fetch_official.ps1 -Year 114 -Sem 1 -Classes '電機一甲,電子二甲'
  pwsh -NoProfile -File ntut_fetch_official.ps1 -Year 114 -Sem 1 -Classes '博雅課程(一),體育專項(一)' -Sections '300001,300002'
  pwsh -NoProfile -File ntut_fetch_official.ps1 -Year 114 -Sem 1 -Classes '*' -Depts '10,14,31' -Sections '300003,1416019'
  pwsh -NoProfile -File ntut_fetch_official.ps1 -Year 114 -Sem 1 -Classes '電機一甲' -Json

.PARAMETER Classes   班級或課群名稱（子字串比對）；傳 '*' 表示掃描目標單位下的全部班級／課群。
                     在 -File 模式下建議使用單一逗號分隔字串（例如 '電機一甲,電子二甲'）。
.PARAMETER Sections  只輸出指定的 6 碼學期課號（id）或 7 碼科目代碼（code）（可省略；建議使用單一逗號分隔字串）。
.PARAMETER Depts     只掃描指定的單位代碼（例如 10=體育室,14=通識中心,30=機械,31=電機,36=電子,59=資工）；
                     省略則掃描全部單位。
.PARAMETER Json      以 JSON 陣列格式輸出。

注意：需要網路連線。若在受限沙盒內發生 DNS 失敗，須經使用者同意後再於可連網環境執行。
#>
param(
  [Parameter(Mandatory)][string]$Year,
  [Parameter(Mandatory)][string]$Sem,
  [Parameter(Mandatory)][string[]]$Classes,
  [string[]]$Sections,
  [string[]]$Depts,
  [switch]$Json
)
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
# -File 模式下陣列參數不可靠：一律允許以逗號分隔的單一字串傳入並自動修剪空白
$Classes = @($Classes | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($Sections) { $Sections = @($Sections | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
if ($Depts) { $Depts = @($Depts | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
$base = 'https://aps.ntut.edu.tw/course/tw/'

function Get-Page([string]$u) {
  $lastErr = ''
  for ($i = 0; $i -lt 3; $i++) {
    try { return (Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 ($base + $u)) } catch {
      $lastErr = $_.Exception.Message
      Start-Sleep -Seconds 1
    }
  }
  throw "無法取得 $u（$lastErr）"
}
function Strip-Html([string]$s) {
  $decoded = [System.Net.WebUtility]::HtmlDecode(($s -replace '<[^>]+>', ' '))
  return ($decoded -replace [char]0x00A0, ' ' -replace '　', ' ' -replace '\s+', ' ').Trim()
}

# 1) 單位清單
$top = Get-Page "Subj.jsp?format=-2&year=$Year&sem=$Sem"
$deptCodes = $top.Links | ForEach-Object { if ($_.href -match 'format=-3.*code=([^&]+)') { $Matches[1] } } | Select-Object -Unique
if ($Depts) { $deptCodes = $deptCodes | Where-Object { $Depts -contains $_ } }

# 2) 各單位的班級／課群連結
$targets = @{}
foreach ($d in $deptCodes) {
  $page = Get-Page "Subj.jsp?format=-3&year=$Year&sem=$Sem&code=$d"
  foreach ($l in $page.Links) {
    if ($l.href -match 'format=-4') {
      $name = Strip-Html $l.outerHTML
      foreach ($c in $Classes) { if ($c -eq '*' -or $name.Contains($c)) { $targets[$l.href] = $name } }
    }
  }
}
if ($targets.Count -eq 0) {
  if ($Json) { '[]' } else { Write-Warning '找不到符合的班級／課群名稱' }
  return
}

# 3) 解析課程列
$rows = @(foreach ($kv in $targets.GetEnumerator()) {
  $p = Get-Page $kv.Key
  foreach ($tr in ($p.Content -split '(?i)<tr[^>]*>')) {
    $cells = ($tr -split '(?i)<td[^>]*>') | Select-Object -Skip 1
    if ($cells.Count -lt 17) { continue }
    $c = $cells | ForEach-Object { Strip-Html $_ }
    if ($c[0] -notmatch '^\d{6}$') { continue }
    $subjCode = if ($cells[1] -match '(?i)Curr\.jsp\?[^"''>]*code=([A-Za-z0-9]+)') { $Matches[1] } else { '' }
    $days = @{}
    $dn = '日', '一', '二', '三', '四', '五', '六'
    for ($i = 0; $i -lt 7; $i++) { if ($c[7 + $i]) { $days[$dn[$i]] = $c[7 + $i] } }
    $slot = if ($days.Count) { ($days.GetEnumerator() | Sort-Object { [array]::IndexOf($dn, $_.Key) } | ForEach-Object { "$($_.Key) $($_.Value)" }) -join '、' } else { '' }
    [pscustomobject]@{
      班級     = $kv.Value
      課號     = $c[0]
      課程代碼 = $subjCode
      課程名稱 = $c[1]
      學分     = $c[3]
      時數     = $c[4]
      修別     = $c[5]
      教師     = $c[6]
      時段     = $slot
      教室     = $c[14]
      人數     = $c[15]
      撤選     = $c[16]
      備註     = if ($c.Count -gt 19) { $c[19] } else { '' }
      查詢時間 = (Get-Date -Format 'yyyy-MM-dd HH:mm')
    }
  }
})
if ($Sections) {
  $rows = @($rows | Where-Object { ($Sections -contains $_.課號) -or ($_.課程代碼 -and ($Sections -contains $_.課程代碼)) })
}
if ($Json) {
  ConvertTo-Json -InputObject @($rows) -Depth 3
} else {
  $rows | Format-Table 班級,課號,課程代碼,課程名稱,學分,修別,教師,時段,教室,人數,撤選,備註 -AutoSize -Wrap
}
