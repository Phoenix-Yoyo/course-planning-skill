# 學期輪替與特殊情境流程（通用版）

用於 `course-planning` skill。不依賴對話記憶：所有狀態都保存在 `student_profile.json`、`CHANGELOG.md` 與 `paths` 指向的各規劃文件內。

## A. 學期結束／成績出爐

1. 取得正式成績單 PDF 與系統截圖（GPA、班排／系排、通識向度進度等），放入 `paths.transcripts_dir`（如 `<學期>_學生成績單.pdf`、`歷年GPA截圖_YYYY-MM-DD.png`）。
2. 更新 `student_profile.json`：
   - 將剛結束學期的課程從 `taken_courses.in_progress` 搬入 `taken_courses.completed.<學期>`，補上實際成績；
   - 更新 `student.current_semester`、`student.planning_target_semester`、`last_updated`；
   - 撤選（停修）、不及格或漏修項目寫入 `withdrawn`／`missing_known`。
3. 更新 `00_*`（成績表、累計學分、GPA、排名、最後更新日期）。
4. 更新 `01_*` 畢業總帳：「在修」改為「已修」，重算各類別缺口，並核對「歷年學分加總＝總帳合計」。
5. 更新 `02_*`（若有進階目標對照表）：將已完修課程標記完成並填入實際分數，重算目標進度與換算指標。
6. 風險檢核：
   - 有沒有低於目標分數線的關鍵課？是否影響申請／排名？
   - 有沒有不及格？不及格需補重修且重排後續學期的先修鏈。
7. 回到主流程步驟 1～10，確認下一學期規劃（含最新法規查核）。

## B. 選課階段結束後（預選／初選／跨系／加退選結果出爐）

1. 對照教務系統實際結果與截圖，更新 `student_profile.json` 中 `current_plan.courses[].stage`。
2. 落選課啟動對應備援；連動影響的課程（衝堂替代、後續學期對稱互換）一併更新。
3. 存證截圖放入 `paths.transcripts_dir/<學期>_<階段>_<日期>/`，依序編號命名。
4. 在加退選截止前，再次向學校官方課程系統核對最終課表（時段、人數、教師、教室）。
5. 學期初確認所有行政認列事項（如跨系認列／修法是否生效／抵免核准等），記錄於 `open_items` 或 `CHANGELOG.md`。
6. 依主流程步驟 9 同步文件並更新 `CHANGELOG.md`。

## C. 規劃尚未公布課表的未來學期

1. 確認目標學期官方課表尚未公布（MCP／官網皆查無該學期）。
2. 以歷年同學期開課紀錄為依據，檢查歷年是否穩定開課、開課班級、人數、撤選率與授課語言。
3. 路線圖中的課程標註「暫定」，**不為尚未確定的時段提前調動班級**；待課表公布後再向官方逐班核對定案。
4. 在 `student_profile.json` 的 `open_items` 記一筆「待 `<學期>` 課表公布後核對並定案」。

## D. 重大時間關卡管理

- 所有學業與行政死線（專題申請、實習媒合簽約、語言檢定／標準化考試、雙主修／輔系／轉系申請、留學／推甄送件、校內英語門檻登錄等）統一維護在 `student_profile.json` 的 `milestones` 與 `open_items`。
- 每次規劃／健檢時檢查未來 1～2 學期內的關卡是否影響選課學分量或作息餘裕。

## E. 使用者更改優先順序或規劃規則

若使用者明確更改 `priority_order`、學分策略、換算係數或其他長期規則：
1. 先更新 `student_profile.json` 對應欄位（如 `priority_order`、`targets`、`credit_limits`）。
2. 確認是否同步調整 `AGENTS.md` 中的專案規則摘要。
3. 在 `CHANGELOG.md` 記錄「規則變更」與原因，再依新規則重新評估受影響學期。
