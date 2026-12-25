# 學校 Adapter：國立臺北科技大學（NTUT）

當 `student_profile.json` 的 `school_adapter` 為 `"ntut"` 時載入本檔。

## 1. 官方網域與法規查核入口

- 教務處法規／公告：`oaa.ntut.edu.tw`（法規總覽：`https://oaa.ntut.edu.tw/p/412-1008-12780.php?Lang=zh-tw`）
- 課程查詢系統：`aps.ntut.edu.tw`（`https://aps.ntut.edu.tw/course/tw/Subj.jsp?format=-2&year={year}&sem={sem}`）
- **注意**：`ntut-course` MCP 的法規工具（`get_regulation_categories`／`search_regulations`／`get_regulation_details`）可快速查詢法規編號（如 `A1`、`E1`、`E3`）、修訂日期與官方中英文 PDF 連結作為起點（標記 `[TOOL_CACHED]`）。啟動初期 `get_data_freshness` 的 `regulations` 可能為內建備援（`is_cached: false`、`last_fetch_source: "fallback"`、`last_updated: null`），**呼叫 `refresh_cache` 可即時向 `oaa.ntut.edu.tw` 刷新為 `live`**（`is_cached: true`、附 `last_updated` 時間戳）；但即使為 `live`，工具仍僅回傳目錄中繼資料與連結（不含條文內文與當期選課公告），每次規劃／健檢仍必須依 [../regulation_check.md](../regulation_check.md) 主動上網核對 `oaa.ntut.edu.tw` 原文與官方公告 PDF。

## 2. `ntut-course` MCP 工具總覽與最新實測注意事項

透過 MCP 伺服器 `ntut-course` 呼叫下列 **21 支工具**（各 AI 客戶端的 MCP 工具呼叫介面可能不同）；`year`、`sem` 參數皆傳字串（如 `"115"`、`"2"`）。（以下實測日期：`2026-12-25`，抽測 `114/1`、`115/1`、`115/2`，涵蓋全 21 支工具與 `refresh_cache` 即時刷新）

### 2.1 可用工具總覽（21 支）

| 分類 | 工具名稱 | 關鍵參數／用途 |
| :--- | :--- | :--- |
| **課程搜尋與查詢** | `search_courses` | 必傳 `year`、`sem`；支援 `keyword`、`teacher`、`courseType`、`target_departments`、`target_classes`、`language`、`min_credit`/`max_credit`、`graduate_only`、`free_time_slots`/`exclude_time_slots`/`include_unscheduled`、`limit`/`offset` |
| | `get_course_details` | 必傳 `year`、`sem`、`course_code`（6 碼 `id` 或 7 碼 `code`）；查大綱連結、時數、教室、人數、語言、微學程與備註 |
| | `compare_courses` | 必傳 `year`、`sem`、`course_codes`（陣列）；並排比較學分、時數、教師、時段、人數與撤選 |
| | `get_course_history` | 必傳 `course_name`（課名關鍵字、7 碼 `code` 或 6 碼 `id`）；選填 `teacher`、`limit`（預設 200、上限 1000）、`offset` |
| | `get_classroom_location` | 必傳 `year`、`sem`、`course_codes`；查各班教室與教學大樓 |
| | `get_departments` | 必傳 `year`、`sem`；選填 `keyword`；查日間部學院／校院級系所、單位代碼（`link` 之 `code=`，可對應官網腳本 `-Depts`）與班級清單（`-Classes`） |
| **課表驗證與限修／先修** | `validate_schedule` | 必傳 `year`、`sem`、`course_codes`；選填 `custom_busy_slots`；檢查衝堂、總學分與時數 |
| | `check_prerequisites` | 必傳 `year`、`sem`、`course_codes`；選填 `taken_courses`、`student_profile`；解析大綱與備註之先修與限制文字（須對照 `raw_notes`/`raw_description` 覆核） |
| | `check_course_restrictions` | 必傳 `course_codes`；選填 `year`、`sem`；檢查進修部與碩博班／合開屬性（合開課附 `level_note`） |
| | `export_schedule_ics` | 必傳 `year`、`sem`、`course_codes`；匯出標準 `.ics` 行事曆 |
| **畢業審查、ECTS 與成績換算** | `check_graduation_requirements` | 必傳 `rules`、`taken_courses`；模擬學分歸屬、溢出與上限（仍須以手算總帳為準） |
| | `evaluate_ects_plan` | 必傳 `conversion_rate`、`categories`；依領域與自訂倍率試算歐制 ECTS 學分 |
| | `export_markdown_appendix` | 必傳 `file_path`、`ects_plan_result`；匯出新 `.md` 附錄至指定匯出目錄 |
| | `convert_grade_scale` | 必傳 `score`（0–100）；換算 `gpa_4_3`、`gpa_4_0` 與歐制等第 `ects_grade` |
| **跨領域微學程** | `get_programs` | 必傳 `year`、`sem`；列出所有跨領域微學程代碼、名稱、課程數與官方連結 |
| | `get_program_courses` | 必傳 `year`、`sem`、`program_id`（建議傳精確代碼如 `"AV9"`，亦支援名稱關鍵字）；列出該微學程完整課程清單（含 6 碼 `id`） |
| **法規目錄與快取狀態** | `get_regulation_categories` | 無參數；列出教務處 14 大法規分類（A～N）與筆數 |
| | `search_regulations` | 選填 `keyword`、`category`、`unit`、`limit`（預設 50）；搜尋法規編號、修訂日與中英文 PDF 連結 |
| | `get_regulation_details` | 必傳 `id_or_name`（如 `'A1'`、`'E1'`、`'學則'`）；查詢單筆法規資訊與 PDF 連結 |
| | `get_data_freshness` | 無參數；檢查課程快取端點、可用學期與法規快取來源狀態（`live` vs `fallback`） |
| | `refresh_cache` | 無參數；手動刷新上游課程、系所、微學程與教務處法規（可將法規自 `fallback` 切換至 `live`） |

### 2.2 最新實測行為與使用注意事項

| 面向 | 最新實測行為（2026-12-25） | 正確做法 |
| :--- | :--- | :--- |
| **1. 雙代碼支援（6 碼 `id` + 7 碼 `code`）** | 所有課程工具皆已支援傳入 6 碼開課課號 `id`（如 `362201`）或 7 碼科目代碼 `code`（如 `3002011`），含 `search_courses(keyword)`、`get_course_details`、`compare_courses`、`validate_schedule`、`check_prerequisites`、`check_course_restrictions`、`get_classroom_location`、`export_schedule_ics`、`get_course_history`、`check_graduation_requirements`（含 `rules.categories[].codes` 與 `taken_courses`）、`evaluate_ects_plan` | 單學期精準查詢／衝堂／限修／匯出時，**優先傳 6 碼 `id`**；僅跨學期查詢（如 `get_course_history`）才傳 7 碼 `code` 或課名（傳 6 碼 `id` 僅回該學期單班） |
| **2. 多班別／共用課碼警告與 `validate_schedule` 細節** | 傳 7 碼多班代碼時不再靜默只回一班：`get_course_details` 回傳 `multiple_sections_found: true`、`matched_count`、`warning` 與完整 `sections[]`（頂層為第一筆預覽）；`compare_courses`／`check_prerequisites`／`check_course_restrictions`／`get_classroom_location` 會展開全部班別並附 `warning`；`validate_schedule` 與 `export_schedule_ics` 則暫取第一班並附 `warnings` + `ambiguous_codes`（含 `all_sections[]`）或 `X-NTUT-WARNING`。另 `validate_schedule.custom_busy_slots` 支援大小寫不敏感星期鍵與數字節次，但當多門課同時撞到 `USER_BUSY_SLOT` 同一節時，只列各課與忙碌時段衝突、不另列課程互撞 | 留意回傳的 `warning`／`ambiguous_codes`；若要檢查特定班別（避免 `validate_schedule` 只取第一班），先用 `search_courses` 或 `get_course_details` 的 `sections[]` 確認 6 碼 `id` 後再呼叫；若 `validate_schedule` 回報忙碌時段衝突，應同時留意該時段內課程彼此是否互撞；正式定案前仍須用第 3 節官網腳本核對即時人數、餘額與備註 |
| **3. `search_courses` 與 `get_departments` 篩選強化與限制** | 已支援中文修別（`'必修'`／`'選修'`／`'共同必修'`／`'專業必修'`／`'共同選修'`／`'專業選修'`）與修別符號（`'○'`／`'●'`／`'△'`／`'▲'`／`'☆'`／`'★'`）、系所全稱與簡稱（如 `["資訊工程系"]`／`["通識教育中心"]` 與 `["資工系"]`／`["通識中心"]`）、授課語言（`'英語'`／`'English'`／`'EMI'` 等）、大小寫不敏感時段篩選（`free_time_slots`／`exclude_time_slots`／`include_unscheduled`）及分頁（`limit` 預設 100 最大 500、`offset`），並回傳 6 碼 `id`、`classes`、`courseTypeLabel`、`division`/`divisions` 及合開課之 `is_cross_listed_with_undergrad`；**限制**：① `keyword` 僅搜課名、大綱說明與代碼，**不搜班級名**（`keyword="博雅課程"` 回 `[]`）也**不搜備註 `notes`**（`keyword="計網電腦教室"`／`"合開"` 回 `[]`）；② 結果不含 `people`／`peopleWithdraw`／`classroom`／`notes`；③ `graduate_only: true` 會包含大碩合開課；④ `get_departments` 僅涵蓋日間部 8 大分類（查 `keyword="進修"` 回 `DEPARTMENT_NOT_FOUND`），進修部課程雖有收錄（`division: "進修部"`，班名多為 `攜四...`／`職...`），但 `target_departments=["進修部"]` 與 `target_classes=["進修"]` 皆回 `[]` | 搜博雅課改用 `target_classes=["博雅課程"]` 或 `target_departments=["通識中心"]`／`["通識教育中心"]`；搜進修部課改用晚間時段（`A`/`B`/`C`/`D`）、課名關鍵字或班級前綴（如 `target_classes=["攜四"]`／`["職"]`）；需人數、撤選、教室與備註時改查 `get_course_details` 或第 3 節官網腳本；可用 `get_departments` 確認單位名與 `link` 中 `code=`（即官網腳本 `-Depts`）；超過 `limit` 時依提示帶入 `offset` 分頁 |
| **4. `check_course_restrictions` 與 `check_prerequisites` 實測限制** | `check_course_restrictions` 已修正舊版博雅課誤判，輸出細分 `is_extension_division`、`is_graduate_level`、`is_graduate_only`、`is_cross_listed_with_undergrad`，且研究所與大學部合開課（如 `371182`）會附 **`level_note`** 提醒大學生改確認大學部課號；新增選填 `year`/`sem`（省略時預設查快取最新學期，如 `115/2`），**但不檢查**跨系班名額、年級限制與備註條款。`check_prerequisites` 可搭配 `taken_courses` 驗證標準中文先修條款，但**實測英文大綱若 `Prerequisite:` 與 `Subjects:` 間缺乏標點斷句（如 `368250`），會將課程主題關鍵字誤解析為 `HARD_PREREQUISITE`** | 呼叫 `check_course_restrictions` 時**務必明確傳入目標 `year`、`sem`**，並留意 `level_note`；呼叫 `check_prerequisites` 後**務必對照 `raw_notes` 與 `raw_description` 人工覆核 `parsed_rules`**，避免誤採英文大綱詞彙；跨系名額、修課對象與備註限制仍須以官網課表與第 4 節實務規則核對 |
| **5. `check_graduation_requirements` 去重改版與殘留限制** | 依最新 `ntut-course-mcp` README：支援 6 碼 `id`（`taken_courses` 與 `rules.categories[].codes` 皆可），並已改版支援排除 0 學分課程與各類重複修習（同開課／同名／同學期不同班／暑修／跨學年同學期／單學期序號課），同時可透過傳入**不同學期 6 碼課號**保留上下學期共用代碼課程，或透過 `repeatable_codes` 明確指定可重複採計科目；但仍僅認得上游歷史快取學期內課程（查無代碼列入 `unused_courses` 並附 `audit_notes`），且 `non_credit_requirements` 僅依輸入標記狀態（不進行實質查核，一律待人工確認） | 上下學期共用代碼之多學期課程改傳各學期 6 碼 `id` 或於 `repeatable_codes` 明確指定（若本機掛載之 MCP 尚為舊版，請先更新並重啟 MCP Server）；本工具僅供輔助試算，畢業缺口、非學分門檻與特殊採計**一律以規劃文件手算總帳與校方審核為準** |
| **6. `evaluate_ects_plan` 去重改版與 `export_markdown_appendix` 限制** | 現已啟用去重：重複傳入 7 碼 `code` 或混用同科 7 碼 `code` 與 6 碼 `id` 會標為 `DUPLICATE_EXCLUDED` 排除；改傳跨學期各自的 6 碼 `id` 時，各筆會準確回傳實際 `sem` 並全數計入（附跨學期同代碼提醒；同學期不同班 6 碼 `id` 亦會附提醒）。`export_markdown_appendix` 僅能匯出至指定目錄（`./exports` 或 `NTUT_COURSE_EXPORT_DIR`）內之新 `.md` 檔，**絕不覆寫既有檔案** | 針對跨學期共用同 7 碼代碼之多學期課程（皆須計入），**全部改傳各自學期的 6 碼 `id`**；若屬重修則須手動移除其中一筆；多種自訂係數（如 `1.5` 或 `4/3` 傳 `1.3333`）各算一次；使用 `export_markdown_appendix` 前先確認檔名未重複 |
| **7. `get_programs`／`get_program_courses` 已修復與模糊比對提醒** | 在 `115/1` 與 `115/2` 皆可正常回傳微學程清單、非零 `course_count`、官方 `SearchMProgram.jsp` 連結，以及完整課程清單（含 6 碼 `id`、`upstream_course_count`、`matched_course_count`）；若 `get_program_courses` 傳入模糊關鍵字（如 `"人工智慧"`）命中多個微學程，會只回傳第一筆並附加 `multiple_programs_matched: true`、`other_matched_programs[]` 與 `warning` | 先呼叫 `get_programs` 取得精確微學程代碼（如 `"AV9"`）再傳入 `get_program_courses`；微學程認列條件與申請認證仍須以學校官方微學程網頁為準 |
| **8. 法規目錄工具與 `get_data_freshness`／`refresh_cache`** | 啟動初期 `get_data_freshness` 的 `regulations` 預設為 `is_cached: false`、`last_fetch_source: "fallback"`、`last_updated: null`（116 筆內建備援目錄）；**實測呼叫 `refresh_cache` 可即時抓取 `oaa.ntut.edu.tw` 並切換為 `is_cached: true`、`last_fetch_source: "live"`（114 條）與 `last_updated` 時間戳**（回傳 `course_refresh_success`、`regulation_refresh_success`、`regulation_source`）。但即使為 `live`，法規工具仍僅回傳分類、編號、修訂日、主管單位與官方 PDF 連結，**不含條文內文與當期選課公告** | 查法規目錄前先檢視 `get_data_freshness`，若為 `fallback` 或快取過舊先呼叫 `refresh_cache` 刷新至 `live`；法規工具回傳一律標記 `[TOOL_CACHED]` 僅作快速定位法規編號與 `oaa.ntut.edu.tw` PDF 連結的起點；條文原文、修法溯及條款與當期選課時程仍須依 [../regulation_check.md](../regulation_check.md) 主動上網核對 |

其他提醒：
- 引用 `get_course_history` 統計停修（撤選）時，須傳 7 碼 `code` 或課名（勿只傳單學期 6 碼 `id`），並核對**同教師組合實際開課學期數**，不可將整門課紀錄套用至僅任教部分年度之教師組合；若超過 `limit`（預設 200、上限 1000）須留意分頁提示。
- 尚未開學的學期（如實測 `115/2` 之 `1416019`），MCP 當期 `people`、`peopleWithdraw` 與官網撤選欄皆為 `0`，撤選風險一律查 `get_course_history` 歷年紀錄。
- `ntut-course` MCP 上游資料來源為 `gnehs/ntut-course-crawler-node`（**非本專案 MIT 授權範圍**），所有回傳值一律屬 `[TOOL_CACHED]`；正式定案（`confirmed`）之即時人數、餘額與備註仍以第 3 節官網腳本（`[OFFICIAL_VERIFIED]`）為準。

## 3. 官網逐班核對腳本（權威來源）

腳本位於本 skill 目錄下的 `scripts/ntut_fetch_official.ps1`：

```powershell
# 指定班級與學期課號（主課表快速核對，約 15～20 秒）
pwsh -NoProfile -File "<skill_dir>/scripts/ntut_fetch_official.ps1" -Year 114 -Sem 1 -Classes '電機一甲,博雅課程(一)' -Sections '300001,300002'

# 備援課未知班級／課群名時：搭配 -Classes '*' 與 -Depts 掃描
pwsh -NoProfile -File "<skill_dir>/scripts/ntut_fetch_official.ps1" -Year 114 -Sem 1 -Classes '*' -Depts '10,14,31,36,59' -Sections '300003,300004'
```

使用規則：
- 陣列參數（`-Classes`、`-Sections`、`-Depts`）在 `-File` 模式下請一律用**單一逗號字串並加引號**（逗號前後空白會自動修剪）。
- `-Sections` 同步支援 **6 碼開課課號（`課號`／MCP `id`）或 7 碼科目代碼（`課程代碼`／MCP `code`）**，與最新 `ntut-course` MCP 雙代碼介面一致；精準查單班請優先傳 6 碼課號。
- 常見單位代碼：`10`=體育室、`14`=通識中心、`30`=機械系、`31`=電機系、`36`=電子系、`59`=資工系（其餘單位可由 MCP `get_departments` 回傳之 `link` 中 `code=` 查得）。
- 輸出含 `課程代碼`、`時數` 與 `備註` 欄（人數上限有時寫於備註欄，或 MCP `get_course_details` 的 `notes`／`check_prerequisites` 的 `raw_notes`）；加 `-Json` 一律輸出標準 JSON 陣列。
- 博雅／體育課在抽籤分發前，官網人數欄會顯示 `0`，屬正常現象（尚未分發）。
- **網路與沙盒**：`aps.ntut.edu.tw` 在受限沙盒內可能會 DNS 失敗，**須先取得使用者同意後再於沙盒外執行**，不得自行繞過。

## 4. 北科大選課實務規則摘要（仍須每次上網核對有無最新修訂）

- **學分上限**：大學部一般每學期上限依 E1 學生選課辦法（常見為 25 學分；成績優異超修與各入學管道最低學分請每次查核最新 E1）。
- **選課階段**（實際日期以當期教務處公告為準）：
  - **期末網路預選**：限選本班及同系較低年級選修；通識／體育多採志願抽籤。
  - **跨系班選課（115 學年新制）**：每門日間部同年級及以下選修課 `★` 預設保留 **5 個跨系班名額**；**不開放外系必修 `▲`、研究所、跨部課程**。志願不可與預選衝堂，**但跨系班志願之間可填同時段當對稱備選（系統擇一錄取）**；分發採全校志願序輪次（先發第 1 志願，有餘額再發第 2 志願）。
  - **開學加退選**：外系必修 `▲`、跨部（依 E3 跨部選課實施要點）、研究所與跨時段補課於此階段辦理。
- **體育階段規則**：四技日間部須修滿 4 次必修體育（階段 1～4，各 0 學分）；未修滿前不可先選高年級 `☆ 體育 1.0` 選修。若有缺漏階段補修或跨時段選修需求，請向體育室確認當期認列規定。
- **同名／重複修課**：已修通過之同名課程原則上不重複計入畢業學分（博雅選課需特別避開同課名重複）。
