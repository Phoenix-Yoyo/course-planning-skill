---
name: course-planning
description: 通用大學課程規劃標準作業流程（SOP）。適用於任何學校、科系與多元目標（準時畢業、留學、推甄、雙主修、輔系、轉系、實習就業、獎學金／GPA 保底、興趣探索等），不依賴單一優先順序。支援彈性決策框架（階梯／分層並列／加權／Pareto 多方案與按學期覆寫）、階段閘門（G-Init 啟動前調查與 G0–G5）、六級證據標籤、三項壓力測試與本機確定性驗證腳本。每當使用者要初始化新規劃資料夾、規劃或調整學期課表、比較多方案權衡、健檢課表風險與備援、查核在學學校最新法規與選課時程、檢查畢業學分或更新成績／規劃文件／儀表板時使用。
---

# 課程規劃通用 SOP（Schema v3.0，向下相容 v2.0）

適用於任何大學、學制、科系與個人目標。核心精神是：**不把任何單一學生的優先順序寫死在流程中**；透過「**硬約束與軟目標分離＋四種可選決策模式＋G-Init 啟動前調查與 G0–G5 階段閘門＋六級證據標籤＋三項壓力測試＋本機確定性驗證腳本**」，確保跨對話、跨學校、跨目標都能產出嚴謹且可稽核的修課規劃。

## 啟動與工作區偵測（新對話／從零開始必做）

不依賴任何對話記憶；所有狀態都在當前工作區檔案內。

1. **確認今天日期與目前學期／階段**：以系統時間判斷所處學期與選課階段（預選／初選／跨系／加退選／停修（撤選）前／學期中／成績出爐）。**若系統日期與使用者口述學期不一致**，須顯著標示時點落差並請使用者確認；**若為從零開始的新專案，須先在 Bootstrap Phase 1 唯讀調查中與使用者確認實際學期與所有前置條件，調查未結束前嚴禁建立目錄或檔案**。
2. **偵測工作區 `student_profile.json`**：
   - 先找 `04_規劃文件/student_profile.json`（預設四資料夾結構）；
   - 若找不到，再掃描工作區其他一級規劃子資料夾內是否已有 `student_profile.json`（相容既有舊結構）。
   - **若都找不到**（空白或剛建立的資料夾）→ 讀 [workspace_bootstrap.md](./references/workspace_bootstrap.md)，**先執行 Phase 1 唯讀調查並通過 `G-Init`，再動工建檔**。
   - **若找到** → 依 `paths` 對應各資料夾路徑；辨識 `schema_version`（`"3.0"` 或相容解讀 `"2.0"`，詳見 [decision_framework.md](./references/decision_framework.md)）；先讀 `open_items` 與 `CHANGELOG.md` 最近幾筆。
3. **載入學校 Adapter（若有）**：
   - 若 profile 的 `school_adapter` 非空，讀取對應 [references/adapters/](./references/adapters/README.md) 檔案（`references/adapters/<school_adapter>.md`），套用該校專屬的查詢工具、腳本與官方查核清單。
   - 若無對應 adapter，直接使用網路搜尋工具查核在學學校官方教務與選課網頁。
4. **情境路由**：

| 使用者需求 | 執行流程 |
| :--- | :--- |
| 新專案／空白資料夾從零開始 | [workspace_bootstrap.md](./references/workspace_bootstrap.md) Phase 1 唯讀調查（未通過 `G-Init` 前不建檔）→ 通過 `G-Init` → Phase 2 建檔與驗證 → 步驟 10（**模式 C：初始化模式**） |
| 整學期課表規劃／調整課表 | 完整流程：步驟 1～10（若 Gate G4 觸發多方案 → 先輸出 **模式 D**；拍板後再走 **模式 A：定案模式**） |
| 比較多種排課取捨／無法決定唯一排序 | 步驟 1～6 → 步驟 10（**模式 D：多方案權衡決策模式**，唯讀不改檔） |
| 檢查現有課表可用性、風險與備援（唯讀） | 載入 profile、`CHANGELOG.md`、當期課表 → 步驟 1（腳本驗算）、2、3、4、5、7 → 步驟 10（**模式 B：健檢模式**）；**不改檔、不寫 CHANGELOG** |
| 學期結束、成績出爐、更新成績 | [semester_rollover.md](./references/semester_rollover.md) 的 A → 回到步驟 1 |
| 選課階段當下／結果處理 | 步驟 3、4、7（即時人數核對與志願順序）；結果確定後執行 rollover B |
| 單課查詢／比較／找備援 | 步驟 3（若涉及選課規則）＋ 4 ＋ 7；未改定案不需跑步驟 9 |
| 畢業學分／目標門檻檢查 | 步驟 1 ＋ 3 ＋ 5 |
| 規劃尚未公布課表的未來學期 | [semester_rollover.md](./references/semester_rollover.md) 的 C（標 `provisional`「暫定」） |
| 更改決策模式／新增學期覆寫／v2.0 遷移至 v3.0 | [semester_rollover.md](./references/semester_rollover.md) 的 E ＋ [decision_framework.md](./references/decision_framework.md) §6 |
| 純更新文件／儀表板 | 步驟 9 ＋ `validate_workspace.ps1` |

5. **收尾**：凡有修改檔案，結束前必更新 `CHANGELOG.md` 與 `student_profile.json` 的 `open_items`／`last_updated` 並重跑本機驗證腳本；**唯讀檢查／純查詢／模式 D 權衡展示不修改檔案、不寫 CHANGELOG**。

---

## 階段閘門（Stage Gates `G-Init` 與 G0–G5）

每個閘門未通過時執行對應 Hard-Stop，**不得跳關、偷跑建檔或強行標記為 `confirmed`（定案）**：

| 閘門 | 檢查階段 | 通過條件 | 未通過之 Hard-Stop 處置 |
| :--- | :--- | :--- | :--- |
| **G-Init. 啟動前調查** | 新專案建檔前（Bootstrap Phase 1） | 預設使用者零情報，經白話漸進引導完成工作區盤點與時點確認、學籍與 `decision_model` 定案（未知可采 `pareto` 起步）、adapter 判定與 A～E 法規代查，且白話確認總表獲使用者同意 | **嚴禁建立資料夾、搬檔或寫入任何檔案**；改輸出 **模式 C-1**（白話調查進度與待確認問題），待使用者同意後再進入 Phase 2（除非使用者明文要求先建空白骨架並標 `blocked`） |
| **G0. 工作區基線** | 步驟 1 | `student_profile.json` 語法合法、必要路徑存在、已完成基線腳本檢查（或明註受限） | 語法錯誤或檔缺失 → 停止改排，先修復基準檔（狀態 `blocked`） |
| **G1. 法規與證據查核** | 步驟 3 | 已上網查核 A～E 五大類最新法規、無截斷 URL、無未解之重大法規條文衝突、無自行解讀或推論補白 | 關鍵法規 `[UNVERIFIED]`、有重大衝突或依賴原文未載推論 → 禁止標為 `confirmed`（降級為 `provisional`／`draft`） |
| **G2. 決策模型完整** | 步驟 2 | `decision_model.mode` 已設定且欄位合法（`weighted` 總和=100），或合法 v2.0 `priority_order` 相容模式 | `mode` 為空／無效／權重總和錯誤 → 阻擋排課裁決，先與使用者確認決策模型 |
| **G3. 硬約束零違反** | 步驟 5 | 系統 4 項法規硬約束＋所有啟用之自訂 `hard_constraints` 全數通過 | 任一硬約束違反或硬約束彼此互斥 → 宣告 `INFEASIBLE`，列出衝突與放寬選項 |
| **G4. 多方案權衡決策** | 步驟 6 | 明確判定為單一勝出方案，或已由使用者從模式 D 權衡矩陣拍板選定 | 觸發多方案條件（並列／分差過小／`pareto`／違反 `min_acceptable`）→ 停止改檔，輸出 **模式 D** 待選邊 |
| **G5. 驗證與獨立審查** | 步驟 8 | `validate_workspace.ps1 -Strict` 零 ERROR（定案零 WARN）、三項壓力測試完成、獨立審查非「不可靠」 | 任一 ERROR 或「不可靠」→ 退回修正，禁止宣稱定案 |

---

## 六級證據標籤（Evidence Tiering）

所有關鍵數字、法規條件、課程時段／人數／風險判斷與資格資訊，皆須標明證據等級：

| 證據標籤 | 定義 | 典型來源 |
| :--- | :--- | :--- |
| `[OFFICIAL_VERIFIED]` | 經最新官方網頁／公告 PDF／公開課表系統直接核對 | 教務處法規 PDF、當期課程查詢系統即時輸出 |
| `[TRANSCRIPT_VERIFIED]` | 經工作區正式成績單 PDF 或系統存證截圖核對 | `paths.transcripts_dir` 內文件 |
| `[TOOL_CACHED]` | 來自 MCP 或第三方快取，未直接向官網核實 | MCP 快取資料（**不可單獨採信為法規或即時人數依據**） |
| `[HISTORICAL_EST]` | 依歷年同期開課／停修／人數資料推估 | 歷年開課紀錄（須註明樣本年數與同教師組合） |
| `[USER_STATED]` | 使用者口述提供，尚未附正式文件佐證 | 對話陳述（須提醒補存證） |
| `[UNVERIFIED]` | 查無官方資料、未登入受限或尚待核對 | 權限牆、CAPTCHA、尚未公布課表 |

**計畫狀態（`current_plan.status`）之最低證據要求**：
- `confirmed`（正式定案）：法規與當期關鍵課表欄位須達 `[OFFICIAL_VERIFIED]`，已修課須達 `[TRANSCRIPT_VERIFIED]`，且不得有關鍵欄位 `[UNVERIFIED]`。
- `provisional`（暫定規劃，如尚未公布課表之未來學期）：允許 `[HISTORICAL_EST]`，須明列待核對項目。
- `draft`（草稿）／`options_pending`（待使用者自模式 D 拍板）：允許存在 `[USER_STATED]` 或 `[UNVERIFIED]`，須逐項標註。
- `blocked`（閘門阻擋）：存在未解硬衝突、JSON 損毀或關鍵法規矛盾，不可作為選課依據。

---

## 0. 通用鐵則

1. **硬約束零違反、決策模型以檔案為準、不預設立場**：
   - 取捨與評估依 [decision_framework.md](./references/decision_framework.md) 解析後之「有效決策模型」（基底 `decision_model` + `semester_overrides[學期]`；或舊版 v2.0 `priority_order` 自動轉譯為 `lexicographic` 相容模式）。
   - **嚴禁把單一優先順序（例如「準時畢業永遠優先」）當作預設假設**；若未設定決策模型，觸發 Gate G2 阻擋並詢問使用者。
   - 若觸發多方案條件，必須呈現權衡矩陣交由使用者決定，不得越權替使用者拍板。
2. **先調查結束、再動工修改／建檔（預設零情報白話引導）**：既有專案先讀後改（所有學籍、規則、已修課、目標與待辦都以檔案為準；與使用者口述衝突時先指出差異再確認）；從零開始的新專案預設使用者不熟校規與專有名詞，須採白話漸進引導（Round 1～3）並由 AI 主動上網代查校規，**禁止術語轟炸**；在白話確認總表獲使用者同意通過 `G-Init` 前，不得建立目錄或寫檔。
3. **每次必查在學學校最新法規，嚴禁自行解讀（強制）**：不論整學期規劃、調整課表或唯讀健檢，每次皆須依 [regulation_check.md](./references/regulation_check.md) 主動上網查核最新選課辦法、學則／畢業門檻、修法公告與當期時程；**不可只憑舊快照、Adapter 或記憶，更嚴禁對法規原文未載事項自行解讀、延伸推論或以「一般通例」補白**（原文未明載或有歧義者一律標 `[UNVERIFIED]` 並請使用者洽權責單位確認）。
4. **多來源與衝突揭露**：
   - 法規、修法生效日與選課時程 → **在學學校官方最新網頁／PDF**（`[OFFICIAL_VERIFIED]`）為準。
   - 選課人數、時段、教師、是否開課 → **學校官方課程系統** 為準（MCP／第三方爬蟲僅為 `[TOOL_CACHED]`）。
   - 個人進階目標門檻（留學、推甄、雙主修、獎學金、交換等） → **目標機構最新簡章／官方文件** 為準。
   - 已修成績與已送出志願 → 工作區 `paths.transcripts_dir`（`[TRANSCRIPT_VERIFIED]`）為準。
   - 來源衝突必明列差異並標註證據等級；查不到一律寫 `[UNVERIFIED]`，嚴禁編造。
5. **先確定性驗證再定案**：每次規劃與定案前須執行本機免連網腳本 `scripts/validate_workspace.ps1`（驗算 JSON、學分、衝堂、重複修課、URL 完整性、決策模型與閘門狀態），再完成獨立審查。
6. **一處改、處處同步**：課表或目標變動時，依 `paths` 同步所有相關規劃文件、儀表板（若有）與 `CHANGELOG.md`。
7. **保留舊版**：被取代的文件或舊草稿移至 `paths.archive_dir`（`舊版封存/`），不直接刪除。
8. **網路與權限紀律**：一般法規與公告查詢使用網路搜尋工具；若需執行校方查詢腳本而在沙盒內受阻（如 DNS 失敗），須經使用者同意再以沙盒外方式執行；遇到須登入、權限牆或驗證碼時立即停止並標 `[UNVERIFIED]`，不得繞過。

---

## 1. 偵測工作區與基線驗算（Gate G0）

- **完整規劃／學期輪替**：讀取 `student_profile.json`、`README.md`、`paths.goals_dir`（若有）、`paths.regulations_dir` 內快照與公告、`paths.planning_dir` 內規劃文件、`paths.transcripts_dir` 最新成績單與志願截圖、`CHANGELOG.md` 最近紀錄。
- **輕量健檢／單課查核**：先讀 `student_profile.json`、`CHANGELOG.md`、當期課表檔；需核對學分、法規或志願時再補讀其餘檔案與截圖。
- **執行本機基線驗證**（免連網）：
  ```powershell
  pwsh -NoProfile -File "<skill_dir>/scripts/validate_workspace.ps1" -WorkspacePath "<workspace_dir>"
  ```
  若受環境限制無法執行 `pwsh`，須於回報中明確註記「驗證腳本未經執行，改為人工逐項核對」。

整理「現況摘要」：已修／在修學分、畢業缺口、進階目標進度、現行課表與待辦。若 profile 與文件不一致，先指出並修正再繼續。

## 2. 定義本次任務與解析有效決策模型（Gate G2）

1. 一句話寫出：**目標學期 ＋ 目標學分（或彈性範圍）＋ 本次要解決的問題 ＋ 計畫預期狀態**。
2. 依 [decision_framework.md](./references/decision_framework.md) §3 解析本學期有效決策模型：
   - 若為 v3.0：`Effective Decision Model(semester) = Base decision_model + semester_overrides[semester]`；
   - 若為 v2.0（無 `decision_model` 但有 `priority_order`）：自動轉譯為 `lexicographic` 相容模式並標註 `[COMPAT: v2.0 priority_order → lexicographic]`；
   - 若 `decision_model.mode` 為空／無效或 `weighted` 總和不等於 `100` → **觸發 Gate G2 阻擋**，停止排課裁決並請使用者補齊設定。
3. 明確列出本次生效的：**決策模式**、**硬約束清單（系統 4 項＋自訂）**、**軟目標與參數（`priority`／`tier`／`weight`／`min_acceptable`）**，以及是否套用 `semester_overrides`。

## 3. 強制上網查核在學學校最新法規與當期時程（Gate G1）

依 [regulation_check.md](./references/regulation_check.md) 執行：
- 使用網路搜尋工具查核五大類別（A～E）最新選課辦法／當期時程、學則與入學年度課綱畢業門檻、停修／重修／同名重修規則、跨系／跨院／跨部／上修限制，以及個人進階目標最新簡章（若有）。
- 為每筆法規標記**證據等級**（`[OFFICIAL_VERIFIED]`／`[TOOL_CACHED]`／`[UNVERIFIED]`）與**完整未截斷 URL**。
- 僅忠實引用官方網頁或公告 PDF **明文記載**的條文與條件，**不得自行解讀或推論原文未載之細節**；重大法規衝突未解或關鍵項目 `[UNVERIFIED]` 時，**觸發 Gate G1**，禁止標記 `confirmed`。
- 若屬會改檔的任務，同步更新法規快照與 `regulation_check_policy.last_checked`。

## 4. 候選課蒐集、證據標記與風險分級

- **有校方 adapter**：依 `references/adapters/<school_adapter>.md` 呼叫對應工具／腳本並注意該校工具限制。
- **無校方 adapter**：使用網路搜尋工具查該校官方課程系統與教學大綱；若官網需登入或無法直接存取，請使用者提供查詢結果截圖或匯出檔。

每門候選課記錄：課程代碼／流水號、名稱、學分、教師、班別、時段、查詢日與人數／上限、歷年停修（撤選）紀錄（如有公開，**須核對同教師組合實際開課學期數**）、評分方式、歸屬類別、**證據等級（`evidence_tier`，JSON 欄位使用不含方括號的純字串如 `"OFFICIAL_VERIFIED"`）**、**風險分級（`risk_level`: `low` / `medium` / `high` 與 `risk_reasons`）**、是否允許重複修習（`repeatable`）、資料來源。

**風險分級標準**：
- `high`：接近或超過名額上限需抽籤、歷年停修（撤選）偏高、外系／上修限制嚴格、純大考且先修基礎落差大，或關鍵資訊 `[UNVERIFIED]`。
- `medium`：有一定選課競爭或評分負擔、具部分先修銜接壓力。
- `low`：依當期官方選課辦法／公告確認具優先或保障名額（如系統已帶入之本班必修）、評分穩定、時間與基礎皆充足。

**通用防誤判規則**：
- **有公開人數與停修（撤選）欄位的學校**：尚未開學的學期當期停修（撤選）欄必為 `0`，不代表零風險，須參考歷年紀錄（`[HISTORICAL_EST]`）；分發／抽籤前人數欄為 `0` 可能代表尚未分發，不代表無人選；上限常在備註欄或大綱，查無則寫「上限未公布」。
- **無公開停修（撤選）欄位的學校**：勿編造撤選率，改依評分方式、先修難度、歷年授課評價、加選人數／名額比例或使用者提供之資料評估風險。

## 5. 硬約束篩選與動態目標評估（Gate G3）

1. **硬約束零違反檢查（先決條件）**：
   - 系統 4 項法規硬約束：`no_time_conflict`（含 `recurring_busy_slots`）、`credit_bounds`、`no_duplicate_passed_course`、`prerequisites_met`。
   - 所有啟用之使用者自訂 `hard_constraints`（例如獎學金 GPA 底線、準時畢業紅線、申請死線、最低學分等）。
   - 若無法同時滿足所有硬約束 → **宣告 `INFEASIBLE`**，逐條列出衝突約束與可能的放寬選項，不得自行妥協。
2. **動態依 `decision_model.objectives` 逐項評估**：
   - **不再使用固定五項清單**；完全依據步驟 2 解析出的 `objectives[]` 逐項定義指標、量化或質化評估各候選課與課表組合的表現。
   - 若評估涉及畢業學分盤點，一律以規劃文件手算總帳與入學課綱為準（核對各類別已修＋在修＝歷年學分總和），並檢查所有適用的非學分要求（體育階段／順序、通識領域／上限、語言門檻、跨域或副修規定、專題／實習等）。若使用自動化檢核工具，其結果須與人工總帳交叉核對。
   - 若目標涉及多種官方／保守換算口徑（如國外 ECTS 換算），應全部列出並標明採納依據。

## 6. 排課與多方案權衡閘門（Gate G4）

1. 排出候選週課表（週一～日各節次），套用 `recurring_busy_slots`。
2. 逐班核對實際上課時段與教室（標註證據等級）。
3. 依步驟 2 解析之有效決策模式評估所有可行方案：
   - 檢查 [decision_framework.md](./references/decision_framework.md) §5 的**五項多方案觸發條件**（`pareto`、`tiered` 同層衝突、`lexicographic` 同順位衝突、`weighted` 分差 `<= score_margin_for_options` 或違反 `min_acceptable`、使用者要求比較）。
   - **若觸發多方案條件且 `tie_break_policy == "present_options"`（預設）** → **停止修改任何檔案**，整理 2～3 個非支配權衡方案，直接輸出 **§10 模式 D（多方案權衡決策模式）** 交由使用者拍板！
   - 若無觸發多方案條件（或使用者已選定方案），繼續執行步驟 7。

## 7. 風險分級備援、壓力測試與選課時程

### 7.1 風險分級備援
- `high` 風險課：**強制**提供同時段或可行之對稱備選（填妥 `replaces`、`course_id`、`code`、`name`、`credit`、`teacher`、`slots`、`trigger`、`cascade`）。
- `medium` 風險課：**建議**提供備選方案。
- `low` 風險課：選用備選。

### 7.2 三項強制最壞情境壓力測試（寫入 `current_plan.stress_test`）
1. **S1（抽籤／搶課全落選）**：假設所有需抽籤或限額緊張的課程全數落選、且無備援遞補時，剩餘確定學分是否仍高於法定最低學分（`credit_limits.min_per_semester`）？記錄 `lottery_fail_min_credits`。
2. **S2（期中停修與擋修連鎖）**：假設任一門 `high` 風險課於期中停修（撤選），停修後學分是否仍達最低門檻？是否觸發下學期擋修或延誤關鍵死線／自訂硬約束？記錄 `midterm_withdraw_min_credits` 與 `prereq_chain_impact`。
3. **S3（備援切換後硬約束邊界）**：逐一模擬每筆備援替代原課後，是否仍維持零衝堂（含 `recurring_busy_slots`）、不觸發重複修課、且總學分仍在法定上下限內？記錄 `backup_constraint_safe`（布林值）。

三項皆完成且無違反法定下限／無法承受之硬衝突時，標記 `stress_test.pass = true`；否則明列風險與補救措施。

### 7.3 選課時程
列出各選課階段的日期、操作系統、動作與志願順序（並標註證據等級）。

## 8. 確定性驗證與交付前獨立審查（Gate G5）

1. **執行本機確定性驗證腳本**：
   ```powershell
   # 一般草稿／健檢
   pwsh -NoProfile -File "<skill_dir>/scripts/validate_workspace.ps1" -WorkspacePath "<workspace_dir>"
   # 欲標記 confirmed 定案前，強制加 -Strict（WARN 亦視為失敗）
   pwsh -NoProfile -File "<skill_dir>/scripts/validate_workspace.ps1" -WorkspacePath "<workspace_dir>" -Strict
   ```
   （若受限無法執行 shell，須於回報明確註記「腳本未經工具驗證」。）
2. **獨立審查**：依 [independent_audit.md](./references/independent_audit.md) 執行 7 大面向複查（重大定案或新專案初始化後，若環境支援零記憶 subagent，建議另派獨立審查員執行唯讀複查）。

## 9. 同步文件（改動課表或規則時必做）

依 `student_profile.json` 的 `paths` 同步所有受影響檔案：
1. `student_profile.json`（`decision_model` 若有異動、`current_plan` 含 `stress_test`、`taken_courses`、`regulation_check_policy.last_checked`、`open_items`、`last_updated`）
2. `paths.goals_dir`（若有目標、門檻、硬約束或決策模型異動）
3. 法規快照（`paths.regulations_dir/regulations_snapshot.md`：更新證據等級、條文摘要與查核日期）
4. `paths.planning_dir` 內受影響的規劃文件（`03_*` 當期課表、`04_*` 長期路線圖、`02_*` 目標對照、`01_*` 畢業盤點、`00_*` 總覽與最後更新日期）
5. `paths.dashboards` 中列出的互動儀表板（若有）
6. `README.md`（若檔案或結構說明有變動）
7. `paths.changelog`（`CHANGELOG.md` 最上方新增一筆）

同步完成後重跑 `validate_workspace.ps1` 確認零錯誤，並搜尋舊課號、舊學分、舊日期確認無殘留矛盾數字。

## 10. 標準輸出格式

### 模式 A：規劃定案模式（已通過 G0–G5 並改動檔案時使用）
1. **結論與閘門狀態**：最終課表＋總學分＋`status`＋G0–G5 通過狀態（一段話）
2. **有效決策模型摘要**：本次套用之 `mode`（基底＋`semester_overrides` 或 `[COMPAT]` 提示）、硬約束清單、軟目標參數
3. **最新法規查核結果**：查詢日、發布單位／完整 URL、證據等級、有無異動
4. **硬約束檢核與取捨說明**：硬約束全數結果＋依有效決策模型說明哪些軟目標被取捨或延後
5. **變更清單**：與上一版差異（新增／移除／改時段，附原因）
6. **課表表**：課程代碼／流水號｜名稱｜學分｜歸屬｜時段｜教師｜查詢日人數／上限｜風險分級｜證據等級｜來源
7. **目標維度評估**：逐項對應 `decision_model.objectives`（加權模式須列得分明細）
8. **風險、備援與三項壓力測試（S1／S2／S3）**（含觸發條件與連動影響）
9. **本機驗證腳本與獨立審查結果**（含未驗證項目與資料衝突）
10. **待辦、日期與已同步的檔案**

### 模式 B：唯讀健檢模式（檢查現有課表、不改檔時使用）
1. **結論與閘門狀態**：課表目前是否可用、總學分、`status`、G0–G5 狀態與最大風險（一段話）
2. **有效決策模型摘要**：現行 `mode`（含覆寫或 `[COMPAT]` 提示）
3. **最新法規查核結果**：查詢日、發布單位／完整 URL、證據等級、有無異動
4. **課表核對、人數與證據等級**：課程代碼／流水號｜名稱｜學分｜時段｜教師｜人數／上限｜風險分級｜證據等級｜狀態
5. **硬約束與自訂目標檢核**
6. **風險、備援與三項壓力測試（S1／S2／S3）**
7. **本機驗證腳本結果、資料衝突與未驗證項目**
8. **待辦與日期**（來自 `open_items` 與 `selection_stages`）

### 模式 C：新專案初始化模式（空白資料夾從零建立時使用）

#### 階段 C-1（調查中／未過 `G-Init`，唯讀不建檔）
> **表達原則**：全程使用白話說明，**避免直接丟出未解釋的 JSON 欄位名或模式英文術語**；對尚未確定的項目提供「不知道也可安全推進」的選項。
1. **狀態宣告**：明確告知「目前處於啟動前唯讀調查階段，尚未建立任何資料夾或檔案」。
2. **工作區盤點與時點提醒**：列出已掃描到的既有檔案、建議歸檔位置，以及系統日期與口述學期落差（若有）。
3. **法規初查摘要（白話）**：AI 代查到的五大類別（A～E）重點（附發布單位、完整未截斷 URL、證據等級與重大發現／衝突）。
4. **學校 Adapter 判定**：白話說明是否有現成工具可協助查課表。
5. **白話待確認問題（或 Round 3 確認總表）**：尚缺的基本學籍、延畢態度與硬底線、衝突處理方式（含「暫時不確定，以後給我 2～3 種排法挑」選項）、固定忙碌時段與手邊資料；待使用者確認總表同意後再進入 Phase 2 建檔。

#### 階段 C-2（已過 `G-Init` 完成建檔交付）
1. **結論與時點提醒**：確認已通過 `G-Init`、已完成之目錄與基準檔。
2. **已建立檔案清單**：四資料夾結構與所有初始化檔案（含已確認歸檔項目）。
3. **已拍板之決策模型**：hard constraints、決策模式、軟目標參數與選填之 `semester_overrides`（若屬明文例外先建骨架，須顯著標註 `status: blocked`）。
4. **最新法規查核結果**：五大類別（A～E）查詢日、完整 URL、證據等級、狀態。
5. **基線腳本驗證結果**（`validate_workspace.ps1` 摘要）。
6. **接下來需要使用者補提供的資料**（依急迫度排序：成績單／在修課、正式課綱表、非學分門檻進度與待辦）。

### 模式 D：多方案權衡決策模式（Gate G4 觸發時使用，唯讀不改檔）
1. **觸發原因**：明確指出為何不擅自替使用者決定（如 `pareto`／同層衝突／同順位並列／`weighted` 分差 `<= margin`／違反 `min_acceptable`）
2. **有效決策模型與共同通過之硬約束**：確認以下所有候選方案皆零違反硬約束
3. **多方案權衡矩陣**：依 [decision_framework.md](./references/decision_framework.md) §5 比較 2～3 個非支配方案（含總學分、各目標表現、壓力測試 S1／S2／S3、主要獲益與主要代價）
4. **各方案關鍵課程差異與風險／證據等級**
5. **請使用者拍板的明確問題**：指出若選方案 A／B／C（或微調權重／放寬某項約束），後續將如何定案並同步檔案
