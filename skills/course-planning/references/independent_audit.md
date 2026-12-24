# 交付前獨立審查 SOP（Independent Audit — Gate G5）

為降低單一 AI 在法規數字誤讀、偷渡未定義優先順序、算術遺漏、證據等級混用或來源溯源不全上的風險，在重大課表定案、新專案初始化完成後，建議由**另一位不帶先前對話記憶的審查者**（若環境支援 subagent）或主助理切換至唯讀檢查視角，依下列 **7 大面向**逐項複查。

## 審查七大面向

### 1. 結構、JSON Schema、`G-Init` 與本機驗證腳本
- 確認工作區目錄（預設四資料夾或 `paths` 指定目錄）、`AGENTS.md`、`README.md`、`CHANGELOG.md` 與 `student_profile.json` 皆齊全。
- **若為新專案初始化交付**：確認已走完 `G-Init` 啟動前調查（`regulations_snapshot.md` 已完成五大類別初查且非全數空白），除非使用者明文要求先建空白骨架並將 `current_plan.status` 標為 `blocked`。
- 確認已執行本機確定性驗證腳本（欲標記 `confirmed` 時須加 `-Strict`）：
  ```powershell
  pwsh -NoProfile -File "<skill_dir>/scripts/validate_workspace.ps1" -WorkspacePath "<workspace_dir>" -Strict
  ```
  若受沙盒或權限限制無法執行 shell，必須於回報明確標註「驗證腳本未經工具執行」。
- 確認腳本**無任何 `ERROR`**（若為 `confirmed`，亦須無 `WARN`）；確認無編造個人姓名、學號、成績、排名或未查證之即時選課人數。

### 2. 決策模型與多方案合規性（`G-Init` / Gate G2 / G4）
- 確認本次排課取捨確實依據有效決策模型（基底 `decision_model` + `semester_overrides[學期]`，或明確標註 `[COMPAT]` 之 v2.0 `priority_order`）。
- **若為新專案初始化交付**：確認 `decision_model.mode` 與 `objectives` 已由使用者確認且非 `null`（`blocked` 明文例外除外）；未完成 `G-Init` 即擅自建檔並填寫假設模型者，**不可評為「高可靠」**。
- **嚴禁偷渡未定義的單一優先順序**（例如使用者採 `weighted` 或 `pareto`，卻暗中以「準時畢業第一優先」強行否決其他合理方案）。
- 檢查所有硬約束（系統 4 項＋自訂 `hard_constraints`）是否零違反；若有互斥是否如實宣告 `INFEASIBLE`。
- 若符合 [decision_framework.md](./decision_framework.md) §5 之多方案觸發條件，確認未擅自改檔定案，而是已輸出 **模式 D（多方案權衡決策模式）** 交由使用者拍板。

### 3. 法規原文數字與條件獨立複查（Gate G1）
- 針對至少 3 項最關鍵規定（例如學分上下限與超修門檻／核可條件、跨系／上修規則、目標學程先修缺口上限與語言／標準化檢定效期），重新查核官方原文。
- 檢查所有數值與條件是否精確對照條文（不得模糊改寫，亦不得遺漏前置條件或效期限制）。
- 若前次標註「查無官方公告」，審查者須至少換一組官方網域關鍵字再查一次，確認非漏查。

### 4. 課程資料抽驗與證據等級一致性
- 獨立抽驗至少 3 門關鍵候選課的代碼、名稱、學分、修別、教師與時段。
- 核對歷年停修（撤選）或評價敘述是否對應**同教師組合的實際開課學期數**，避免把整門課的歷史資料套用到僅任教部分年度的教師組合。
- 確認六級證據標籤使用正確：MCP 快取不可誤標為 `[OFFICIAL_VERIFIED]`、使用者口述不可誤標為 `[TRANSCRIPT_VERIFIED]`；欲標記 `confirmed` 之課表不可含關鍵欄位 `[UNVERIFIED]`。

### 5. 三項壓力測試（S1／S2／S3）與高風險備援驗算
- 確認所有 `risk_level: "high"` 課程皆已在 `current_plan.backups` 中提供對應備援（含 `replaces` 或清楚 `trigger`）。
- 獨立驗算 `current_plan.stress_test`：
  - **S1（抽籤／搶課全落選）**：剩餘確定學分計算無誤且與法定最低學分正確比較；
  - **S2（期中停修與擋修連鎖）**：撤選後學分與後續先修／硬約束連鎖評估合理；
  - **S3（備援切換後硬約束邊界）**：模擬逐一換入備援課後，確認無衝堂（含 `recurring_busy_slots`）、無重複修課、無超出學分上下限。

### 6. 跨檔算術與溯源一致性
- 逐項驗算 `student_profile.json`、`regulations_snapshot.md`、`00～04_*.md` 與 `CHANGELOG.md` 之間的：總學分與各類別加總、當期課表學分、衝堂矩陣、關鍵死線日期、`open_items` 筆數。
- **溯源完整性**：凡出現於 `01_*`、`02_*` 等規劃文件中的關鍵門檻數字（例如最低學分、先修缺口上限、補課上限），皆必須在 `regulations_snapshot.md` 中找得到對應來源；查無出處者一律補查或降級標記為 `[UNVERIFIED]`。

### 7. 規範、URL 完整性與權限紀律
- 確認 `regulations_snapshot.md` 符合雙日期規則、證據等級欄與 A～E 五大類別對應。
- **禁止截斷 URL**：不可使用 `...` 或 `…` 省略網址片段；每筆轉址或官方連結皆須同時記錄「發布單位＋網頁／PDF 完整標題＋完整 URL」。
- 確認遵循沙盒與權限紀律，未嘗試繞過登入或驗證碼。

---

## 可靠度分級與缺陷修正順序

| 評級 | 判定標準 |
| :--- | :--- |
| **高可靠** | 七大面向全數通過；`validate_workspace.ps1 -Strict` 零 ERROR 零 WARN；無條文數字錯誤、無偷渡優先順序、無未溯源數字、無跨檔矛盾 |
| **有條件可靠** | 骨架、硬約束與腳本零 ERROR，但存在部分 `[UNVERIFIED]` 欄位（非 `confirmed`）、中低嚴重度遺漏或輕微誤述；須依清單修補後方可定案 |
| **不可靠** | `validate_workspace.ps1` 出現任一 `ERROR`、偷渡未定義的單一優先順序、重大法規條文錯誤、編造個人資料／成績／人數、漏算衝堂／畢業學分重大錯誤，或把 `[UNVERIFIED]` 偽裝為 `confirmed`；**必須退回重做** |

**缺陷修正順序**：先修「高嚴重度（腳本 ERROR／硬約束違反／條文數字錯誤／偷渡優先順序／證據造假）」→ 再修「中嚴重度（漏查公告／截斷 URL／缺少高風險備援／壓力測試遺漏）」→ 最後修「低嚴重度（措辭精確度／工具輔助資訊）」。修正後須重跑 `validate_workspace.ps1`、同步受影響檔案並更新 `CHANGELOG.md`。
