> **AI 獨立製作聲明**：本專案之所有文件、標準作業流程（SOP）、範本、範例與輔助腳本均由 AI 依據需求獨立設計與製作，屬實驗性 AI 生成工具。

# Course Planning Agent Skill

<div align="center">
  <img src="https://img.shields.io/badge/Agent_Skills-Universal_SOP-blue?style=for-the-badge" alt="Agent Skills Universal SOP" />
  <img src="https://img.shields.io/badge/AI_Authored-Independent-purple?style=for-the-badge" alt="AI Authored Independent" />
  <img src="https://img.shields.io/badge/License-MIT-green?style=for-the-badge" alt="MIT License" />
</div>

<br/>

> **免責聲明 (Disclaimer)**
> * **AI 獨立製作與現狀提供（AS-IS）**：本專案之所有標準作業流程（SOP）、範本、範例工作區、學校 Adapter 文件與輔助腳本，均由 AI 獨立設計與產生，僅依「現狀（AS-IS）」提供，不對其完整性、正確性、即時性或對特定用途之適用性作任何明示或默示擔保。
> * **學業、選課與法規最終核對責任**：各大學教務法規、學則、課程標準、選課時程、學分採計規則及留學／升學門檻均隨時可能修訂。儘管本 Skill 強制要求每次執行皆主動上網查核最新法規，AI 仍可能因網頁改版、快取延遲、資訊遺漏或幻覺而產生誤判。所有選課、停修、畢業審查與升學申請決定，**一律須以在學學校教務處／所屬系辦及目標機構之最新官方公告與人工確認為唯一準據**；因使用本專案所生之任何延畢、選課失誤、學分不採計或申請損失，作者與貢獻者概不負責。
> * **外部資料授權與隱私免責**：本專案之 MIT 授權僅適用於本專案自行創作的文件、範本與腳本，**不及於**各校官網課表、法規 PDF、目標機構簡章或任何第三方資料，使用者應自行確認並遵守各來源網站之使用條款。此外，**切勿將個人真實成績單 PDF、學號、姓名或系統截圖上傳至公開倉庫**。

這是一個專為大學生與 AI 助理設計的通用課程規劃 **Agent Skill**。
主要目的是提供一套跨學校、跨目標、可跨對話接手的標準作業流程（SOP），賦予 AI 自動初始化規劃資料夾、每次主動上網查核最新校規、健檢課表風險與備援、以及同步維護所有規劃文件的能力。

---

## 核心特色 (Features)

本 Skill 涵蓋從空白資料夾初始化到學期輪替的完整修課規劃生命週期，具備以下 6 大特色：

1. **跨學校／跨目標通用泛化**：主流程不綁定任何特定學校、學制或留學目標；優先順序、畢業規則與進階目標（準時畢業、留學／ECTS 對照、推甄、雙主修、輔系、轉系、GPA／班排最佳化）皆由工作區內的 `student_profile.json` 驅動。
2. **預設四資料夾自動初始化**：指向空白資料夾時，自動建立標準目錄（`01_要求與目標`、`02_法規與官方公告`、`03_成績單與系統截圖`、`04_規劃文件`），並保留 `paths` 欄位完整相容既有舊資料夾結構。
3. **每次必查在學學校最新法規（強制）**：不論整學期規劃、課表調整或唯讀健檢，每次皆依 `regulation_check.md` 主動上網查核選課辦法、學則與入學課綱、修法溯及既往條款、停修／重複修課規定與當期時程，並標記查詢日期、來源 URL 與有無異動。
4. **跨對話零記憶接手**：所有學籍、已修課程、法規查核快照、備援清單、待辦 `open_items` 與變更紀錄 `CHANGELOG.md` 皆落地於檔案中，重開對話或更換 AI 助理都能無縫接手。
5. **雙模式標準輸出**：嚴格區分「模式 A：規劃定案模式（全檔同步並更新 `CHANGELOG.md`）」與「模式 B：唯讀健檢模式（只核對與評估風險，絕不修改檔案）」，避免誤改既有定案。
6. **模組化學校 Adapter**：可自由擴充各校專屬的課程系統查詢指南與腳本；本倉庫內建 **國立臺北科技大學（NTUT）** 去識別化範例 Adapter（含 `ntut-course` MCP 實測限制與公開課表逐班核對腳本）。
7. **交付前獨立審查機制**：內建 `independent_audit.md` 六大面向審查清單（JSON Schema、法規原文數字與檢定效期、同教師組合開課年數、跨檔算術溯源、完整未截斷 URL 與可靠度分級），支援零記憶 subagent 獨立複查。

---

## 預設工作區與倉庫結構 (Structure)

### 預設四資料夾工作區結構（完整去識別化範例見 [`examples/sample-workspace/`](./examples/sample-workspace/)）

```text
<你的課程規劃資料夾>/
├── AGENTS.md                         # 新對話自動入口（啟用 course-planning skill）
├── README.md                         # 專案導覽與快速連結
├── 01_要求與目標/                    # 畢業標準、留學／推甄／雙主修／輔系／轉系要求
├── 02_法規與官方公告/                # regulations_snapshot.md、官方公告 PDF、資格證明回信
├── 03_成績單與系統截圖/              # 歷年成績單、選課截圖、志願存證
│   └── 舊版封存/                     # 被取代的舊課表與草稿（只移不刪）
└── 04_規劃文件/                      # 機讀與人類可讀的規劃文件
    ├── student_profile.json          # 機讀唯一基準（schema v2.0）
    ├── CHANGELOG.md                  # 變更紀錄（新的在上）
    ├── 00_總覽與目標基準.md
    ├── 01_畢業學分與法規盤點.md
    ├── 02_進階目標對照表.md
    ├── 03_<學期>_課表規劃與選課實戰.md
    └── 04_長期修課路線圖.md
```

### 本倉庫目錄結構

```text
course-planning-skill/
├── README.md
├── LICENSE
├── .gitignore
├── skills/
│   └── course-planning/
│       ├── SKILL.md                                # 主 SOP 與 9 種情境路由
│       ├── references/
│       │   ├── workspace_bootstrap.md              # 四資料夾初始化 SOP
│       │   ├── regulation_check.md                 # 每次必查最新法規 SOP
│       │   ├── independent_audit.md                # 交付前獨立審查 SOP
│       │   ├── semester_rollover.md                # 學期輪替與特殊情境
│       │   └── adapters/
│       │       ├── README.md                       # 新增其他學校 Adapter 指南
│       │       └── ntut.md                         # 範例：國立臺北科技大學 (NTUT)
│       ├── resources/
│       │   ├── student_profile.template.json       # 通用機讀範本 (schema v2.0)
│       │   └── regulations_snapshot.template.md    # 法規查核快照範本
│       └── scripts/
│           └── ntut_fetch_official.ps1             # NTUT 公開課表逐班核對腳本
└── examples/
    └── sample-workspace/                           # 虛構學生去識別化示範工作區
```

---

## 安裝與取得 (Installation)

你可以透過 Open Agent Skills CLI 一鍵安裝，或直接複製倉庫內的 `skills/course-planning/` 資料夾：

```bash
# 方式 1：使用 Open Agent Skills CLI（安裝至目前專案）
npx skills add <your-username>/course-planning-skill

# 方式 2：使用 Open Agent Skills CLI（全域安裝）
npx skills add <your-username>/course-planning-skill -g

# 方式 3：直接複製倉庫
git clone https://github.com/<your-username>/course-planning-skill.git
cd course-planning-skill
```

---

## 掛載到 AI 客戶端 (Integration)

### 1. Google Antigravity (AGY)
將 `skills/course-planning/` 資料夾複製到下列任一位置：
* **全域（所有工作區共用）**：`~/.gemini/config/skills/course-planning/`
* **專案級（僅單一工作區有效）**：`<workspace>/.agents/skills/course-planning/`

### 2. Claude Code / Codex / 其他支援 Agent Skills 的工具
將 `skills/course-planning/` 複製到該客戶端對應的 `skills/` 目錄即可。

### 3. 選用：搭配北科大 `ntut-course-mcp`
若你是國立臺北科技大學學生，可在 `student_profile.json` 設定 `"school_adapter": "ntut"`，並視需求另行掛載 [`ntut-course-mcp`](https://github.com/<your-username>/ntut-course-mcp)（詳見 [`skills/course-planning/references/adapters/ntut.md`](./skills/course-planning/references/adapters/ntut.md)）。

---

## 推薦的 AI 指令範例 (Example Prompts)

裝好本 Skill 後，你可以直接對 AI 下達以下指令：

> **新專案從零初始化情境：**
> 「這是一個空白資料夾，我是某大學資訊管理學系學生，目標是準時畢業並兼顧研究所申請。請用 `course-planning` 幫我建立預設四資料夾結構，並先上網查核我們學校最新的選課辦法與畢業規定。」

> **整學期課表規劃情境：**
> 「請依我的 `student_profile.json` 與最新校規，幫我規劃下學期 18 學分的課表；如果畢業、先修門檻與 GPA 衝突，請嚴格照優先順序說明取捨並附上同時段備援與跨系選課志願序，定案後同步所有規劃文件與 `CHANGELOG.md`。」

> **唯讀課表健檢情境：**
> 「幫我檢查目前這學期課表還能不能用？請先上網確認最新法規有沒有變動，再檢查衝堂、人數與備援是否齊全。這次只需要唯讀健檢，不要改任何檔案。」

> **學期結束更新成績情境：**
> 「本學期成績單已經放進 `03_成績單與系統截圖/` 了，請依學期輪替流程更新已修課程、重算畢業學分缺口與進階目標進度，並列出下學期的待辦事項。」

---

## 新增其他學校 Adapter (Contributing Adapters)

想支援你的學校（例如其他大專校院的公開課表查詢頁或 MCP 工具），請參閱 [`skills/course-planning/references/adapters/README.md`](./skills/course-planning/references/adapters/README.md)。只需在 `skills/course-planning/references/adapters/` 新增 `<school_id>.md` 並於 `student_profile.json` 設定 `"school_adapter": "<school_id>"` 即可。

---

## 相關專案 (Related Projects)

* 本專案在格式與北科大實務經驗上可搭配 [**ntut-course-mcp**](https://github.com/<your-username>/ntut-course-mcp) 使用；本倉庫**不包含**該專案或任何其他外部專案之原始碼與課程 JSON 資料。

---

## License

This project is licensed under the [MIT License](LICENSE).

本專案的 MIT 授權**僅適用於**本專案由 AI 獨立創作的文件、範本、範例與輔助腳本，不涵蓋各大學官網課表、法規 PDF 或任何第三方資料，亦不構成任何學業、法規或升學顧問保證；請務必參閱頁首「免責聲明」。
