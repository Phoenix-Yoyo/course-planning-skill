> **AI 獨立製作聲明**：本專案之所有文件、標準作業流程（SOP）、範本、範例與輔助腳本均由 AI 依據需求獨立設計與製作，屬實驗性 AI 生成工具。

# Course Planning Agent Skill

<div align="center">
  <img src="https://img.shields.io/badge/Agent_Skills-Universal_SOP-blue?style=for-the-badge" alt="Agent Skills Universal SOP" />
  <img src="https://img.shields.io/badge/Schema-v3.0_(v2.0_Compat)-teal?style=for-the-badge" alt="Schema v3.0" />
  <img src="https://img.shields.io/badge/AI_Authored-Independent-purple?style=for-the-badge" alt="AI Authored Independent" />
  <img src="https://img.shields.io/badge/License-MIT-green?style=for-the-badge" alt="MIT License" />
</div>

<br/>

> **免責聲明 (Disclaimer)**
> * **AI 獨立製作與現狀提供（AS-IS）**：本專案之所有標準作業流程（SOP）、範本、範例工作區、學校 Adapter 文件與輔助腳本，均由 AI 獨立設計與產生，僅依「現狀（AS-IS）」提供，不對其完整性、正確性、即時性或對特定用途之適用性作任何明示或默示擔保。
> * **學業、選課與法規最終核對責任**：各大學教務法規、學則、課程標準、選課時程、學分採計規則及留學／升學門檻均隨時可能修訂。儘管本 Skill 強制要求每次執行皆主動上網查核最新法規，AI 仍可能因網頁改版、快取延遲、資訊遺漏或幻覺而產生誤判。所有選課、停修、畢業審查與升學申請決定，**一律須以在學學校教務處／所屬系辦及目標機構之最新官方公告與人工確認為唯一準據**；因使用本專案所生之任何延畢、選課失誤、學分不採計或申請損失，作者與貢獻者概不負責。
> * **外部資料授權與隱私免責**：本專案之 MIT 授權僅適用於本專案自行創作的文件、範本與腳本，**不及於**各校官網課表、法規 PDF、目標機構簡章或任何第三方資料，使用者應自行確認並遵守各來源網站之使用條款。此外，**切勿將個人真實成績單 PDF、學號、姓名或系統截圖上傳至公開倉庫**。

這是一個專為大學生與 AI 助理設計的通用課程規劃 **Agent Skill**。
主要目的是提供一套**跨學校、跨目標、不依賴單一優先順序、可跨對話接手**的嚴謹標準作業流程（SOP），賦予 AI 自動初始化規劃資料夾、套用彈性決策模型、執行階段閘門查核與本機確定性驗證、主動上網查核最新校規、完成壓力測試與同步維護所有規劃文件的能力。

---

## 核心特色 (Features)

1. **多模式彈性決策框架（不綁定單一優先順序）**：將「不可妥協的硬約束（系統 4 項法規＋自訂底線）」與「個人化軟目標」分離，支援 **4 種決策模式**（`lexicographic` 階梯排序、`tiered` 分層並列、`weighted` 加權權衡、`pareto` 純多方案比較）與 **`semester_overrides` 按學期覆寫**；內建 6 種多元學生原型僅供訪談引導，並完整向下相容舊版 Schema v2.0（`priority_order`）。
2. **`G-Init` 啟動前調查與 G0–G5 六大階段閘門（Hard Gates）**：從零啟動時**預設使用者零情報**，由 AI 分輪以白話引導並主動上網代查校規，經使用者確認總表通過 **`G-Init`** 後才動工建檔（**調查結束前不建目錄不寫檔**）；後續流程依序把關工作區基線（G0）、法規查核（G1）、決策模型完整（G2）、硬約束零違反（G3）、多方案權衡決策（G4）到驗證與獨立審查（G5），未過閘門即阻擋定案。
3. **六級證據標籤（Evidence Tiering）**：嚴格區分 `[OFFICIAL_VERIFIED]`、`[TRANSCRIPT_VERIFIED]`、`[TOOL_CACHED]`、`[HISTORICAL_EST]`、`[USER_STATED]`、`[UNVERIFIED]`，杜絕把快取或口述當作定案依據。
4. **風險分級備援與三項壓力測試**：強制驗算 **S1 抽籤／搶課全落選最低學分**、**S2 期中停修與擋修連鎖**、**S3 備援切換後硬約束邊界**，並確保所有高風險課程皆有對應備援。
5. **本機免連網確定性驗證腳本（`validate_workspace.ps1`）**：以 PowerShell 7 自動檢查 JSON 語法、Schema、決策模型（含權重總和=100 與學期覆寫）、學分算術與法定上下限、週課表衝堂矩陣（含固定忙碌時段）、同名／同編碼重複修課、截斷 URL 與 Gate G5 狀態。
6. **四種標準輸出模式**：嚴格區分 **模式 A（規劃定案）**、**模式 B（唯讀健檢）**、**模式 C（新專案初始化）** 與 **模式 D（多方案權衡決策，唯讀不改檔）**。
7. **每次必查在學學校最新法規，嚴禁自行解讀（強制）**：依 `regulation_check.md` 主動上網查核 A～E 五大類別最新法規、修法溯及條款與當期時程，標註發布單位、完整未截斷 URL 與證據等級；僅忠實引用官方原文明載條文，嚴禁自行解讀或以一般通例補白（原文未明載一律標 `[UNVERIFIED]`）。
8. **模組化學校 Adapter 與跨對話零記憶接手**：支援擴充各校查詢工具與腳本（內建去識別化 **NTUT** 範例 Adapter），搭配 `independent_audit.md` 七大面向獨立審查機制，重開對話或更換 AI 皆可無縫接手。

---

## 預設工作區與倉庫結構 (Structure)

### 預設四資料夾工作區結構（完整去識別化範例見 [`examples/sample-workspace/`](./examples/sample-workspace/)，示範 `weighted` 模式）

```text
<你的課程規劃資料夾>/
├── AGENTS.md                         # 新對話自動入口（啟用 course-planning skill）
├── README.md                         # 專案導覽與快速連結
├── 01_要求與目標/                    # 畢業標準、個人硬約束、決策模型與進階目標說明
├── 02_法規與官方公告/                # regulations_snapshot.md、官方公告 PDF、資格證明回信
├── 03_成績單與系統截圖/              # 歷年成績單、選課截圖、志願存證
│   └── 舊版封存/                     # 被取代的舊課表與草稿（只移不刪）
└── 04_規劃文件/                      # 機讀與人類可讀的規劃文件
    ├── student_profile.json          # 機讀唯一基準（schema v3.0，向下相容 v2.0）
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
│       ├── SKILL.md                                # 主 SOP、G-Init 與 G0–G5 閘門、證據等級與 11 種情境路由
│       ├── references/
│       │   ├── decision_framework.md               # 彈性決策框架（4 模式／覆寫／6 原型／v2.0 遷移）
│       │   ├── workspace_bootstrap.md              # 兩階段初始化（Phase 1 唯讀調查 G-Init → Phase 2 建檔）
│       │   ├── regulation_check.md                 # 每次必查最新法規 SOP（Gate G1）
│       │   ├── independent_audit.md                # 交付前七大面向獨立審查 SOP（Gate G5）
│       │   ├── semester_rollover.md                # 學期輪替、決策模型調整與 v2.0→v3.0 遷移
│       │   └── adapters/
│       │       ├── README.md                       # 新增其他學校 Adapter 指南
│       │       └── ntut.md                         # 範例：國立臺北科技大學 (NTUT)
│       ├── resources/
│       │   ├── student_profile.template.json       # 通用機讀範本 (schema v3.0)
│       │   └── regulations_snapshot.template.md    # 含證據等級欄之法規查核快照範本
│       └── scripts/
│           ├── validate_workspace.ps1              # 本機免連網確定性驗證腳本
│           └── ntut_fetch_official.ps1             # NTUT 公開課表逐班核對腳本
└── examples/
    └── sample-workspace/                           # 虛構學生去識別化示範工作區（weighted 模式）
```

---

## 安裝與取得 (Installation)

你可以透過 Open Agent Skills CLI 一鍵安裝，或直接複製倉庫內的 `skills/course-planning/` 資料夾：

```bash
# 方式 1：使用 Open Agent Skills CLI（安裝至目前專案）
npx skills add Phoenix-Yoyo/course-planning-skill

# 方式 2：使用 Open Agent Skills CLI（全域安裝）
npx skills add Phoenix-Yoyo/course-planning-skill -g

# 方式 3：直接複製倉庫
git clone https://github.com/Phoenix-Yoyo/course-planning-skill.git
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

### 3. 本機確定性驗證腳本（需要 PowerShell 7 / `pwsh`）
```powershell
pwsh -NoProfile -File skills/course-planning/scripts/validate_workspace.ps1 -WorkspacePath examples/sample-workspace -Strict
```

### 4. 選用：搭配北科大 `ntut-course-mcp`
若你是國立臺北科技大學學生，可在 `student_profile.json` 設定 `"school_adapter": "ntut"`，並視需求另行掛載 [`ntut-course-mcp`](https://github.com/Phoenix-Yoyo/ntut-course-mcp)（詳見 [`skills/course-planning/references/adapters/ntut.md`](./skills/course-planning/references/adapters/ntut.md)）。

---

## 推薦的 AI 指令範例 (Example Prompts)

裝好本 Skill 後，你可以直接對 AI 下達以下指令：

> **新專案從零初始化（零情報新手適用，先引導調查再建檔）：**
> 「這是一個空白資料夾，我是剛升大一的新生，完全不懂我們學校的畢業學分和選課規則，也還沒決定未來要不要推甄或實習。請用 `course-planning` 從頭一步步用白話引導我，先幫我上網查好學校規定，等我們全部確認完再建立規劃資料夾。」

> **多方案權衡比較（模式 D）：**
> 「請依我的 `student_profile.json` 與最新校規，幫我比較下學期 15 學分（留時間實習）與 18 學分（推進雙主修）這幾種排法，列出硬約束檢核、各目標維度的權衡矩陣與壓力測試下限，先不要改檔，讓我來選。」

> **加權／分層決策與驗證定案（模式 A）：**
> 「我決定這個學期改用 `weighted` 權衡（畢業推進 25、先修完整 30、GPA 穩定 25、時間餘裕 20），請幫我更新 `semester_overrides` 並規劃下學期課表，跑完 `validate_workspace.ps1 -Strict` 與獨立審查後再同步所有文件。」

> **唯讀課表健檢（模式 B）：**
> 「幫我檢查目前這學期課表還能不能用？請先上網確認最新法規有沒有變動，跑本機驗證腳本、檢查高風險備援與 S1／S2／S3 壓力測試。這次只需要唯讀健檢，不要改任何檔案。」

> **舊版 Schema v2.0 遷移至 v3.0：**
> 「我的工作區還是舊版 `priority_order`（Schema v2.0），請幫我規劃遷移至 v3.0 的 `decision_model`，先備份舊檔到 `舊版封存/`，確認完新模式後再執行腳本驗證。」

---

## 新增其他學校 Adapter (Contributing Adapters)

想支援你的學校（例如其他大專校院的公開課表查詢頁或 MCP 工具），請參閱 [`skills/course-planning/references/adapters/README.md`](./skills/course-planning/references/adapters/README.md)。只需在 `skills/course-planning/references/adapters/` 新增 `<school_id>.md` 並於 `student_profile.json` 設定 `"school_adapter": "<school_id>"` 即可。

---

## 相關專案 (Related Projects)

* 本專案在格式與北科大實務經驗上可搭配 [**ntut-course-mcp**](https://github.com/Phoenix-Yoyo/ntut-course-mcp) 使用；本倉庫**不包含**該專案或任何其他外部專案之原始碼與課程 JSON 資料。

---

## License

This project is licensed under the [MIT License](LICENSE).

本專案的 MIT 授權**僅適用於**本專案由 AI 獨立創作的文件、範本、範例與輔助腳本，不涵蓋各大學官網課表、法規 PDF 或任何第三方資料，亦不構成任何學業、法規或升學顧問保證；請務必參閱頁首「免責聲明」。
