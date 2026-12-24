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

[Console]::OutputEncoding = [Text.Encoding]::UTF8

$errors = [System.Collections.Generic.List[object]]::new()
$warnings = [System.Collections.Generic.List[object]]::new()
$infos = [System.Collections.Generic.List[object]]::new()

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

function Test-HasProp {
  param($Obj, [Parameter(Mandatory)][string]$Name)
  if ($null -eq $Obj) { return $false }
  if ($Obj -is [System.Collections.IDictionary]) { return $Obj.Contains($Name) }
  return ($null -ne $Obj.PSObject.Properties[$Name])
}

function Test-IsNumeric {
  param($Val)
  if ($null -eq $Val -or $Val -is [bool]) { return $false }
  $d = 0.0
  return [double]::TryParse([string]$Val, [ref]$d)
}

function Test-IsPositiveInt {
  param($Val)
  if ($null -eq $Val -or $Val -is [bool]) { return $false }
  $d = 0.0
  if (-not [double]::TryParse([string]$Val, [ref]$d)) { return $false }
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
    'tuesday'   { return 'tue' }
    'wed'       { return 'wed' }
    'wednesday' { return 'wed' }
    'thu'       { return 'thu' }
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

function Parse-TimeSlots {
  param([string]$SlotText)
  $result = [System.Collections.Generic.List[string]]::new()
  if ([string]::IsNullOrWhiteSpace($SlotText)) { return @() }
  $cleaned = $SlotText.Trim()
  if ($cleaned -match '^(未定|待定|TBA|TBD|N/A|無|—|-)$') { return @() }

  # 標準化常見前綴與波浪號範圍符號
  $cleaned = $cleaned -replace '(星期|週)', ''
  $cleaned = $cleaned -replace '[～~–—]', '-'

  $dayPattern = '(?i)(一|二|三|四|五|六|日|天|monday|mon|tuesday|tue|wednesday|wed|thursday|thu|friday|fri|saturday|sat|sunday|sun)'
  $dayMatches = [regex]::Matches($cleaned, $dayPattern)
  if ($dayMatches.Count -eq 0) { return @() }

  for ($i = 0; $i -lt $dayMatches.Count; $i++) {
    $m = $dayMatches[$i]
    $canonDay = ConvertTo-CanonicalDay $m.Value
    if (-not $canonDay) { continue }
    $startIdx = $m.Index + $m.Length
    $endIdx = if ($i + 1 -lt $dayMatches.Count) { $dayMatches[$i + 1].Index } else { $cleaned.Length }
    $slice = $cleaned.Substring($startIdx, $endIdx - $startIdx)
    $tokens = $slice -split '[,、;；/\s]+'
    foreach ($tok in $tokens) {
      $t = $tok.Trim()
      if (-not $t) { continue }
      if ($t -match '^(\d+)-(\d+)$') {
        $a = [int]$Matches[1]
        $b = [int]$Matches[2]
        if ($a -gt $b) { $tmp = $a; $a = $b; $b = $tmp }
        for ($n = $a; $n -le $b; $n++) {
          $key = "${canonDay}:${n}"
          if (-not $result.Contains($key)) { $result.Add($key) }
        }
      } elseif ($t -match '^[A-Za-z0-9]+$') {
        $normTok = $t.ToUpperInvariant()
        $key = "${canonDay}:${normTok}"
        if (-not $result.Contains($key)) { $result.Add($key) }
      }
    }
  }
  return @($result)
}

function Normalize-CourseName {
  param([string]$Name)
  if ([string]::IsNullOrWhiteSpace($Name)) { return '' }
  return (($Name -replace '\s+', '').Trim().ToLowerInvariant())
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
$resolvedWorkspace = (Resolve-Path -Path $WorkspacePath -ErrorAction SilentlyContinue)
if ($null -eq $resolvedWorkspace) {
  Add-Finding -Level 'ERROR' -Code 'WORKSPACE' -Message "找不到工作區目錄：$WorkspacePath"
  Emit-Result -SchemaVersion 'unknown' -ResolvedProfile '' -Summary @{}
}
$wsRoot = $resolvedWorkspace.Path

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
if (-not (Test-IsoDate $lastUpdated)) {
  Add-Finding -Level 'ERROR' -Code 'DATE_FORMAT' -Message "last_updated 必須為合法 YYYY-MM-DD 格式，目前為：'$lastUpdated'"
}

# 2) 路徑與必要檔案
$pathsObj = Get-Prop $profileObj 'paths'
$snapshotPath = ''
if ($null -eq $pathsObj) {
  Add-Finding -Level 'WARN' -Code 'PATHS' -Message "缺少 paths 欄位，略過目錄檢查。"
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
$validModes = @('lexicographic', 'tiered', 'weighted', 'pareto')
$decisionModel = Get-Prop $profileObj 'decision_model'
$legacyPriority = Get-Prop $profileObj 'priority_order'
$effectiveModeLabel = 'unknown'

if ($null -ne $decisionModel) {
  $mode = Get-Prop $decisionModel 'mode'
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
    $hardConstraints = @(Get-Prop $decisionModel 'hard_constraints' @())
    $hcIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($hc in $hardConstraints) {
      $hcId = [string](Get-Prop $hc 'id' '')
      $hcName = [string](Get-Prop $hc 'name' '')
      $hcRule = [string](Get-Prop $hc 'rule' '')
      if ([string]::IsNullOrWhiteSpace($hcId) -or [string]::IsNullOrWhiteSpace($hcName) -or [string]::IsNullOrWhiteSpace($hcRule)) {
        Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "hard_constraints 項目必須包含非空 id、name 與 rule。"
      } elseif (-not $hcIds.Add($hcId)) {
        Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "hard_constraints id 重複：'$hcId'"
      }
    }

    # 軟目標檢查
    $objectives = @(Get-Prop $decisionModel 'objectives' @())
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
    if ($null -ne $overrides -and $overrides -isnot [System.Array]) {
      foreach ($ovProp in $overrides.PSObject.Properties) {
        $semKey = $ovProp.Name
        $ov = $ovProp.Value
        $ovReason = [string](Get-Prop $ov 'reason' '')
        if ([string]::IsNullOrWhiteSpace($ovReason)) {
          Add-Finding -Level 'WARN' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'] 缺少 reason 說明。"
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

        $wOv = Get-Prop $ov 'objective_weight_overrides'
        $effectiveWeights = @{}
        foreach ($oid in $objById.Keys) {
          $o = $objById[$oid]
          if ((Get-Prop $o 'enabled' $true) -ne $false) {
            $bw = Get-Prop $o 'weight'
            if (Test-IsNumeric $bw) { $effectiveWeights[$oid] = [double]$bw }
          }
        }
        $hasWeightOverride = $false
        if ($null -ne $wOv) {
          $hasWeightOverride = $true
          foreach ($wp in $wOv.PSObject.Properties) {
            if (-not $objById.ContainsKey($wp.Name)) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_weight_overrides 引用未知目標 id：'$($wp.Name)'"
            } elseif (-not (Test-IsNumeric $wp.Value) -or [double]$wp.Value -lt 0) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_weight_overrides['$($wp.Name)'] 必須為非負數。"
            } else {
              $effectiveWeights[$wp.Name] = [double]$wp.Value
            }
          }
        }
        if ($ovEffMode -eq 'weighted' -and ($hasWeightOverride -or $null -ne $ovModeRaw)) {
          $enabledIds = @($objById.Keys | Where-Object { (Get-Prop $objById[$_] 'enabled' $true) -ne $false })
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
        if ($null -ne $tOv) {
          foreach ($tp in $tOv.PSObject.Properties) {
            if (-not $objById.ContainsKey($tp.Name)) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_tier_overrides 引用未知目標 id：'$($tp.Name)'"
            } elseif (-not (Test-IsPositiveInt $tp.Value)) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_tier_overrides['$($tp.Name)'] 必須為正整數。"
            }
          }
        }

        $pOv = Get-Prop $ov 'objective_priority_overrides'
        if ($null -ne $pOv) {
          foreach ($pp in $pOv.PSObject.Properties) {
            if (-not $objById.ContainsKey($pp.Name)) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_priority_overrides 引用未知目標 id：'$($pp.Name)'"
            } elseif (-not (Test-IsPositiveInt $pp.Value)) {
              Add-Finding -Level 'ERROR' -Code 'DECISION_MODEL' -Message "semester_overrides['$semKey'].objective_priority_overrides['$($pp.Name)'] 必須為正整數。"
            }
          }
        }
      }
    }
  }
} elseif ($null -ne $legacyPriority) {
  $prioArr = @($legacyPriority)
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

if ($null -ne $takenObj) {
  $completedObj = Get-Prop $takenObj 'completed'
  if ($null -ne $completedObj -and $completedObj -isnot [System.Array]) {
    foreach ($semProp in $completedObj.PSObject.Properties) {
      foreach ($c in @($semProp.Value)) {
        $cr = Get-Prop $c 'credit'
        $passedFlag = Get-Prop $c 'passed'
        $scoreVal = Get-Prop $c 'score'
        $isPassed = $true
        if ($passedFlag -eq $false) {
          $isPassed = $false
        } elseif ($passedFlag -eq $true) {
          $isPassed = $true
        } elseif ((Test-IsNumeric $scoreVal) -and ([double]$scoreVal -lt 60)) {
          $isPassed = $false
        }
        if ($isPassed) {
          if (Test-IsNumeric $cr) { $completedCredits += [double]$cr }
          $cc = [string](Get-Prop $c 'code' '')
          $cn = Normalize-CourseName ([string](Get-Prop $c 'name' ''))
          if (-not [string]::IsNullOrWhiteSpace($cc)) { [void]$passedCodes.Add($cc.Trim()) }
          if (-not [string]::IsNullOrWhiteSpace($cn)) { [void]$passedNames.Add($cn) }
        }
      }
    }
  }

  foreach ($c in @(Get-Prop $takenObj 'in_progress' @())) {
    $cr = Get-Prop $c 'credit'
    if (Test-IsNumeric $cr) { $inProgressCredits += [double]$cr }
    $cc = [string](Get-Prop $c 'code' '')
    $cn = Normalize-CourseName ([string](Get-Prop $c 'name' ''))
    if (-not [string]::IsNullOrWhiteSpace($cc)) { [void]$passedCodes.Add($cc.Trim()) }
    if (-not [string]::IsNullOrWhiteSpace($cn)) { [void]$passedNames.Add($cn) }
  }
}

$gradRules = Get-Prop $profileObj 'graduation_rules'
if ($null -ne $gradRules) {
  $totalReq = Get-Prop $gradRules 'total_credits'
  $cats = @(Get-Prop $gradRules 'categories' @())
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
$planCourses = @(Get-Prop $planObj 'courses' @())
$planBackups = @(Get-Prop $planObj 'backups' @())
$planStatus = [string](Get-Prop $planObj 'status' '')
$planCredits = 0.0

foreach ($c in $planCourses) {
  $cr = Get-Prop $c 'credit'
  if (Test-IsNumeric $cr) {
    $planCredits += [double]$cr
  } else {
    Add-Finding -Level 'WARN' -Code 'CREDITS' -Message "current_plan.courses 中課程 '$(Get-Prop $c 'name' '(未命名)')' 缺少數值學分。"
  }
}

$targetCredits = Get-Prop $planObj 'target_credits'
$isConfirmed = ($planStatus -eq 'confirmed')
if (Test-IsNumeric $targetCredits) {
  if ($planCourses.Count -gt 0 -or $isConfirmed) {
    if ([Math]::Abs($planCredits - [double]$targetCredits) -gt 0.001) {
      Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message ("current_plan.courses 總學分 ({0}) 與 target_credits ({1}) 不一致。" -f $planCredits, $targetCredits)
    }
  } else {
    Add-Finding -Level 'INFO' -Code 'DRAFT_EMPTY_PLAN' -Message ("current_plan.courses 目前為空（草稿狀態），略過與 target_credits ({0}) 的一致性錯誤。" -f $targetCredits)
  }
}

$creditLimits = Get-Prop $profileObj 'credit_limits'
if ($null -ne $creditLimits -and $planCourses.Count -gt 0) {
  $minPerSem = Get-Prop $creditLimits 'min_per_semester'
  $maxPerSem = Get-Prop $creditLimits 'max_per_semester'
  $overloadMax = Get-Prop $creditLimits 'overload_max'
  $reducedCond = [string](Get-Prop $creditLimits 'reduced_min_conditions' '')

  if ((Test-IsNumeric $minPerSem) -and $planCredits -lt [double]$minPerSem -and [string]::IsNullOrWhiteSpace($reducedCond)) {
    Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message ("規劃總學分 ({0}) 低於最低學分下限 ({1}) 且未填寫 reduced_min_conditions。" -f $planCredits, $minPerSem)
  }
  if ((Test-IsNumeric $maxPerSem) -and $planCredits -gt [double]$maxPerSem) {
    if ((Test-IsNumeric $overloadMax) -and $planCredits -le [double]$overloadMax) {
      Add-Finding -Level 'WARN' -Code 'OVERLOAD' -Message ("規劃總學分 ({0}) 超過一般上限 ({1}) 但於超修上限 ({2}) 內；請務必核對超修資格與申請日。" -f $planCredits, $maxPerSem, $overloadMax)
    } else {
      Add-Finding -Level 'ERROR' -Code 'CREDITS' -Message ("規劃總學分 ({0}) 超過法定上限 ({1}) / 超修上限 ({2})。" -f $planCredits, $maxPerSem, $overloadMax)
    }
  }
}

# 5) 週課表衝堂矩陣（主課表＋固定忙碌時段＋備援安全性）
$busySet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
$busyObj = Get-Prop $profileObj 'recurring_busy_slots'
if ($null -ne $busyObj -and $busyObj -isnot [System.Array]) {
  foreach ($bp in $busyObj.PSObject.Properties) {
    $dayCanon = ConvertTo-CanonicalDay $bp.Name
    if (-not $dayCanon) { continue }
    foreach ($p in @($bp.Value)) {
      $pStr = ([string]$p).Trim().ToUpperInvariant()
      if (-not [string]::IsNullOrWhiteSpace($pStr)) {
        [void]$busySet.Add("${dayCanon}:${pStr}")
      }
    }
  }
}

$slotOwner = @{}
foreach ($c in $planCourses) {
  $label = "$(Get-Prop $c 'course_id' (Get-Prop $c 'code' '')) $(Get-Prop $c 'name' '(未命名)')".Trim()
  $slotStr = [string](Get-Prop $c 'slots' '')
  $slots = @(Parse-TimeSlots $slotStr)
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

foreach ($b in $planBackups) {
  $blabel = "$(Get-Prop $b 'course_id' (Get-Prop $b 'code' '')) $(Get-Prop $b 'name' '(未命名備援)')".Trim()
  $bslots = @(Parse-TimeSlots ([string](Get-Prop $b 'slots' '')))
  foreach ($s in $bslots) {
    if ($busySet.Contains($s)) {
      Add-Finding -Level 'WARN' -Code 'BACKUP_BUSY_CONFLICT' -Message "備援課 '$blabel' 時段 '$s' 與 recurring_busy_slots 衝堂。"
    }
  }
}

# 6) 同名／同編碼重複修課偵測
$seenPlanCodes = @{}
$seenPlanNames = @{}
foreach ($c in $planCourses) {
  $repeatable = Get-Prop $c 'repeatable' $false
  if ($repeatable -eq $true) { continue }
  $cCode = [string](Get-Prop $c 'code' '')
  $cNameRaw = [string](Get-Prop $c 'name' '')
  $cNameNorm = Normalize-CourseName $cNameRaw

  if (-not [string]::IsNullOrWhiteSpace($cCode)) {
    $cc = $cCode.Trim()
    if ($passedCodes.Contains($cc)) {
      Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "課程 '$cNameRaw' ($cc) 與已修通過或在修課程同編碼重複（若允許重複修習請標註 repeatable: true）。"
    }
    if ($seenPlanCodes.ContainsKey($cc)) {
      Add-Finding -Level 'ERROR' -Code 'DUPLICATE' -Message "當期課表內存在重複課程編碼：$cc（'$($seenPlanCodes[$cc])' 與 '$cNameRaw'）。"
    } else {
      $seenPlanCodes[$cc] = $cNameRaw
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

# 7) 法規快照 URL 完整性與查核日期
if (-not [string]::IsNullOrWhiteSpace($snapshotPath) -and (Test-Path -LiteralPath $snapshotPath)) {
  $snapText = Get-Content -LiteralPath $snapshotPath -Raw -Encoding UTF8
  $urlMatches = [regex]::Matches($snapText, 'https?://[^\s\)\]`''">|]+')
  foreach ($um in $urlMatches) {
    $u = $um.Value
    if ($u -match '\.\.\.|…') {
      Add-Finding -Level 'ERROR' -Code 'TRUNCATED_URL' -Message "regulations_snapshot.md 存在截斷 URL：$u"
    }
  }
}

$regPolicy = Get-Prop $profileObj 'regulation_check_policy'
$lastChecked = [string](Get-Prop $regPolicy 'last_checked' '')
$lastCheckedDate = Test-IsoDate $lastChecked
$isConfirmed = ($planStatus -eq 'confirmed')

if ($null -eq $lastCheckedDate) {
  if ($isConfirmed) {
    Add-Finding -Level 'ERROR' -Code 'STALE_REGULATION' -Message "status 為 confirmed，但 regulation_check_policy.last_checked 缺失或格式非 YYYY-MM-DD（目前：'$lastChecked'）。"
  } else {
    Add-Finding -Level 'WARN' -Code 'REGULATION' -Message "regulation_check_policy.last_checked 尚未填寫合法 YYYY-MM-DD（目前：'$lastChecked'）。"
  }
} elseif ($isConfirmed -or $CheckFreshness) {
  $ageDays = [int]((Get-Date).Date - $lastCheckedDate.Date).TotalDays
  if ($ageDays -gt 30) {
    Add-Finding -Level 'WARN' -Code 'STALE_REGULATION' -Message "regulation_check_policy.last_checked ($lastChecked) 距今已 $ageDays 天（超過 30 天建議重查）。"
  }
}

# 8) 定案狀態與高風險備援一致性（Gate G5）
if ($isConfirmed) {
  $officialVerified = Get-Prop $planObj 'official_verified'
  if ($officialVerified -eq $false) {
    Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但 current_plan.official_verified 為 false。"
  }
  foreach ($c in $planCourses) {
    $evTier = [string](Get-Prop $c 'evidence_tier' '')
    if ($evTier -eq 'UNVERIFIED') {
      Add-Finding -Level 'ERROR' -Code 'GATE_G5' -Message "status 為 confirmed，但課程 '$(Get-Prop $c 'name' '(未命名)')' 之 evidence_tier 為 UNVERIFIED。"
    }
  }
}

foreach ($c in $planCourses) {
  $riskLevel = [string](Get-Prop $c 'risk_level' '')
  if ($riskLevel -eq 'high') {
    $cid = [string](Get-Prop $c 'course_id' '')
    $ccode = [string](Get-Prop $c 'code' '')
    $cname = [string](Get-Prop $c 'name' '')
    $hasBackup = $false
    foreach ($b in $planBackups) {
      $replaces = [string](Get-Prop $b 'replaces' '')
      $trigger = [string](Get-Prop $b 'trigger' '')
      if (-not [string]::IsNullOrWhiteSpace($replaces)) {
        if (($cid -and $replaces.Trim().Equals($cid.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) -or
            ($ccode -and $replaces.Trim().Equals($ccode.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) -or
            ($cname -and $replaces.Trim().Equals($cname.Trim(), [System.StringComparison]::OrdinalIgnoreCase))) {
          $hasBackup = $true
          break
        }
      }
      if (-not [string]::IsNullOrWhiteSpace($trigger)) {
        if (($cid -and $trigger.IndexOf($cid, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) -or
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
