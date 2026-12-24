# 學校 Adapter：國立臺北科技大學（NTUT）

當 `student_profile.json` 的 `school_adapter` 為 `"ntut"` 時載入本檔。

## 1. 官方網域與法規查核入口

- 教務處法規／公告：`oaa.ntut.edu.tw`（法規總覽：`https://oaa.ntut.edu.tw/p/412-1008-12780.php?Lang=zh-tw`）
- 課程查詢系統：`aps.ntut.edu.tw`（`https://aps.ntut.edu.tw/course/tw/Subj.jsp?format=-2&year={year}&sem={sem}`）
- **注意**：`ntut-course` MCP 的法規快取實測可能為 `fallback`、無更新時間（`is_cached: false`、`last_updated: null`），**不可單獨採信**；每次規劃／健檢仍必須依 [../regulation_check.md](../regulation_check.md) 主動上網查核 `oaa.ntut.edu.tw` 與官方公告 PDF。

## 2. `ntut-course` MCP 工具與常見實測限制

呼叫方式：`call_mcp_tool(ServerName="ntut-course", ToolName=…, Arguments={…})`；`year`、`sem` 皆傳字串（如 `"115"`、`"2"`）。

| 限制 | 實測現象 | 正確做法 |
| :--- | :--- | :--- |
| **1. `code` 參數只吃課程編碼** | 傳學期課號（6 碼選課序號）會回 `NOT_FOUND` | MCP 一律傳跨學期穩定課程編碼 |
| **2. 多班別只回其中一班且不標註** | `compare_courses`／`validate_schedule`／`get_course_details`／`check_prerequisites`／`check_course_restrictions` 在同編碼多班時只回其中一班 | **班別層級的時段、教師、衝堂、人數、備註一律用官網腳本核對**；MCP 可輔以 `search_courses(teacher=…)`（有時段、無人數）與 `get_course_history(course_name=編碼, teacher=…)`（含該師班別人數與歷年撤選） |
| **3. `check_graduation_requirements` 易失準** | 只認有編碼的課（會漏 `code: null`），且可能將跨學期同名同編碼之上下學期課程視為重修去重 | 僅供參考；畢業缺口**一律以規劃文件手算總帳為準** |
| **4. `evaluate_ects_plan` 細節** | 不對重複編碼去重（跨學期同編碼課須重複列入）；回傳的 `sem` 欄位不可信 | 依規劃分類重複列入；忽略 `sem` 欄位；使用多種自訂係數時（例如 `1.5` 或分數係數保留至小數第四位，如 `4/3` 傳 `1.3333`）各算一次 |
| **5. `regulations` 快取非即時** | `get_data_freshness` 可能回傳 `last_fetch_source: "fallback"`、`last_updated: null` | 法規條文一律以 `search_web` 查 `oaa.ntut.edu.tw` 與官方公告 PDF 為準 |

其他提醒：
- `search_courses` 搜通識博雅課時，**不可用 `keyword="博雅課程"`**（可能回空陣列），須改搜具體課名。
- 若確認某課程在當期**僅開 1 班（含跨班合開）**，可輔助呼叫 `get_course_details` 讀取快照級 `hours`、`lab`、`notes`（含合開班別與實驗屬性）作為 MCP 參考值；但 6 碼選課序號與即時人數仍須標明待官網腳本核對。
- 引用 `get_course_history` 統計停修（撤選）時，須核對**同教師組合實際開課學期數**，不可將整門課紀錄套用至僅任教部分年度之教師組合。
- `check_course_restrictions` 只檢查進修部與碩博班，**不含**跨系班名額與年級限制。
- 尚未開學的學期，MCP 當期 `peopleWithdraw` 與官網撤選欄必為 `0`，撤選風險一律查 `get_course_history` 歷年紀錄。

## 3. 官網逐班核對腳本（權威來源）

腳本位於本 skill 目錄下的 `scripts/ntut_fetch_official.ps1`：

```powershell
# 指定班級與學期課號（主課表快速核對，約 15～20 秒）
pwsh -NoProfile -File "<skill_dir>/scripts/ntut_fetch_official.ps1" -Year 114 -Sem 1 -Classes '電機一甲,博雅課程(一)' -Sections '300001,300002'

# 備援課未知班級／課群名時：搭配 -Classes '*' 與 -Depts 掃描
pwsh -NoProfile -File "<skill_dir>/scripts/ntut_fetch_official.ps1" -Year 114 -Sem 1 -Classes '*' -Depts '10,14,31,36,59' -Sections '300003,300004'
```

使用規則：
- 陣列參數（`-Classes`、`-Sections`、`-Depts`）在 `-File` 模式下請一律用**單一逗號字串並加引號**。
- 常見單位代碼：`10`=體育室、`14`=通識中心、`30`=機械系、`31`=電機系、`36`=電子系、`59`=資工系。
- 輸出含 `備註` 欄（人數上限有時寫於此欄或 MCP `raw_notes`）。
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
