# 新專案初始化與預設四資料夾結構

當工作區找不到 `04_規劃文件/student_profile.json` 且其他一級規劃子資料夾也沒有 `student_profile.json` 時，依本文件從零建立完整、可跨對話接手的規劃專案。

## 預設四資料夾結構

```text
<專案根目錄>/
├── AGENTS.md                         # 新對話自動入口（啟用 course-planning skill）
├── README.md                         # 專案導覽與快速連結
├── 01_要求與目標/                    # 畢業標準、留學／推甄／雙主修／輔系／轉系／職涯要求與優先順序
├── 02_法規與官方公告/                # regulations_snapshot.md（最新法規快照）、官方公告 PDF、資格證明回信
├── 03_成績單與系統截圖/              # 歷年成績單、選課截圖、志願存證
│   └── 舊版封存/                     # 被取代的舊課表與草稿（只移不刪）
└── 04_規劃文件/                      # 機讀與人類可讀的規劃文件
    ├── student_profile.json          # 機讀唯一基準（由範本建立）
    ├── CHANGELOG.md                  # 變更紀錄（新的在上）
    ├── 00_總覽與目標基準.md
    ├── 01_畢業學分與法規盤點.md
    ├── 02_進階目標對照表.md          # 若無進階目標可精簡保留說明
    ├── 03_<學期>_課表規劃與選課實戰.md
    └── 04_長期修課路線圖.md
```

> 既有舊專案若採用不同目錄命名，**不要擅自搬遷資料夾**；改在 `student_profile.json` 的 `paths` 欄位對應實際路徑即可完全相容。

## 從零初始化六步驟

1. **掃描工作區既有檔案**：列出目錄內是否已有成績單、課綱 PDF、目標簡章、截圖或舊草稿；有則提出歸檔建議（移動或改名前須告知使用者）。
2. **建立預設目錄**：建立 `01_要求與目標`、`02_法規與官方公告`、`03_成績單與系統截圖/舊版封存`、`04_規劃文件` 四個資料夾；暫時空白的資料夾可放 `.gitkeep` 或簡短 `README.md` 佔位。
3. **訪談補齊關鍵資訊**（資訊已齊全則免重複問）：
   - 在學學校、院系／學程、學制、入學學年／課綱年度、目前年級與學期、預計畢業學期
   - 目標（準時畢業即可，或含留學、研究所推甄、雙主修、輔系、轉系、職涯證照等）
   - 明確的 `priority_order`（例如：`["畢業", "主要進階目標", "成績/排名", "時間餘裕", "次要目標"]`）
   - 固定忙碌時段（班會、社團、打工、通勤、實驗室等）
   - 已知的目標學校或學程簡章（若有，建議存入 `01_要求與目標/`）
   - 既有成績單或課表截圖（若有，建議存入 `03_成績單與系統截圖/`）
4. **強制上網查核在學學校最新法規**：
   - 依 [regulation_check.md](./regulation_check.md) 用 `search_web` 查核五大類別（A～E）最新法規與當期時程。
   - 使用 [regulations_snapshot.template.md](../resources/regulations_snapshot.template.md) 建立 `02_法規與官方公告/regulations_snapshot.md`（標註查詢日期、發布單位與來源 URL）。
   - 若該校已有內建 adapter（見 [adapters/README.md](./adapters/README.md)），於 `student_profile.json` 設定 `school_adapter` 並提示可用工具；否則設為 `null`。
5. **建立機讀基準檔**：
   - 複製 [student_profile.template.json](../resources/student_profile.template.json) 至 `04_規劃文件/student_profile.json`。
   - 填入 `last_updated`、`paths`（含 `paths.profile`）、`student`、`regulation_check_policy`（含 `last_checked`）、`priority_order`、`credit_limits`、`graduation_rules`、`taken_courses`、`milestones` 與 `open_items`。
   - 缺漏的課程編碼或未驗證資料一律填 `null` 或標「未驗證」，不得編造。
   - **語法驗證**：建立完成後以 `ConvertFrom-Json` 或 `python -m json.tool` 驗證 JSON 合法；若受限無法執行 shell，則逐行檢查並在回報註明「JSON 未經工具驗證」。
6. **產出入口與初期規劃文件**：
   - 建立 `AGENTS.md`（使用下方範本）、`README.md`、`04_規劃文件/CHANGELOG.md`（寫入初始化紀錄）。
   - 建立 `00_總覽與目標基準.md`、`01_畢業學分與法規盤點.md`、`02_進階目標對照表.md`、`03_<目標學期>_課表規劃與選課實戰.md`、`04_長期修課路線圖.md`。
   - **若使用者尚未提供成績單或當期課表**：上述 `03_*` 與 `04_*` 先建立空白骨架並明確標註「待補成績單與課程網資料」，不得自行編造課程或成績。
   - （選配）若使用者需要視覺化互動檢視，再於根目錄建立 HTML 儀表板並登錄於 `paths.dashboards`。
   - **交付前快速審查**：依 [independent_audit.md](./independent_audit.md) 檢查 URL 完整未截斷、關鍵法規數字與快照一致、無未溯源數字，最後依 `SKILL.md` §10 **模式 C（初始化模式）** 回報使用者並列出待補資料清單。

## 新專案 `AGENTS.md` 範本

```markdown
# 課程規劃專案（<學校／科系> × <目標>）

> 任何新對話、新 AI 助理接手時，請先讀本檔。

## 一律使用 `course-planning` skill

凡涉及規劃／調整課表、選課、備援、健檢、查核法規、畢業學分、進階目標對照、更新成績或規劃文件，**先啟用 skill `course-planning`**，照其「啟動」與流程執行，不要憑記憶或自行發明流程。

## 記憶都在檔案裡（不在對話裡）

| 項目 | 位置 |
| :--- | :--- |
| 機讀基準與待辦 `open_items` | `04_規劃文件/student_profile.json` |
| 變更紀錄（新的在上） | `04_規劃文件/CHANGELOG.md` |
| 要求與目標文件 | `01_要求與目標/` |
| 最新法規快照與公告 | `02_法規與官方公告/` |
| 成績單與系統截圖 | `03_成績單與系統截圖/` |
| 規劃文件 | `04_規劃文件/` |

## 不可違反

1. 優先順序以 `04_規劃文件/student_profile.json` 的 `priority_order` 為準。
2. 每次規劃／健檢前必先上網查核在學學校最新法規與當期選課公告；查不到寫「未驗證」。
3. 改了課表或規則就要同步所有相關文件，並更新 `CHANGELOG.md` 與 `open_items`；唯讀檢查不改檔。
4. 需連網腳本或受限環境存取時，須取得使用者同意，不得自行繞過。
```
