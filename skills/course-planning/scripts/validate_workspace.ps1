<#
.SYNOPSIS
  本機免連網確定性驗證腳本：檢查 course-planning 工作區之 student_profile.json 與 regulations_snapshot.md。
  支援 Schema v3.0（decision_model）並向下相容 Schema v2.0（priority_order）。

.EXAMPLE
  pwsh -NoProfile -File validate_workspace.ps1 -WorkspacePath .
  pwsh -NoProfile -File validate_workspace.ps1 -WorkspacePath examples/sample-workspace -Strict
  pwsh -NoProfile -File validate_workspace.ps1 -WorkspacePath examples/sample-workspace -CheckFreshness -Json

.PARAMETER WorkspacePath   工作區根目錄（預設為目前目錄）。
.PARAMETER ProfilePath     直接指定 student_profile.json 路徑（選填；省略時自動偵測）。
.PARAMETER Strict          將所有 WARNING 視為失敗（結束碼 1），適用於定案前 Gate G5。
.PARAMETER CheckFreshness  強制檢查 regulation_check_policy.last_checked 是否超過 30 天。
.PARAMETER Json            以 JSON 格式輸出驗證結果。
#>
param(
  [string]$WorkspacePath = '.',
  [string]$ProfilePath,
  [switch]$Strict,
  [switch]$CheckFreshness,
  [switch]$Json
)

try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

$errors = [System.Collections.Generic.List[object]]::new()
$warnings = [System.Collections.Generic.List[object]]::new()
$infos = [System.Collections.Generic.List[object]]::new()

$validModes = @('lexicographic', 'tiered', 'weighted', 'pareto')
$validTieBreakPolicies = @('present_options', 'prefer_lower_risk', 'prefer_higher_flexibility')
$validPlanStatuses = @('confirmed', 'provisional', 'draft', 'options_pending', 'blocked')
$validEvidenceTiers = @('OFFICIAL_VERIFIED', 'TRANSCRIPT_VERIFIED', 'TOOL_CACHED', 'HISTORICAL_EST', 'USER_STATED', 'UNVERIFIED')
$validRiskLevels = @('low', 'medium', 'high')
$systemHardConstraints = @('no_time_conflict', 'credit_bounds', 'no_duplicate_passed_course', 'prerequisites_met')
$orderedPeriods = @('0', '1', '2', '3', '4', 'N', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F', 'G')

function Add-Finding {
  param(
    [Parameter(Mandatory)][ValidateSet('ERROR', 'WARN', 'INFO')][string]$Level,
    [Parameter(Mandatory)][string]$Code,
    [Parameter(Mandatory)][string]$Message
  )
  $entry = [pscustomobject]@{
    level   = $Level
    code    = $Code
    message = $Message
  }
  switch ($Level) {
    'ERROR' { $errors.Add($entry) }
    'WARN'  { $warnings.Add($entry) }
    'INFO'  { $infos.Add($entry) }
  }
}

function Test-IsJsonObject {
  param($Obj)
  if ($null -eq $Obj) { return $false }
  return ($Obj -is [System.Management.Automation.PSCustomObject] -or $Obj -is [System.Collections.IDictionary])
}

function Get-Prop {
  param(
    $Obj,
    [Parameter(Mandatory)][string]$Name,
    $Default = $null
  )
  if ($null -eq $Obj) { return $Default }
  if ($Obj -is [System.Collections.IDictionary]) {
    if ($Obj.Contains($Name)) { return $Obj[$Name] }
    return $Default
  }
  $prop = $Obj.PSObject.Properties[$Name]
  if ($null -ne $prop) { return $prop.Value }
  return $Default
}

function Get-ArrayProp {
  param(
    $Obj,
    [Parameter(Mandatory)][string]$Name,
    [string]$Context = ''
  )
  if ($null -eq $Obj) { return ,@() }
  $hasProp = $false
  $val = $null
  if ($Obj -is [System.Collections.IDictionary]) {
    if ($Obj.Contains($Name)) {
      $hasProp = $true
      $val = $Obj[$Name]
    }
  } else {
    $prop = $Obj.PSObject.Properties[$Name]
    if ($null -ne $prop) {
      $hasProp = $true
      $val = $prop.Value
    }
  }
  if (-not $hasProp -or $null -eq $val) { return ,@() }
  if ($val -is [System.Array] -or $val -is [System.Collections.IList]) {
    return ,@($val | Where-Object { $null -ne $_ })
  }
  if (-not [string]::IsNullOrWhiteSpace($Context)) {
    Add-Finding -Level 'ERROR' -Code 'SCHEMA_TYPE' -Message "$Context.$Name 必須為陣列。"
  }
  return ,@()
}

function Test-IsNumeric {
  param($Val)
  if ($null -eq $Val -or $Val -is [bool] -or $Val -is [System.Array] -or (Test-IsJsonObject $Val)) { return $false }
  $d = 0.0
  $ok = [double]::TryParse(
    [string]$Val,
    [System.Globalization.NumberStyles]::Float,
    [System.Globalization.CultureInfo]::InvariantCulture,
    [ref]$d
  )
  return ($ok -and [double]::IsFinite($d))
}

function Test-IsPositiveInt {
  param($Val)
  if (-not (Test-IsNumeric $Val)) { return $false }
  $d = [double]::Parse([string]$Val, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture)
  return ($d -ge 1 -and [Math]::Floor($d) -eq $d)
}

function Test-IsoDate {
  param([string]$Text)
  if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
  if ($Text -notmatch '^\d{4}-\d{2}-\d{2}$') { return $null }
  $dt = [datetime]::MinValue
  if ([datetime]::TryParseExact($Text, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$dt)) {
    return $dt
  }
  return $null
}

function ConvertTo-CanonicalDay {
  param([string]$DayToken)
  if ([string]::IsNullOrWhiteSpace($DayToken)) { return $null }
  switch ($DayToken.Trim().ToLowerInvariant()) {
    '一'        { return 'mon' }
    '二'        { return 'tue' }
    '三'        { return 'wed' }
    '四'        { return 'thu' }
    '五'        { return 'fri' }
    '六'        { return 'sat' }
    '日'        { return 'sun' }
    '天'        { return 'sun' }
    'mon'       { return 'mon' }
    'monday'    { return 'mon' }
    'tue'       { return 'tue' }
    'tues'      { return 'tue' }
    'tuesday'   { return 'tue' }
    'wed'       { return 'wed' }
    'wednesday' { return 'wed' }
    'thu'       { return 'thu' }
    'thur'      { return 'thu' }
    'thurs'     { return 'thu' }
    'thursday'  { return 'thu' }
    'fri'       { return 'fri' }
    'friday'    { return 'fri' }
    'sat'       { return 'sat' }
    'saturday'  { return 'sat' }
    'sun'       { return 'sun' }
    'sunday'    { return 'sun' }
    default     { return $null }
  }
}

function Normalize-PeriodToken {
  param([string]$Token)
  if ([string]::IsNullOrWhiteSpace($Token)) { return '' }
  $t = $Token.Trim().ToUpperInvariant()
  if ($t -match '^0+(\d+)$') { return $Matches[1] }
  return $t
}

function Expand-PeriodToken {
  param([string]$Token)
  $out = [System.Collections.Generic.List[string]]::new()
  if ([string]::IsNullOrWhiteSpace($Token)) { return @() }
  $t = $Token.Trim().ToUpperInvariant()
  if ($t -match '^([A-Z0-9]+)-([A-Z0-9]+)$') {
    $startTok = Normalize-PeriodToken $Matches[1]
    $endTok = Normalize-PeriodToken $Matches[2]
    if ($startTok -match '^\d+$' -and $endTok -match '^\d+$') {
      $a = [int]$startTok
      $b = [int]$endTok
      if ($a -gt $b) { $tmp = $a; $a = $b; $b = $tmp }
      for ($n = $a; $n -le $b; $n++) { $out.Add([string]$n) }
      return @($out)
    }
    $idxA = [array]::IndexOf($orderedPeriods, $startTok)
    $idxB = [array]::IndexOf($orderedPeriods, $endTok)
    if ($idxA -ge 0 -and $idxB -ge 0) {
      if ($idxA -gt $idxB) { $tmp = $idxA; $idxA = $idxB; $idxB = $tmp }
      for ($i = $idxA; $i -le $idxB; $i++) { $out.Add($orderedPeriods[$i]) }
      return @($out)
    }
    return @()
  }
  $norm = Normalize-PeriodToken $t
  if ($norm -match '^[A-Z0-9]{1,2}$') {
    $out.Add($norm)
    return @($out)
  }
  return @()
}

function Test-IsTbaSlot {
  param([string]$SlotText)
  if ([string]::IsNullOrWhiteSpace($SlotText)) { return $true }
  return ($SlotText.Trim() -match '^(未定|待定|無固定時段|TBA|TBD|N/A|無|—|-)$')
}

function Parse-TimeSlots {
  param([string]$SlotText)
  $result = [System.Collections.Generic.List[string]]::new()
  if (Test-IsTbaSlot $SlotText) { return @() }
  $cleaned = $SlotText.Trim()

  # 標準化常見中文前綴、範圍符號與空白
  $cleaned = $cleaned -replace '(星期|禮拜|週|周)', ''
  $cleaned = $cleaned -replace '[第節]', ' '
  $cleaned = $cleaned -replace '[（\(\)）:：]', ' '
  $cleaned = $cleaned -replace '[～~–—]', '-'
  $cleaned = $cleaned -replace '\s*-\s*', '-'

  $dayPattern = '(?i)(?:一|二|三|四|五|六|日|天|\b(?:monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun)\b)'
  $dayMatches = [regex]::Matches($cleaned, $dayPattern)
  if ($dayMatches.Count -eq 0) { return @() }

  $pendingDays = [System.Collections.Generic.List[string]]::new()
  for ($i = 0; $i -lt $dayMatches.Count; $i++) {
    $m = $dayMatches[$i]
    $canonDay = ConvertTo-CanonicalDay $m.Value
    if (-not $canonDay) { continue }
    $startIdx = $m.Index + $m.Length
    $endIdx = if ($i + 1 -lt $dayMatches.Count) { $dayMatches[$i + 1].Index } else { $cleaned.Length }
    $slice = $cleaned.Substring($startIdx, $endIdx - $startIdx)
    $tokens = $slice -split '[,、;；/\s]+'
    $periods = [System.Collections.Generic.List[string]]::new()
    foreach ($tok in $tokens) {
      $t = $tok.Trim()
      if (-not $t) { continue }
      $expanded = @(Expand-PeriodToken $t)
      foreach ($p in $expanded) {
        if (-not $periods.Contains($p)) { $periods.Add($p) }
      }
    }
    if ($periods.Count -eq 0) {
      $pendingDays.Add($canonDay)
    } else {
      $pendingDays.Add($canonDay)
      foreach ($d in $pendingDays) {
        foreach ($p in $periods) {
          $key = "${d}:${p}"
          if (-not $result.Contains($key)) { $result.Add($key) }
        }
      }
      $pendingDays.Clear()
    }
  }
  return @($result)
}

function Normalize-CourseName {
  param([string]$Name)
  if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
  $norm = $Name -replace '（', '(' -replace '）', ')' -replace '　', ' '
  return (($norm -replace '\s+', '').Trim().ToLowerInvariant())
}

function Emit-Result {
  param(
    [string]$SchemaVersion,
    [string]$ResolvedProfile,
    [hashtable]$Summary
  )
  $failed = ($errors.Count -gt 0) -or ($Strict -and $warnings.Count -gt 0)
  $status = if ($failed) { 'FAIL' } else { 'PASS' }

  if ($Json) {
    $payload = [pscustomobject]@{
      status         = $status
      strict         = [bool]$Strict
      schema_version = $SchemaVersion
      profile_path   = $ResolvedProfile
      errors         = @($errors)
      warnings       = @($warnings)
      infos          = @($infos)
      summary        = [pscustomobject]$Summary
    }
    $payload | ConvertTo-Json -Depth 6
  } else {
    Write-Host "=== course-planning 確定性驗證報告 ==="
    Write-Host "狀態: $status | Schema: $SchemaVersion | Profile: $ResolvedProfile"
    if ($Summary.Count -gt 0) {
      Write-Host ("統計: 已修 {0} 學分 / 在修 {1} 學分 / 規劃 {2} 學分 / 決策模式: {3} / 計畫狀態: {4}" -f `
        $Summary.completed_credits, $Summary.in_progress_credits, $Summary.plan_credits, $Summary.decision_mode, $Summary.plan_status)
    }
    foreach ($e in $errors)   { Write-Host "[ERROR] [$($e.code)] $($e.message)" }
    foreach ($w in $warnings) { Write-Host "[WARN]  [$($w.code)] $($w.message)" }
    foreach ($i in $infos)    { Write-Host "[INFO]  [$($i.code)] $($i.message)" }
    Write-Host ("總結: {0} errors, {1} warnings, {2} infos" -f $errors.Count, $warnings.Count, $infos.Count)
  }

  if ($failed) { exit 1 } else { exit 0 }
}

# 0) 解析工作區與 profile 路徑
if (-not (Test-Path -LiteralPath $WorkspacePath -PathType Container)) {
  Add-Finding -Level 'ERROR' -Code 'WORKSPACE' -Message "找不到工作區目錄：$WorkspacePath"
  Emit-Result -SchemaVersion 'unknown' -ResolvedProfile '' -Summary @{}
}
$wsRoot = (Resolve-Path -LiteralPath $WorkspacePath).Path

$resolvedProfilePath = ''
if (-not [string]::IsNullOrWhiteSpace($ProfilePath)) {
  if ([System.IO.Path]::IsPathRooted($ProfilePath)) {
    $resolvedProfilePath = $ProfilePath
  } else {
    $resolvedProfilePath = Join-Path $wsRoot $ProfilePath
  }
} else {
  $defaultProfile = Join-Path $wsRoot '04_規劃文件/student_profile.json'
  if (Test-Path -LiteralPath $defaultProfile) {
    $resolvedProfilePath = $defaultProfile
  } else {
    $found = Get-ChildItem -LiteralPath $wsRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
      $candidate = Join-Path $_.FullName 'student_profile.json'
      if (Test-Path -LiteralPath $candidate) { $candidate }
    } | Select-Object -First 1
    if ($found) { $resolvedProfilePath = $found }
  }
}

if ([string]::IsNullOrWhiteSpace($resolvedProfilePath) -or -not (Test-Path -LiteralPath $resolvedProfilePath)) {
  Add-Finding -Level 'ERROR' -Code 'PROFILE_MISSING' -Message "找不到 student_profile.json（工作區：$wsRoot）"
  Emit-Result -SchemaVersion 'unknown' -ResolvedProfile $resolvedProfilePath -Summary @{}
}

# 1) JSON 語法與 Schema 版本
$profileObj = $null
try {
  $rawJson = Get-Content -LiteralPath $resolvedProfilePath -Raw -Encoding UTF8
  $profileObj = $rawJson | ConvertFrom-Json -ErrorAction Stop
} catch {
  Add-Finding -Level 'ERROR' -Code 'JSON_SYNTAX' -Message "student_profile.json 解析失敗：$($_.Exception.Message)"
  Emit-Result -SchemaVersion 'unknown' -ResolvedProfile $resolvedProfilePath -Summary @{}
}

$schemaVersion = [string](Get-Prop $profileObj 'schema_version' '')
if ($schemaVersion -notin @('2.0', '3.0')) {
  Add-Finding -Level 'ERROR' -Code 'SCHEMA_VERSION' -Message "不支援或缺少 schema_version：'$schemaVersion'（支援 '2.0' 或 '3.0'）"
}

$lastUpdated = [string](Get-Prop $profileObj 'last_updated' '')
$lastUpdatedDate = Test-IsoDate $lastUpdated
if ($null -eq $lastUpdatedDate) {
  Add-Finding -Level 'ERROR' -Code 'DATE_FORMAT' -Message "last_updated 必須為合法 YYYY-MM-DD 格式，目前為：'$lastUpdated'"
} elseif ($lastUpdatedDate.Date -gt (Get-Date).Date) {
  Add-Finding -Level 'WARN' -Code 'DATE_IN_FUTURE' -Message "last_updated ($lastUpdated) 晚於目前系統日期。"
}

# 2) 路徑與必要檔案
$pathsObj = Get-Prop $profileObj 'paths'
$snapshotPath = ''
if (-not (Test-IsJsonObject $pathsObj)) {
  Add-Finding -Level 'WARN' -Code 'PATHS' -Message "缺少或格式錯誤的 paths 欄位，改以預設路徑檢查法規快照。"
  $fallbackSnap = Join-Path $wsRoot '02_法規與官方公告/regulations_snapshot.md'
  if (Test-Path -LiteralPath $fallbackSnap) { $snapshotPath = $fallbackSnap }
} else {
  foreach ($key in @('profile', 'regulations_dir', 'planning_dir', 'changelog')) {
    $rel = [string](Get-Prop $pathsObj $key '')
    if ([string]::IsNullOrWhiteSpace($rel)) {
      Add-Finding -Level 'ERROR' -Code 'PATHS' -Message "paths.$key 不可為空。"
      continue
    }
    $full = if ([System.IO.Path]::IsPathRooted($rel)) { $rel } else { Join-Path $wsRoot $rel }
    if (-not (Test-Path -LiteralPath $full)) {
      Add-Finding -Level 'ERROR' -Code 'PATH_MISSING' -Message "paths.$key 指向的路徑不存在：$rel"
    }
    if ($key -eq 'regulations_dir' -and (Test-Path -LiteralPath $full)) {
      $snapshotPath = Join-Path $full 'regulations_snapshot.md'
    }
  }
}

if (-not [string]::IsNullOrWhiteSpace($snapshotPath) -and -not (Test-Path -LiteralPath $snapshotPath)) {
  Add-Finding -Level 'ERROR' -Code 'SNAPSHOT_MISSING' -Message "找不到法規快照：$snapshotPath"
}

# 3) 決策模型完整性（v3.0 + v2.0 相容）
$decisionModel = Get-Prop $profileObj 'decision_model'
$legacyPriority = Get-Prop $profileObj 'priority_order'
$effectiveModeLabel = 'unknown'

if (Test-IsJsonObject $decisionModel) {
  $mode = Get-Prop $decisionModel 'mode'
  $tieBreakPolicy = Get-Prop $decisionModel 'tie_break_policy'
  if ($null -ne $tieBreakPolicy -and -not [string]::IsNullOrWhiteSpace([string]$tieBreakPolicy)) {
    if ([string]$tieBreakPolicy -notin $validTieBreakPolicies) {
      Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "decision_model.tie_break_policy 無效：'$tieBreakPolicy'（僅允許 $($validTieBreakPolicies -join ', ')）。"
    }
  }
  $scoreMargin = Get-Prop $decisionModel 'score_margin_for_options'
  if ($null -ne $scoreMargin) {
    if (-not (Test-IsNumeric $scoreMargin) -or [double]$scoreMargin -lt 0) {
      Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "decision_model.score_margin_for_options 必須為非負數。"
    }
  }

  if ($null -eq $mode -or [string]::IsNullOrWhiteSpace([string]$mode)) {
    Add-Finding -Level 'ERROR' -Code 'G2' -Message "decision_model.mode 為空（Gate G2 阻擋：須先確認決策模式 lexicographic/tiered/weighted/pareto）。"
    $effectiveModeLabel = 'unset'
  } elseif ([string]$mode -notin $validModes) {
    Add-Finding -Level 'ERROR' -Code 'G2' -Message "decision_model.mode 無效：'$mode'（僅允許 $($validModes -join ', ')）。"
    $effectiveModeLabel = "invalid:$mode"
  } else {
    $modeStr = [string]$mode
    $effectiveModeLabel = $modeStr

    # 硬約束檢查
    $hardConstraints = Get-ArrayProp $decisionModel 'hard_constraints' 'decision_model'
    $hcIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($hc in $hardConstraints) {
      $hcId = [string](Get-Prop $hc 'id' '')
      $hcName = [string](Get-Prop $hc 'name' '')
      $hcRule = [string](Get-Prop $hc 'rule' '')
      if ([string]::IsNullOrWhiteSpace($hcId) -or [string]::IsNullOrWhiteSpace($hcName) -or [string]::IsNullOrWhiteSpace($hcRule)) {
        Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "hard_constraints 項目必須包含非空 id、name 與 rule。"
      } elseif ($systemHardConstraints -contains $hcId) {
        Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "hard_constraints 不可重複使用系統內建保留 id：'$hcId'"
      } elseif (-not $hcIds.Add($hcId)) {
        Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "hard_constraints id 重複：'$hcId'"
      }
    }

    # 軟目標檢查
    $objectives = Get-ArrayProp $decisionModel 'objectives' 'decision_model'
    $objById = @{}
    if ($objectives.Count -eq 0) {
      Add-Finding -Level 'ERROR' -Code 'G2' -Message "decision_model.objectives 不可為空（Gate G2 阻擋）。"
    } else {
      $enabledObjs = [System.Collections.Generic.List[object]]::new()
      foreach ($obj in $objectives) {
        $oid = [string](Get-Prop $obj 'id' '')
        if ([string]::IsNullOrWhiteSpace($oid)) {
          Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "decision_model.objectives 存在缺少 id 的目標。"
          continue
        }
        if ($objById.ContainsKey($oid)) {
          Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "decision_model.objectives id 重複：'$oid'"
          continue
        }
        $oname = [string](Get-Prop $obj 'name' '')
        if ([string]::IsNullOrWhiteSpace($oname)) {
          Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "decision_model.objectives['$oid'] 缺少 name。"
        }
        $ometric = [string](Get-Prop $obj 'metric' '')
        if ([string]::IsNullOrWhiteSpace($ometric)) {
          Add-Finding -Level 'WARN' -Code 'DECISION_MODEL' -Message "decision_model.objectives['$oid'] 缺少 metric 評估指標說明。"
        }
        $objById[$oid] = $obj
        $isEnabled = Get-Prop $obj 'enabled' $true
        if ($isEnabled -ne $false) {
          $enabledObjs.Add($obj)
        }
      }

      if ($enabledObjs.Count -eq 0) {
        Add-Finding -Level 'ERROR' -Code 'G2' -Message "decision_model.objectives 至少須有 1 個啟用目標。"
      } else {
        switch ($modeStr) {
          'weighted' {
            $weightSum = 0.0
            $weightOk = $true
            foreach ($o in $enabledObjs) {
              $w = Get-Prop $o 'weight'
              if (-not (Test-IsNumeric $w) -or [double]$w -lt 0) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "weighted 模式下目標 '$(Get-Prop $o 'id')' 必須有非負數 weight。"
                $weightOk = $false
              } else {
                $weightSum += [double]$w
              }
            }
            if ($weightOk -and ($weightSum -lt 99.99 -or $weightSum -gt 100.01)) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message ("weighted 模式下啟用目標 weight 總和必須為 100，目前為 {0}。" -f $weightSum)
            }
          }
          'lexicographic' {
            foreach ($o in $enabledObjs) {
              $p = Get-Prop $o 'priority'
              if (-not (Test-IsPositiveInt $p)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "lexicographic 模式下目標 '$(Get-Prop $o 'id')' 必須有正整數 priority。"
              }
            }
          }
          'tiered' {
            foreach ($o in $enabledObjs) {
              $t = Get-Prop $o 'tier'
              if (-not (Test-IsPositiveInt $t)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "tiered 模式下目標 '$(Get-Prop $o 'id')' 必須有正整數 tier。"
              }
            }
          }
          'pareto' {
            # pareto 模式無須強制排序或權重
          }
        }
      }
    }

    # semester_overrides 檢查
    $overrides = Get-Prop $decisionModel 'semester_overrides'
    if ($null -ne $overrides -and -not (Test-IsJsonObject $overrides)) {
      Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "decision_model.semester_overrides 必須為 JSON 物件。"
    } elseif (Test-IsJsonObject $overrides) {
      foreach ($ovProp in $overrides.PSObject.Properties) {
        $semKey = $ovProp.Name
        $ov = $ovProp.Value
        if (-not (Test-IsJsonObject $ov)) {
          Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'] 必須為 JSON 物件。"
          continue
        }
        $ovReason = [string](Get-Prop $ov 'reason' '')
        if ([string]::IsNullOrWhiteSpace($ovReason)) {
          Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'] 缺少必填 reason 說明。"
        }

        # hard_constraints_disable / hard_constraints_add 檢查
        $hcDisable = Get-ArrayProp $ov 'hard_constraints_disable' "semester_overrides['$semKey']"
        foreach ($disId in $hcDisable) {
          $disStr = [string]$disId
          if ($systemHardConstraints -contains $disStr) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].hard_constraints_disable 不可停用系統法規硬約束：'$disStr'"
          } elseif (-not $hcIds.Contains($disStr)) {
            Add-Finding -Level 'WARN' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].hard_constraints_disable 引用未定義之自訂硬約束 id：'$disStr'"
          }
        }
        $hcAdd = Get-ArrayProp $ov 'hard_constraints_add' "semester_overrides['$semKey']"
        $ovAddIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($addItem in $hcAdd) {
          $aid = [string](Get-Prop $addItem 'id' '')
          $aname = [string](Get-Prop $addItem 'name' '')
          $arule = [string](Get-Prop $addItem 'rule' '')
          if ([string]::IsNullOrWhiteSpace($aid) -or [string]::IsNullOrWhiteSpace($aname) -or [string]::IsNullOrWhiteSpace($arule)) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].hard_constraints_add 項目必須包含非空 id、name 與 rule。"
          } elseif ($systemHardConstraints -contains $aid) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].hard_constraints_add 不可使用系統保留 id：'$aid'"
          } elseif (-not $ovAddIds.Add($aid)) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].hard_constraints_add id 重複：'$aid'"
          }
        }

        $ovModeRaw = Get-Prop $ov 'mode'
        $ovEffMode = $modeStr
        if ($null -ne $ovModeRaw -and -not [string]::IsNullOrWhiteSpace([string]$ovModeRaw)) {
          if ([string]$ovModeRaw -notin $validModes) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].mode 無效：'$ovModeRaw'"
          } else {
            $ovEffMode = [string]$ovModeRaw
          }
        }

        $enabledIds = @($objById.Keys | Where-Object { (Get-Prop $objById[$_] 'enabled' $true) -ne $false })

        $wOv = Get-Prop $ov 'objective_weight_overrides'
        $effectiveWeights = @{}
        foreach ($eid in $enabledIds) {
          $bw = Get-Prop $objById[$eid] 'weight'
          if (Test-IsNumeric $bw) { $effectiveWeights[$eid] = [double]$bw }
        }
        $hasWeightOverride = $false
        $weightOvValid = $true
        if ($null -ne $wOv) {
          if (-not (Test-IsJsonObject $wOv)) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_weight_overrides 必須為 JSON 物件。"
            $weightOvValid = $false
          } else {
            $hasWeightOverride = $true
            foreach ($wp in $wOv.PSObject.Properties) {
              if (-not $objById.ContainsKey($wp.Name)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_weight_overrides 引用未知目標 id：'$($wp.Name)'"
                $weightOvValid = $false
              } elseif (-not (Test-IsNumeric $wp.Value) -or [double]$wp.Value -lt 0) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_weight_overrides['$($wp.Name)'] 必須為非負數。"
                $weightOvValid = $false
              } else {
                $effectiveWeights[$wp.Name] = [double]$wp.Value
              }
            }
          }
        }
        if ($ovEffMode -eq 'weighted' -and $weightOvValid -and ($hasWeightOverride -or $null -ne $ovModeRaw)) {
          $missingW = @($enabledIds | Where-Object { -not $effectiveWeights.ContainsKey($_) })
          if ($missingW.Count -gt 0) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'] 在 weighted 模式下缺少目標權重：$($missingW -join ', ')"
          } else {
            $ovSum = 0.0
            foreach ($eid in $enabledIds) { $ovSum += [double]$effectiveWeights[$eid] }
            if ($ovSum -lt 99.99 -or $ovSum -gt 100.01) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message ("semester_overrides['$semKey'] 套用後啟用目標 weight 總和必須為 100，目前為 {0}。" -f $ovSum)
            }
          }
        }

        $tOv = Get-Prop $ov 'objective_tier_overrides'
        $effectiveTiers = @{}
        foreach ($eid in $enabledIds) {
          $bt = Get-Prop $objById[$eid] 'tier'
          if (Test-IsPositiveInt $bt) { $effectiveTiers[$eid] = [int]$bt }
        }
        if ($null -ne $tOv) {
          if (-not (Test-IsJsonObject $tOv)) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_tier_overrides 必須為 JSON 物件。"
          } else {
            foreach ($tp in $tOv.PSObject.Properties) {
              if (-not $objById.ContainsKey($tp.Name)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_tier_overrides 引用未知目標 id：'$($tp.Name)'"
              } elseif (-not (Test-IsPositiveInt $tp.Value)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_tier_overrides['$($tp.Name)'] 必須為正整數。"
              } else {
                $effectiveTiers[$tp.Name] = [int]$tp.Value
              }
            }
          }
        }
        if ($ovEffMode -eq 'tiered' -and $null -ne $ovModeRaw) {
          $missingT = @($enabledIds | Where-Object { -not $effectiveTiers.ContainsKey($_) })
          if ($missingT.Count -gt 0) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'] 切換為 tiered 模式後缺少目標 tier：$($missingT -join ', ')"
          }
        }

        $pOv = Get-Prop $ov 'objective_priority_overrides'
        $effectivePriorities = @{}
        foreach ($eid in $enabledIds) {
          $bp = Get-Prop $objById[$eid] 'priority'
          if (Test-IsPositiveInt $bp) { $effectivePriorities[$eid] = [int]$bp }
        }
        if ($null -ne $pOv) {
          if (-not (Test-IsJsonObject $pOv)) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_priority_overrides 必須為 JSON 物件。"
          } else {
            foreach ($pp in $pOv.PSObject.Properties) {
              if (-not $objById.ContainsKey($pp.Name)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_priority_overrides 引用未知目標 id：'$($pp.Name)'"
              } elseif (-not (Test-IsPositiveInt $pp.Value)) {
                Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_priority_overrides['$($pp.Name)'] 必須為正整數。"
              } else {
                $effectivePriorities[$pp.Name] = [int]$pp.Value
              }
            }
          }
        }
        if ($ovEffMode -eq 'lexicographic' -and $null -ne $ovModeRaw) {
          $missingP = @($enabledIds | Where-Object { -not $effectivePriorities.ContainsKey($_) })
          if ($missingP.Count -gt 0) {
            Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'] 切換為 lexicographic 模式後缺少目標 priority：$($missingP -join ', ')"
          }
        }
      }
    }
  }
} elseif ($null -ne $legacyPriority) {
  if ($schemaVersion -eq '3.0') {
    Add-Finding -Level 'WARN' -Code 'SCHEMA_VERSION' -Message "schema_version 為 '3.0' 但缺少 decision_model，暫退回以 v2.0 priority_order 相容解讀。"
  }
  $prioArr = Get-ArrayProp $profileObj 'priority_order' 'student_profile'
  if ($prioArr.Count -eq 0) {
    Add-Finding -Level 'ERROR' -Code 'G2' -Message "v2.0 priority_order 不可為空。"
    $effectiveModeLabel = 'compat:empty'
  } else {
    $seenPrio = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $dupPrio = @()
    foreach ($item in $prioArr) {
      $s = [string]$item
      if ([string]::IsNullOrWhiteSpace($s)) {
        Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "priority_order 不可包含空白項目。"
      } elseif (-not $seenPrio.Add($s.Trim())) {
        $dupPrio += $s.Trim()
      }
    }
    if ($dupPrio.Count -gt 0) {
      Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "priority_order 存在重複項目：$($dupPrio -join ', ')"
    }
    $effectiveModeLabel = 'compat:lexicographic(v2.0)'
    Add-Finding -Level 'INFO' -Code 'COMPAT' -Message "偵測到舊版 v2.0 priority_order，已自動以 lexicographic 相容模式解讀；建議適時遷移至 Schema v3.0 decision_model。"
  }
} else {
  Add-Finding -Level 'ERROR' -Code 'G2' -Message "同時缺少 decision_model 與 priority_order（Gate G2 阻擋）。"
  $effectiveModeLabel = 'missing'
}

# 4) 學分算術與法定上下限
$takenObj = Get-Prop $profileObj 'taken_courses'
$completedCredits = 0.0
$inProgressCredits = 0.0
$passedCodes = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$passedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

if (Test-IsJsonObject $takenObj) {
  $completedObj = Get-Prop $takenObj 'completed'
  if (Test-IsJsonObject $completedObj) {
    foreach ($semProp in $completedObj.PSObject.Properties) {
      $semCourses = Get-ArrayProp $completedObj $semProp.Name 'taken_courses.completed'
      foreach ($c in $semCourses) {
        $cr = Get-Prop $c 'credit'
        $cnameRaw = [string](Get-Prop $c 'name' '(未命名)')
        $ccRaw = ([string](Get-Prop $c 'code' '')).Trim()
        $cnNorm = Normalize-CourseName $cnameRaw
        $repeatableTaken = (Get-Prop $c 'repeatable' $false) -eq $true
        $passedFlag = Get-Prop $c 'passed'

        if ($passedFlag -isnot [bool]) {
          Add-Finding -Level 'WARN' -Code 'PASS_STATUS_UNVERIFIED' -Message "已修課程 '$cnameRaw' ($($semProp.Name)) 未明確標註 passed 布林值（true/false）；腳本不預設及格分數門檻，請依成績單與學校官方學制規定補註。"
          continue
        }
        if ($passedFlag -eq $true) {
          if (Test-IsNumeric $cr) {
            if ([double]$cr -lt 0) {
              Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "已修課程 '$cnameRaw' 學分不可為負數：$cr"
            } else {
              $completedCredits += [double]$cr
            }
          }
          if (-not $repeatableTaken) {
            if (-not [string]::IsNullOrWhiteSpace($ccRaw) -and -not $passedCodes.Add($ccRaw)) {
              Add-Finding -Level 'WARN' -Code 'TAKEN_DUPLICATE' -Message "taken_courses.completed 中存在重複已通過課程代碼 '$ccRaw'（'$cnameRaw'）；若為可重複採計課程請標註 repeatable: true。"
            }
            if (-not [string]::IsNullOrWhiteSpace($cnNorm) -and -not $passedNames.Add($cnNorm)) {
              Add-Finding -Level 'WARN' -Code 'TAKEN_DUPLICATE' -Message "taken_courses.completed 中存在同名已通過課程 '$cnameRaw'；若為可重複採計課程請標註 repeatable: true。"
            }
          }
        }
      }
    }
  }

  $inProgList = Get-ArrayProp $takenObj 'in_progress' 'taken_courses'
  foreach ($c in $inProgList) {
    $cr = Get-Prop $c 'credit'
    $cnameRaw = [string](Get-Prop $c 'name' '(未命名)')
    $ccRaw = ([string](Get-Prop $c 'code' '')).Trim()
    $cnNorm = Normalize-CourseName $cnameRaw
    $repeatableIp = (Get-Prop $c 'repeatable' $false) -eq $true
    if (Test-IsNumeric $cr) {
      if ([double]$cr -lt 0) {
        Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "在修課程 '$cnameRaw' 學分不可為負數：$cr"
      } else {
        $inProgressCredits += [double]$cr
      }
    }
    if (-not $repeatableIp) {
      if (-not [string]::IsNullOrWhiteSpace($ccRaw) -and -not $passedCodes.Add($ccRaw)) {
        Add-Finding -Level 'WARN' -Code 'TAKEN_DUPLICATE' -Message "在修課程 '$cnameRaw' ($ccRaw) 與既有已修或在修課程代碼重複。"
      }
      if (-not [string]::IsNullOrWhiteSpace($cnNorm) -and -not $passedNames.Add($cnNorm)) {
        Add-Finding -Level 'WARN' -Code 'TAKEN_DUPLICATE' -Message "在修課程 '$cnameRaw' 與既有已修或在修課程同名重複。"
      }
    }
  }
}

$gradRules = Get-Prop $profileObj 'graduation_rules'
$gradCatIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
if (Test-IsJsonObject $gradRules) {
  $totalReq = Get-Prop $gradRules 'total_credits'
  $cats = Get-ArrayProp $gradRules 'categories' 'graduation_rules'
  $catNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
  foreach ($cat in $cats) {
    $cid = [string](Get-Prop $cat 'id' '')
    $cname = [string](Get-Prop $cat 'name' '')
    if (-not [string]::IsNullOrWhiteSpace($cid)) {
      if (-not $gradCatIds.Add($cid)) {
        Add-Finding -Level 'ERROR' -Code 'GRADUATION_RULES' -Message "graduation_rules.categories id 重複：'$cid'"
      }
    }
    if (-not [string]::IsNullOrWhiteSpace($cname)) { [void]$catNames.Add($cname) }
  }
  foreach ($cat in $cats) {
    $ovTo = [string](Get-Prop $cat 'overflow_to' '')
    if (-not [string]::IsNullOrWhiteSpace($ovTo) -and -not $gradCatIds.Contains($ovTo) -and -not $catNames.Contains($ovTo)) {
      Add-Finding -Level 'WARN' -Code 'GRADUATION_RULES' -Message "graduation_rules.categories['$(Get-Prop $cat 'name')'].overflow_to 指向未知分類：'$ovTo'"
    }
  }
  if ($cats.Count -gt 0 -and (Test-IsNumeric $totalReq)) {
    $catSum = 0.0
    foreach ($cat in $cats) {
      $mc = Get-Prop $cat 'min_credits'
      if (Test-IsNumeric $mc) { $catSum += [double]$mc }
    }
    if ([Math]::Abs($catSum - [double]$totalReq) -gt 0.001) {
      Add-Finding -Level 'WARN' -Code 'CREDITS' -Message ("graduation_rules.categories min_credits 總和 ({0}) 與 total_credits ({1}) 不一致。" -f $catSum, $totalReq)
    }
  }
}

$planObj = Get-Prop $profileObj 'current_plan'
$planCourses = Get-ArrayProp $planObj 'courses' 'current_plan'
$planBackups = Get-ArrayProp $planObj 'backups' 'current_plan'
$planStatus = [string](Get-Prop $planObj 'status' '')
if ([string]::IsNullOrWhiteSpace($planStatus)) {
  Add-Finding -Level 'WARN' -Code 'PLAN_STATUS' -Message "current_plan.status 為空（建議填寫 $($validPlanStatuses -join ' / ')）。"
} elseif ($planStatus -notin $validPlanStatuses) {
  Add-Finding -Level 'ERROR' -Code 'PLAN_STATUS' -Message "current_plan.status 無效：'$planStatus'（僅允許 $($validPlanStatuses -join ', ')）。"
} elseif ($planStatus -eq 'blocked') {
  Add-Finding -Level 'WARN' -Code 'PLAN_BLOCKED' -Message "current_plan.status 為 blocked（存在未解閘門阻擋，不可作為選課依據）。"
}

$isConfirmed = ($planStatus -eq 'confirmed')
$planCredits = 0.0
$seenCourseIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

foreach ($c in $planCourses) {
  $cname = [string](Get-Prop $c 'name' '(未命名)')
  $cid = ([string](Get-Prop $c 'course_id' '')).Trim()
  if (-not [string]::IsNullOrWhiteSpace($cid) -and -not $seenCourseIds.Add($cid)) {
    Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "當期課表內存在重複 course_id：'$cid'（'$cname'）。"
  }

  $cr = Get-Prop $c 'credit'
  if (Test-IsNumeric $cr) {
    if ([double]$cr -lt 0) {
      Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "current_plan.courses 中課程 '$cname' 學分不可為負數：$cr"
    } else {
      $planCredits += [double]$cr
    }
  } else {
    Add-Finding -Level 'WARN' -Code 'CREDITS' -Message "current_plan.courses 中課程 '$cname' 缺少數值學分。"
  }

  $evTier = [string](Get-Prop $c 'evidence_tier' '')
  if (-not [string]::IsNullOrWhiteSpace($evTier) -and $evTier -notin $validEvidenceTiers) {
    Add-Finding -Level 'ERROR' -Code 'EVIDENCE_TIER' -Message "課程 '$cname' 之 evidence_tier 無效：'$evTier'（JSON 欄位請勿加方括號，僅允許 $($validEvidenceTiers -join ', ')）。"
  }

  $riskLevel = [string](Get-Prop $c 'risk_level' '')
  if (-not [string]::IsNullOrWhiteSpace($riskLevel) -and $riskLevel -notin $validRiskLevels) {
    Add-Finding -Level 'ERROR' -Code 'RISK_LEVEL' -Message "課程 '$cname' 之 risk_level 無效：'$riskLevel'（僅允許 $($validRiskLevels -join ', ')）。"
  }

  $cCat = [string](Get-Prop $c 'category' '')
  if ($gradCatIds.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($cCat) -and -not $gradCatIds.Contains($cCat)) {
    Add-Finding -Level 'WARN' -Code 'GRADUATION_RULES' -Message "課程 '$cname' 之 category '$cCat' 未定義於 graduation_rules.categories。"
  }
}

$targetCredits = Get-Prop $planObj 'target_credits'
if (Test-IsNumeric $targetCredits) {
  if ([double]$targetCredits -lt 0) {
    Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "current_plan.target_credits 不可為負數：$targetCredits"
  } elseif ($planCourses.Count -gt 0 -or $isConfirmed) {
    if ([Math]::Abs($planCredits - [double]$targetCredits) -gt 0.001) {
      Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message ("current_plan.courses 總學分 ({0}) 與 target_credits ({1}) 不一致。" -f $planCredits, $targetCredits)
    }
  } else {
    Add-Finding -Level 'INFO' -Code 'DRAFT_EMPTY_PLAN' -Message ("current_plan.courses 目前為空（草稿狀態），略過與 target_credits ({0}) 的一致性錯誤。" -f $targetCredits)
  }
} elseif ($isConfirmed) {
  Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "status 為 confirmed，但 current_plan.target_credits 缺失或非數值。"
}

$creditLimits = Get-Prop $profileObj 'credit_limits'
$minPerSemVal = $null
$maxPerSemVal = $null
$overloadMaxVal = $null
$reducedCond = ''
if (Test-IsJsonObject $creditLimits) {
  $minPerSem = Get-Prop $creditLimits 'min_per_semester'
  $maxPerSem = Get-Prop $creditLimits 'max_per_semester'
  $overloadMax = Get-Prop $creditLimits 'overload_max'
  $reducedCond = [string](Get-Prop $creditLimits 'reduced_min_conditions' '')

  if (Test-IsNumeric $minPerSem) { $minPerSemVal = [double]$minPerSem }
  if (Test-IsNumeric $maxPerSem) { $maxPerSemVal = [double]$maxPerSem }
  if (Test-IsNumeric $overloadMax) { $overloadMaxVal = [double]$overloadMax }

  if ($null -ne $minPerSemVal -and $minPerSemVal -lt 0) {
    Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "credit_limits.min_per_semester 不可為負數：$minPerSemVal"
  }
  if ($null -ne $maxPerSemVal -and $maxPerSemVal -lt 0) {
    Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "credit_limits.max_per_semester 不可為負數：$maxPerSemVal"
  }
  if ($null -ne $minPerSemVal -and $null -ne $maxPerSemVal -and $minPerSemVal -gt $maxPerSemVal) {
    Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message "credit_limits.min_per_semester ($minPerSemVal) 不可大於 max_per_semester ($maxPerSemVal)。"
  }

  if ($planCourses.Count -gt 0) {
    if ($null -ne $minPerSemVal -and $planCredits -lt $minPerSemVal) {
      if ([string]::IsNullOrWhiteSpace($reducedCond)) {
        Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message ("規劃總學分 ({0}) 低於最低學分下限 ({1}) 且未填寫 reduced_min_conditions。" -f $planCredits, $minPerSemVal)
      } else {
        Add-Finding -Level 'WARN' -Code 'REDUCED_CREDITS' -Message ("規劃總學分 ({0}) 低於一般下限 ({1})；請確認符合減修資格（{2}）與申請程序。" -f $planCredits, $minPerSemVal, $reducedCond)
      }
    }
    if ($null -ne $maxPerSemVal -and $planCredits -gt $maxPerSemVal) {
      if ($null -ne $overloadMaxVal -and $planCredits -le $overloadMaxVal) {
        Add-Finding -Level 'WARN' -Code 'OVERLOAD' -Message ("規劃總學分 ({0}) 超過一般上限 ({1}) 但於超修上限 ({2}) 內；請務必核對超修資格與申請日。" -f $planCredits, $maxPerSemVal, $overloadMaxVal)
      } else {
        $ovText = if ($null -ne $overloadMaxVal) { " / 超修上限 ($overloadMaxVal)" } else { '' }
        Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message ("規劃總學分 ({0}) 超過法定上限 ({1}){2}。" -f $planCredits, $maxPerSemVal, $ovText)
      }
    }
  }
}

# 5) 週課表衝堂矩陣（主課表＋固定忙碌時段＋備援 S3 置換安全性）
$busySet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$busyObj = Get-Prop $profileObj 'recurring_busy_slots'
if ($null -ne $busyObj -and -not (Test-IsJsonObject $busyObj)) {
  Add-Finding -Level 'ERROR' -Code 'BUSY_SLOTS' -Message "recurring_busy_slots 必須為 JSON 物件。"
} elseif (Test-IsJsonObject $busyObj) {
  foreach ($bp in $busyObj.PSObject.Properties) {
    $dayCanon = ConvertTo-CanonicalDay $bp.Name
    if (-not $dayCanon) {
      Add-Finding -Level 'WARN' -Code 'INVALID_BUSY_DAY' -Message "recurring_busy_slots 包含無法辨識的星期鍵名：'$($bp.Name)'。"
      continue
    }
    $dayPeriods = Get-ArrayProp $busyObj $bp.Name 'recurring_busy_slots'
    foreach ($p in $dayPeriods) {
      $expanded = @(Expand-PeriodToken ([string]$p))
      if ($expanded.Count -eq 0) {
        Add-Finding -Level 'WARN' -Code 'INVALID_BUSY_SLOT' -Message "recurring_busy_slots['$($bp.Name)'] 包含無法解析的節次：'$p'。"
      } else {
        foreach ($ep in $expanded) {
          [void]$busySet.Add("${dayCanon}:${ep}")
        }
      }
    }
  }
}

$slotOwner = @{}
$courseSlotsMap = @{}
for ($idx = 0; $idx -lt $planCourses.Count; $idx++) {
  $c = $planCourses[$idx]
  $label = "$(Get-Prop $c 'course_id' (Get-Prop $c 'code' '')) $(Get-Prop $c 'name' '(未命名)')".Trim()
  $slotStr = [string](Get-Prop $c 'slots' '')
  $slots = @(Parse-TimeSlots $slotStr)
  if (-not (Test-IsTbaSlot $slotStr) -and $slots.Count -eq 0) {
    Add-Finding -Level 'WARN' -Code 'INVALID_SLOTS' -Message "課程 '$label' 之時段字串無法解析：'$slotStr'。"
  }
  $courseSlotsMap[$idx] = $slots
  foreach ($s in $slots) {
    if ($busySet.Contains($s)) {
      Add-Finding -Level 'ERROR' -Code 'BUSY_CONFLICT' -Message "課程 '$label' 時段 '$s' 與 recurring_busy_slots 衝堂。"
    }
    if ($slotOwner.ContainsKey($s)) {
      Add-Finding -Level 'ERROR' -Code 'CONFLICT' -Message "課程衝堂：'$($slotOwner[$s])' 與 '$label' 皆佔用時段 '$s'。"
    } else {
      $slotOwner[$s] = $label
    }
  }
}

$backupUnsafeDetected = $false
foreach ($b in $planBackups) {
  $blabel = "$(Get-Prop $b 'course_id' (Get-Prop $b 'code' '')) $(Get-Prop $b 'name' '(未命名備援)')".Trim()
  $bslotStr = [string](Get-Prop $b 'slots' '')
  $bslots = @(Parse-TimeSlots $bslotStr)
  if (-not (Test-IsTbaSlot $bslotStr) -and $bslots.Count -eq 0) {
    Add-Finding -Level 'WARN' -Code 'INVALID_SLOTS' -Message "備援課 '$blabel' 之時段字串無法解析：'$bslotStr'。"
  }

  foreach ($s in $bslots) {
    if ($busySet.Contains($s)) {
      $backupUnsafeDetected = $true
      Add-Finding -Level 'WARN' -Code 'BACKUP_BUSY_CONFLICT' -Message "備援課 '$blabel' 時段 '$s' 與 recurring_busy_slots 衝堂。"
    }
  }

  # S3 置換模擬：比對 replaces 目標，檢查換入後與其餘主課表課程之衝堂、重複修課與學分邊界
  $replaces = ([string](Get-Prop $b 'replaces' '')).Trim()
  $replacedIdx = -1
  if (-not [string]::IsNullOrWhiteSpace($replaces)) {
    for ($idx = 0; $idx -lt $planCourses.Count; $idx++) {
      $c = $planCourses[$idx]
      $cid = ([string](Get-Prop $c 'course_id' '')).Trim()
      $ccode = ([string](Get-Prop $c 'code' '')).Trim()
      $cname = ([string](Get-Prop $c 'name' '')).Trim()
      if (($cid -and $replaces.Equals($cid, [System.StringComparison]::OrdinalIgnoreCase)) -or
          ($ccode -and $replaces.Equals($ccode, [System.StringComparison]::OrdinalIgnoreCase)) -or
          ($cname -and $replaces.Equals($cname, [System.StringComparison]::OrdinalIgnoreCase))) {
        $replacedIdx = $idx
        break
      }
    }
    if ($replacedIdx -lt 0 -and $planCourses.Count -gt 0) {
      Add-Finding -Level 'WARN' -Code 'BACKUP_TARGET_MISSING' -Message "備援課 '$blabel' 的 replaces ('$replaces') 未對應到 current_plan.courses 中任何課程。"
    }
  }

  $bRepeatable = (Get-Prop $b 'repeatable' $false) -eq $true
  $bCode = ([string](Get-Prop $b 'code' '')).Trim()
  $bNameNorm = Normalize-CourseName ([string](Get-Prop $b 'name' ''))
  if (-not $bRepeatable) {
    if (-not [string]::IsNullOrWhiteSpace($bCode) -and $passedCodes.Contains($bCode)) {
      $backupUnsafeDetected = $true
      Add-Finding -Level 'WARN' -Code 'BACKUP_DUPLICATE' -Message "備援課 '$blabel' ($bCode) 與已修通過或在修課程同編碼重複。"
    }
    if (-not [string]::IsNullOrWhiteSpace($bNameNorm) -and $passedNames.Contains($bNameNorm)) {
      $backupUnsafeDetected = $true
      Add-Finding -Level 'WARN' -Code 'BACKUP_DUPLICATE' -Message "備援課 '$blabel' 與已修通過或在修課程同名重複。"
    }
  }

  for ($idx = 0; $idx -lt $planCourses.Count; $idx++) {
    if ($idx -eq $replacedIdx) { continue }
    $other = $planCourses[$idx]
    $olabel = "$(Get-Prop $other 'course_id' (Get-Prop $other 'code' '')) $(Get-Prop $other 'name' '(未命名)')".Trim()
    foreach ($s in $bslots) {
      if ($courseSlotsMap[$idx] -contains $s) {
        $backupUnsafeDetected = $true
        Add-Finding -Level 'WARN' -Code 'BACKUP_CONFLICT' -Message "備援課 '$blabel' 置換後於時段 '$s' 與主課表 '$olabel' 衝堂（S3）。"
      }
    }
    if (-not $bRepeatable) {
      $oCode = ([string](Get-Prop $other 'code' '')).Trim()
      $oNameNorm = Normalize-CourseName ([string](Get-Prop $other 'name' ''))
      if (-not [string]::IsNullOrWhiteSpace($bCode) -and $oCode -and $bCode.Equals($oCode, [System.StringComparison]::OrdinalIgnoreCase)) {
        $backupUnsafeDetected = $true
        Add-Finding -Level 'WARN' -Code 'BACKUP_DUPLICATE' -Message "備援課 '$blabel' 置換後與主課表 '$olabel' 同編碼重複（S3）。"
      }
      if (-not [string]::IsNullOrWhiteSpace($bNameNorm) -and $oNameNorm -and $bNameNorm.Equals($oNameNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
        $backupUnsafeDetected = $true
        Add-Finding -Level 'WARN' -Code 'BACKUP_DUPLICATE' -Message "備援課 '$blabel' 置換後與主課表 '$olabel' 同名重複（S3）。"
      }
    }
  }

  $bCredit = Get-Prop $b 'credit'
  if ($replacedIdx -ge 0 -and (Test-IsNumeric $bCredit)) {
    $repCredit = Get-Prop $planCourses[$replacedIdx] 'credit'
    if (Test-IsNumeric $repCredit) {
      $subCredits = $planCredits - [double]$repCredit + [double]$bCredit
      if ($null -ne $minPerSemVal -and $subCredits -lt $minPerSemVal -and [string]::IsNullOrWhiteSpace($reducedCond)) {
        $backupUnsafeDetected = $true
        Add-Finding -Level 'WARN' -Code 'BACKUP_CREDITS' -Message ("備援課 '{0}' 置換後總學分 ({1}) 低於法定下限 ({2})（S3）。" -f $blabel, $subCredits, $minPerSemVal)
      }
      $upperBound = if ($null -ne $overloadMaxVal) { $overloadMaxVal } else { $maxPerSemVal }
      if ($null -ne $upperBound -and $subCredits -gt $upperBound) {
        $backupUnsafeDetected = $true
        Add-Finding -Level 'WARN' -Code 'BACKUP_CREDITS' -Message ("備援課 '{0}' 置換後總學分 ({1}) 超過上限 ({2})（S3）。" -f $blabel, $subCredits, $upperBound)
      }
    }
  }
}

# 6) 同名／同編碼重複修課偵測
$seenPlanCodes = @{}
$seenPlanNames = @{}
foreach ($c in $planCourses) {
  $repeatable = (Get-Prop $c 'repeatable' $false) -eq $true
  if ($repeatable) { continue }
  $cCode = ([string](Get-Prop $c 'code' '')).Trim()
  $cNameRaw = [string](Get-Prop $c 'name' '')
  $cNameNorm = Normalize-CourseName $cNameRaw

  if (-not [string]::IsNullOrWhiteSpace($cCode)) {
    if ($passedCodes.Contains($cCode)) {
      Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "課程 '$cNameRaw' ($cCode) 與已修通過或在修課程同編碼重複（若允許重複修習請標註 repeatable: true）。"
    }
    if ($seenPlanCodes.ContainsKey($cCode)) {
      Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "當期課表內存在重複課程編碼：$cCode（'$($seenPlanCodes[$cCode])' 與 '$cNameRaw'）。"
    } else {
      $seenPlanCodes[$cCode] = $cNameRaw
    }
  }

  if (-not [string]::IsNullOrWhiteSpace($cNameNorm)) {
    if ($passedNames.Contains($cNameNorm)) {
      Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "課程 '$cNameRaw' 與已修通過或在修課程同名重複（若允許重複修習請標註 repeatable: true）。"
    }
    if ($seenPlanNames.ContainsKey($cNameNorm)) {
      Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "當期課表內存在同名重複課程：'$cNameRaw'。"
    } else {
      $seenPlanNames[$cNameNorm] = $cNameRaw
    }
  }
}

# 7) 法規快照 URL 完整性、Gate G1 與查核日期
if (-not [string]::IsNullOrWhiteSpace($snapshotPath) -and (Test-Path -LiteralPath $snapshotPath)) {
  $snapText = Get-Content -LiteralPath $snapshotPath -Raw -Encoding UTF8
  $urlMatches = [regex]::Matches($snapText, 'https?://[^\s\)\]`''">|]+')
  foreach ($um in $urlMatches) {
    $u = $um.Value
    if ($u -match '\.\.\.|…') {
      Add-Finding -Level 'ERROR' -Code 'TRUNCATED_URL' -Message "regulations_snapshot.md 存在截斷 URL：$u"
    }
  }
  if ($isConfirmed) {
    if ($snapText -match '<學校全名>|<入學年度>|YYYY-MM-DD') {
      Add-Finding -Level 'ERROR' -Code 'GATE_G1' -Message "status 為 confirmed，但 regulations_snapshot.md 仍含未填寫之範本佔位符。"
    }
    $snapLines = $snapText -split '\r?\n'
    foreach ($line in $snapLines) {
      if ($line -match '^\|\s*\*\*[A-E]' -and $line -match '\[(UNVERIFIED|TOOL_CACHED)\]') {
        Add-Finding -Level 'ERROR' -Code 'GATE_G1' -Message "status 為 confirmed，但 regulations_snapshot.md 仍有未達官方原件驗證之查核列：$($line.Trim())"
      }
    }
  }
}

$regPolicy = Get-Prop $profileObj 'regulation_check_policy'
$lastChecked = [string](Get-Prop $regPolicy 'last_checked' '')
$lastCheckedDate = Test-IsoDate $lastChecked

if ($null -eq $lastCheckedDate) {
  if ($isConfirmed) {
    Add-Finding -Level 'ERROR' -Code 'STALE_REGULATION' -Message "status 為 confirmed，但 regulation_check_policy.last_checked 缺失或格式非 YYYY-MM-DD（目前：'$lastChecked'）。"
  } else {
    Add-Finding -Level 'WARN' -Code 'REGULATION' -Message "regulation_check_policy.last_checked 尚未填寫合法 YYYY-MM-DD（目前：'$lastChecked'）。"
  }
} else {
  $ageDays = [int]((Get-Date).Date - $lastCheckedDate.Date).TotalDays
  if ($ageDays -lt 0) {
    Add-Finding -Level 'WARN' -Code 'DATE_IN_FUTURE' -Message "regulation_check_policy.last_checked ($lastChecked) 晚於目前系統日期。"
  } elseif (($isConfirmed -or $CheckFreshness) -and $ageDays -gt 30) {
    Add-Finding -Level 'WARN' -Code 'STALE_REGULATION' -Message "regulation_check_policy.last_checked ($lastChecked) 距今已 $ageDays 天（超過 30 天建議重查）。"
  }
}

# 8) 定案狀態（Gate G5）、三項壓力測試與高風險備援一致性
if ($isConfirmed) {
  if ($planCourses.Count -eq 0) {
    Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但 current_plan.courses 為空。"
  }
  $officialVerified = Get-Prop $planObj 'official_verified'
  if ($officialVerified -ne $true) {
    Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但 current_plan.official_verified 必須為 true（目前：'$officialVerified'）。"
  }
  foreach ($c in $planCourses) {
    $evTier = [string](Get-Prop $c 'evidence_tier' '')
    if ($evTier -ne 'OFFICIAL_VERIFIED') {
      Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但課程 '$(Get-Prop $c 'name' '(未命名)')' 之 evidence_tier 必須為 OFFICIAL_VERIFIED（目前：'$evTier'）。"
    }
  }
}

$stressTest = Get-Prop $planObj 'stress_test'
if (Test-IsJsonObject $stressTest) {
  $stPass = Get-Prop $stressTest 'pass'
  $stBackupSafe = Get-Prop $stressTest 'backup_constraint_safe'
  $stLotteryMin = Get-Prop $stressTest 'lottery_fail_min_credits'
  $stWithdrawMin = Get-Prop $stressTest 'midterm_withdraw_min_credits'
  $stPrereqImpact = [string](Get-Prop $stressTest 'prereq_chain_impact' '')

  if ($stPass -eq $true -and $stBackupSafe -eq $false) {
    Add-Finding -Level 'ERROR' -Code 'STRESS_TEST' -Message "stress_test.pass 為 true，但 backup_constraint_safe 為 false（前後矛盾）。"
  }
  if ($stBackupSafe -eq $true -and $backupUnsafeDetected) {
    Add-Finding -Level 'ERROR' -Code 'STRESS_TEST_S3' -Message "stress_test.backup_constraint_safe 標註為 true，但 S3 備援置換模擬偵測到衝堂／重複／學分邊界問題。"
  }
  if ($null -ne $minPerSemVal -and [string]::IsNullOrWhiteSpace($reducedCond)) {
    if ((Test-IsNumeric $stLotteryMin) -and [double]$stLotteryMin -lt $minPerSemVal) {
      $lvl = if ($isConfirmed) { 'ERROR' } else { 'WARN' }
      Add-Finding -Level $lvl -Code 'STRESS_TEST_S1' -Message ("S1 壓力測試：抽籤全落選最低學分 ({0}) 低於法定下限 ({1})。" -f $stLotteryMin, $minPerSemVal)
    }
    if ((Test-IsNumeric $stWithdrawMin) -and [double]$stWithdrawMin -lt $minPerSemVal) {
      $lvl = if ($isConfirmed) { 'ERROR' } else { 'WARN' }
      Add-Finding -Level $lvl -Code 'STRESS_TEST_S2' -Message ("S2 壓力測試：期中停修後最低學分 ({0}) 低於法定下限 ({1})。" -f $stWithdrawMin, $minPerSemVal)
    }
  }
  if ($isConfirmed) {
    if ($stPass -ne $true) {
      Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但 current_plan.stress_test.pass 必須為 true。"
    }
    if ($stBackupSafe -ne $true) {
      Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但 current_plan.stress_test.backup_constraint_safe 必須為 true。"
    }
    if (-not (Test-IsNumeric $stLotteryMin) -or -not (Test-IsNumeric $stWithdrawMin) -or [string]::IsNullOrWhiteSpace($stPrereqImpact)) {
      Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但 current_plan.stress_test 欄位（S1／S2／prereq_chain_impact）尚未填寫完整。"
    }
  }
} elseif ($isConfirmed) {
  Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但缺少 current_plan.stress_test 三項壓力測試結果。"
}

foreach ($c in $planCourses) {
  $riskLevel = [string](Get-Prop $c 'risk_level' '')
  if ($riskLevel -eq 'high') {
    $cid = ([string](Get-Prop $c 'course_id' '')).Trim()
    $ccode = ([string](Get-Prop $c 'code' '')).Trim()
    $cname = ([string](Get-Prop $c 'name' '')).Trim()
    $hasBackup = $false
    foreach ($b in $planBackups) {
      $replaces = ([string](Get-Prop $b 'replaces' '')).Trim()
      $trigger = [string](Get-Prop $b 'trigger' '')
      if (-not [string]::IsNullOrWhiteSpace($replaces)) {
        if (($cid -and $replaces.Equals($cid, [System.StringComparison]::OrdinalIgnoreCase)) -or
            ($ccode -and $replaces.Equals($ccode, [System.StringComparison]::OrdinalIgnoreCase)) -or
            ($cname -and $replaces.Equals($cname, [System.StringComparison]::OrdinalIgnoreCase))) {
          $hasBackup = $true
          break
        }
      }
      if (-not [string]::IsNullOrWhiteSpace($trigger)) {
        if (($cid -and $trigger.IndexOf($cid, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) -or
            ($ccode -and $trigger.IndexOf($ccode, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) -or
            ($cname -and $trigger.IndexOf($cname, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)) {
          $hasBackup = $true
          break
        }
      }
    }
    if (-not $hasBackup) {
      Add-Finding -Level 'WARN' -Code 'MISSING_BACKUP' -Message "高風險課程 '$cname' ($cid) 尚未在 current_plan.backups 中對應備援（請設定 replaces 或於 trigger 指明）。"
    }
  }
}

$summary = @{
  completed_credits   = $completedCredits
  in_progress_credits = $inProgressCredits
  plan_credits        = $planCredits
  decision_mode       = $effectiveModeLabel
  plan_status         = if ($planStatus) { $planStatus } else { 'unspecified' }
  error_count         = $errors.Count
  warning_count       = $warnings.Count
  info_count          = $infos.Count
}

Emit-Result -SchemaVersion $schemaVersion -ResolvedProfile $resolvedProfilePath -Summary $summary
