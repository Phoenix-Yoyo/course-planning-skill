# 學期輪替與特殊情境流程（通用版）

用於 `course-planning` skill。不依賴對話記憶：所有狀態都保存在 `student_profile.json`、`CHANGELOG.md` 與 `paths` 指向的各規劃文件內。

## A. 學期結束／成績出爐

1. 取得正式成績單 PDF 與系統截圖（GPA、班排／系排、通識向度進度等），放入 `paths.transcripts_dir`（如 `<學期>_學生成績單.pdf`、`歷年GPA截圖_YYYY-MM-DD.png`）。
2. 更新 `student_profile.json`：
   - 將剛結束學期的課程從 `taken_courses.in_progress` 搬入 `taken_courses.completed.<學期>`，補上實際成績與 `passed`（`true`/`false`）；
   - 更新 `student.current_semester`、`student.planning_target_semester`、`last_updated`；
   - 撤選（停修）、不及格或漏修項目寫入 `withdrawn`／`missing_known`。
3. 更新 `00_*`（成績表、累計學分、GPA、排名、最後更新日期）。
4. 更新 `01_*` 畢業總帳：「在修」改為「已修」，重算各類別缺口，並核對「歷年學分加總＝總帳合計」。
5. 更新 `02_*`（若有進階目標對照表）：將已完修課程標記完成並填入實際分數，重算目標進度與換算指標。
6. 風險與硬約束檢核：
   - 有沒有低於目標分數線或自訂硬約束（如獎學金 GPA 底線）的關鍵課？
   - 有沒有不及格？不及格需依校／系官方規定確認是否必重修（如必修／先修課）或可改選替代課程，並重排後續學期的先修鏈。
7. 執行本機驗證腳本驗算更新後工作區：
   ```powershell
   pwsh -NoProfile -File "<skill_dir>/scripts/validate_workspace.ps1" -WorkspacePath "<workspace_dir>"
   ```
8. 回到主流程步驟 1～10，確認下一學期規劃（含最新法規查核與有效決策模型解析）。

## B. 選課階段結束後（預選／初選／跨系／加退選結果出爐）

1. 對照教務系統實際結果與截圖，更新 `student_profile.json` 中 `current_plan.courses[].stage`（並補齊已核對課程之 `evidence_tier: "OFFICIAL_VERIFIED"`）。
2. 落選課啟動對應備援；啟動備援前須依當期官方選課公告核對下一階段開放對象、名額與加選資格（原文未明載者標 `[UNVERIFIED]` 並洽權責單位確認，嚴禁自行推論跨階段資格）；連動影響的課程（衝堂替代、後續學期對稱互換）一併更新，並重跑壓力測試 S1／S2／S3。
3. 存證截圖放入 `paths.transcripts_dir/<學期>_<階段>_<日期>/`，依序編號命名。
4. 在加退選截止前，再次向學校官方課程系統核對最終課表（時段、人數、教師、教室）。
5. 學期初確認所有行政認列事項（如跨系認列／修法是否生效／抵免核准等），記錄於 `open_items` 或 `CHANGELOG.md`。
6. 依主流程步驟 8～9 執行 `validate_workspace.ps1`、同步文件並更新 `CHANGELOG.md`。

## C. 規劃尚未公布課表的未來學期

1. 確認目標學期官方課表尚未公布（MCP／官網皆查無該學期）。
2. 以歷年同學期開課紀錄為依據，檢查歷年是否穩定開課、開課班級、人數、撤選率與授課語言（標記證據等級 `[HISTORICAL_EST]`）。
3. 路線圖中的課程與 `current_plan.status` 標註為 `provisional`（「暫定」），尚未公布之未來選課／畢業新規則同樣維持 `[HISTORICAL_EST]`／`[UNVERIFIED]`，**不為尚未確定的時段提前調動班級，亦不自行推論未公告規定**；待課表與公告發布後再向官方逐班核對定案。
4. 在 `student_profile.json` 的 `open_items` 記一筆「待 `<學期>` 課表公布後核對並定案」。

## D. 重大時間關卡管理

- 所有學業與行政死線（專題申請、實習媒合簽約、語言檢定／標準化考試、雙主修／輔系／轉系申請、留學／推甄送件、獎學金申請、校內英語門檻登錄等）統一維護在 `student_profile.json` 的 `milestones` 與 `open_items`。
- 每次規劃／健檢時檢查未來 1～2 學期內的關卡是否影響選課學分量、作息餘裕或需要新增 `semester_overrides`。

## E. 更改決策模型、新增學期覆寫，或從 v2.0 遷移至 v3.0

依使用者明確指示，分為三種情況處理（**未經使用者同意不得擅自改寫**）：

### 情況 E1：更改基底決策模型（長期規則異動）
1. 更新 `student_profile.json` 的 `decision_model`（`mode`、`tie_break_policy`、`score_margin_for_options`、`hard_constraints`、`objectives`）及 `targets.allow_extended_study`。
2. 同步檢查 `01_要求與目標/` 內之目標說明與 `AGENTS.md` 摘要是否須更新。
3. 執行 `validate_workspace.ps1` 確認新模型無結構或權重錯誤（如 `weighted` 啟用權重總和 = 100）。
4. 於 `CHANGELOG.md` 記錄「決策模型變更」與原因，再依新模型重評受影響學期。

### 情況 E2：新增或調整單一學期覆寫（`semester_overrides`）
1. 在 `decision_model.semester_overrides.<學期>` 新增／更新物件（**必填 `reason`**，可覆寫 `mode`、`hard_constraints_disable`／`hard_constraints_add`、目標權重／層級／優先序）。
2. 注意：**不可停用系統 4 項法規硬約束**；若覆寫後為 `weighted` 模式，啟用目標總權重仍須等於 100。
3. 執行 `validate_workspace.ps1` 確認合法。
4. 於 `CHANGELOG.md` 記錄該學期覆寫原因，並重評該學期課表（必要時進入模式 D 多方案權衡）。

### 情況 E3：從 Schema v2.0 遷移至 v3.0
1. 先備份舊版 `student_profile.json` 至 `paths.archive_dir`（保留舊版，只移不刪）。
2. 依 [decision_framework.md](./decision_framework.md) §6 與使用者逐項確認：硬約束與延畢立場、欲採之 `mode`、軟目標維度與參數、是否加入 `semester_overrides`。
3. 更新 `schema_version` 為 `"3.0"`，以 `decision_model` 取代舊版 `priority_order`，並視資料完整度補齊 `evidence_tier`、`risk_level`、`backups[].replaces` 與 `stress_test`。
4. 執行 `validate_workspace.ps1` 驗證通過，更新 `AGENTS.md` 並於 `CHANGELOG.md` 記錄「Schema v2.0 → v3.0 遷移」。
