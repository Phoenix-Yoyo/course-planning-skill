# 彈性決策框架（Flexible Decision Framework）

本文件定義 `course-planning` skill 的通用決策模型（**Schema v3.0**，並完整向下相容 **v2.0** 的 `priority_order`）。核心精神是：**不把任何單一學生的優先順序寫死在流程中**，而是將「不可妥協的硬約束」與「個人化的軟目標」分離，並支援四種決策模式、按學期覆寫與多方案權衡比較。

---

## 1. 核心原則：硬約束（Hard Constraints）與軟目標（Objectives）分離

任何課表決策都必須先區分兩層：

### 1.1 系統內建 4 項法規硬約束（永不妥協，不隨個人模式關閉）

| 代碼 | 硬約束 | 檢核內容 |
| :--- | :--- | :--- |
| `no_time_conflict` | 零衝堂 | 主課表課程彼此不可衝堂，且不可與 `recurring_busy_slots` 衝堂 |
| `credit_bounds` | 法定學分上下限 | 總學分須符合 `credit_limits`；超修／減修須具備合資格條件與核准流程 |
| `no_duplicate_passed_course` | 不誤選重複已通過課程 | 不得重複選修已通過（或當期在修）之同名／同編碼課程，除非該課明確標註 `repeatable: true` |
| `prerequisites_met` | 先修／擋修與階段順序 | 必符合先修課、擋修條件與階段順序（如分階段必修體育／語言） |

> **法規依據原則**：上述法規硬約束之門檻、資格與例外規定一律以在學學校官方原文明載條文為準（見 [regulation_check.md](./regulation_check.md)），嚴禁自行解讀或以「一般通例」推論；原文未明載者須標 `[UNVERIFIED]` 並觸發 Gate G1，待向權責單位確認。

### 1.2 使用者自訂硬約束（`decision_model.hard_constraints`）

除系統 4 項外，使用者可自行加入不可退讓的個人底線（例如：獎學金 GPA 門檻、準時畢業紅線、留學申請送件前必完成核心課、打工／簽證／兵役最低學分限制）。

> **重要原則**：流程**不預設**「準時畢業永遠是硬約束」或「準時畢業永遠是第一優先」。是否允許延畢必須由 `targets.allow_extended_study` 與 `decision_model.hard_constraints` 明確決定。

每筆自訂硬約束格式：

```json
{
  "id": "hc_on_time_grad",
  "name": "準時畢業紅線",
  "rule": "於 116-1 前完成 128 學分及所有非學分畢業門檻",
  "enabled": true,
  "source": "個人目標設定（01_要求與目標/目標與門檻說明.md）"
}
```

若系統硬約束與自訂硬約束彼此互斥（例如必須修滿 28 學分但法定上限為 25 且無超修資格），**必須宣告 `INFEASIBLE`** 並列出衝突的硬約束與放寬選項，不得擅自犧牲任一硬約束。

---

## 2. 四種可選決策模式（`decision_model.mode`）

通過所有硬約束的可行課表，依下列四種模式之一評估與取捨軟目標（`decision_model.objectives`）：

| 模式值 | 名稱 | 目標欄位需求 | 裁決規則 | 多方案觸發條件 |
| :--- | :--- | :--- | :--- | :--- |
| `lexicographic` | 階梯優先序 | 每個啟用目標必填正整數 `priority`（越小越優先） | 依 `priority` 由小到大層層裁決；低順位不得犧牲高順位 | 同 `priority` 並列且結果互斥時，依 `tie_break_policy` 處置 |
| `tiered` | 分層並列 | 每個啟用目標必填正整數 `tier`（1 為最高層） | 跨層高低裁決；同層目標地位平等 | **同層目標互有衝突時，嚴禁武斷犧牲任一方**，依 `tie_break_policy` 產出多方案 |
| `weighted` | 加權權衡 | 每個啟用目標必填非負數 `weight`，**啟用總和嚴格等於 `100`** | 對各方案在各目標上以 0～100 評分，計算加權總分 | 前兩名分差 `<= score_margin_for_options`（預設 `5`），**或**最高分方案違反任一目標的 `min_acceptable` 底線 |
| `pareto` | 純多方案比較 | 只需定義 `id`、`name`、`metric`（不設排序或權重） | 先以 Pareto 支配篩選剔除在所有目標都不優於另一方案的劣解 | **永遠**呈現 2～3 個具代表性的非支配權衡方案，交由使用者拍板 |

### 白話引導翻譯對照表（零情報訪談用）

在新專案初始化（`G-Init`）面對不熟悉術語的使用者時，**一律用下列白話生活情境提問**，再由 AI 轉譯為對應欄位：

| 技術欄位／模式 | 給使用者的白話解釋與選項 | 適用情境 |
| :--- | :--- | :--- |
| `lexicographic` | 「排好死順序，誰第一就優先聽誰的」 | 非常確定單一主次順序的人 |
| `tiered` | 「幾件事一樣重要，撞車時不要幫我硬決定，給我選項挑」 | 兼顧多個同等重要目標的人 |
| `weighted` | 「用百分比分配比重（合計 100%），算出各排法的綜合分數」 | 喜歡量化權衡的人 |
| `pareto`（**新手預設安全起點**） | 「我現在還不確定怎麼排，以後每次撞車你直接給我 2～3 種排法讓我挑就好」 | **完全還沒想法／不知道怎麼排序**的新手；不強迫定死順序或權重，日後隨時可升級 |
| `allow_extended_study` / `hard_constraints` | 「如果為了實習／雙主修／成績要多留半年到一年可以接受嗎？有沒有絕對不能破的底線（如獎學金 GPA）？」 | 區分「不可妥協紅線」與「可權衡軟目標」 |

### `tie_break_policy` 可選值

- `"present_options"`（預設、最嚴謹）：遇並列／接近／衝突時進入 **模式 D（多方案權衡決策模式）**，交由使用者選擇。
- `"prefer_lower_risk"`：優先選擇高風險課較少、壓力測試餘裕較佳之方案（仍須在回報揭露被放棄的方案）。
- `"prefer_higher_flexibility"`：優先選擇保留較多空堂／退路／選課彈性的方案（仍須在回報揭露被放棄的方案）。

### `objectives[]` 欄位結構

```json
{
  "id": "grad_progress",
  "name": "畢業學分推進進度",
  "metric": "本學期完成之必修與缺口類別學分數",
  "priority": 1,
  "tier": 1,
  "weight": 35,
  "min_acceptable": "至少推進 9 學分畢業缺口",
  "enabled": true
}
```

> 只需填寫當前 `mode` 所需的欄位（`priority`／`tier`／`weight`）；`min_acceptable`、`enabled` 皆為選填（`enabled` 預設為 `true`）。

---

## 3. 有效決策模型解析與 v2.0 向下相容規則

### 3.1 按學期覆寫（`semester_overrides`）

同一名學生在不同學期的策略往往不同（例如大二專注拉高核心 GPA、大三上兼顧留學申請與專題、大四下僅剩最後補缺口與求職面試）。規劃某特定學期 `S` 時，實際套用的模型為：

```text
Effective Decision Model(S) = Base decision_model + semester_overrides[S]
```

覆寫項目範例：

```json
"semester_overrides": {
  "115-1": {
    "reason": "專題發表與升學申請送件衝刺期，提高時間餘裕權重",
    "mode": "weighted",
    "hard_constraints_disable": [],
    "hard_constraints_add": [],
    "objective_weight_overrides": {
      "grad_progress": 20,
      "core_readiness": 20,
      "gpa_stability": 25,
      "time_buffer": 35
    }
  }
}
```

支援的覆寫欄位（皆為選填，但 **`reason` 必填**）：
- `mode`：覆寫該學期決策模式
- `hard_constraints_disable`：暫停某筆自訂硬約束 ID（**不可停用系統 4 項法規硬約束**）
- `hard_constraints_add`：新增該學期限定之自訂硬約束
- `objective_weight_overrides`：覆寫指定 `objective.id` 的權重（套用後啟用目標權重總和仍須等於 `100`）
- `objective_tier_overrides`：覆寫指定 `objective.id` 的 `tier`
- `objective_priority_overrides`：覆寫指定 `objective.id` 的 `priority`

### 3.2 v2.0 向下相容規則

當讀取到 `schema_version: "2.0"`，或檔案中**不存在** `decision_model` 但存在非空陣列 `priority_order` 時：

1. **自動轉譯為相容模型**：
   - `mode`: `"lexicographic"`
   - `objectives`: 依 `priority_order` 陣列順序建立 `priority: 1..N`
   - `tie_break_policy`: `"present_options"`
2. **必須明示揭露**：在回報開頭標註 `[COMPAT: v2.0 priority_order → lexicographic]`，並提醒使用者可隨時遷移至 Schema v3.0 以啟用分層、加權、多方案或按學期覆寫功能。
3. **禁止未經同意自動改寫格式**：唯讀健檢絕不修改舊檔；規劃定案時除非使用者同意遷移，否則維持原檔結構相容運作。

---

## 4. 六種多元學生原型（Archetype Presets）

> **僅供新專案初始化訪談時作為參考起點**，AI **嚴禁未經使用者確認即自動套用**任一原型。

| 原型 | 典型情境 | 建議模式 | 常見自訂硬約束 | 目標維度範例 |
| :--- | :--- | :---: | :--- | :--- |
| **A. 準時畢業穩健型** | 希望按表四年畢業、風險越低越好 | `tiered` | 準時畢業紅線 | Tier 1: 畢業缺口、低延畢風險｜Tier 2: 穩定過關、作息均衡 |
| **B. 留學／推甄雙軌衝刺型** | 申請送件前須修完先修並維持高 GPA | `weighted` | 送件死線前核心課完成 | 畢業推進 25／先修完整度 30／GPA 穩定 30／備考餘裕 15 |
| **C. 轉系／雙主修／輔系跨領域型** | 跨領域學分負荷大，可能願意延畢 0.5～1 年 | `tiered` | 跨系申請資格門檻（視需要設定允許延畢） | Tier 1: 資格與擋修鏈｜Tier 2: 雙軌學分均衡｜Tier 3: 成績與探索 |
| **D. 實習／就業／創業時間優先型** | 週間需保留完整時段上班或跑專案 | `weighted` | 最低學分與固定實習時段 | 時間集中與餘裕 40／實戰課 30／畢業推進 20／負擔可控 10 |
| **E. 獎學金／GPA 保底型** | 有嚴格獎學金學期成績與排名門檻 | `weighted` | 獎學金最低 GPA 與最低學分 | 成績可控度 45／畢業推進 30／先修規劃 15／作息餘裕 10 |
| **F. 興趣探索／交換學生彈性型** | 尚未定死唯一目標，希望直接看不同取捨 | `pareto` | 交換資格或基本學分門檻 | 畢業進度、跨領域探索、語言／國際化、負擔餘裕（不設權重） |

---

## 5. 多方案權衡矩陣（Trade-off Matrix）標準格式

凡符合以下任一條件，**強制進入模式 D（多方案權衡決策模式，唯讀不改檔）**，產出 2～3 個非支配方案供使用者選擇：
1. `mode` 為 `pareto`；
2. `mode` 為 `tiered` 且同層目標發生實質衝突；
3. `mode` 為 `lexicographic` 且同 `priority` 目標發生實質衝突；
4. `mode` 為 `weighted` 且前兩名總分差 `<= score_margin_for_options`，或最高分方案違反任一 `min_acceptable`；
5. 使用者明確要求比較多種排法。

標準矩陣欄位：

```markdown
| 比較維度 | 方案 A：<定位短名> | 方案 B：<定位短名> | 方案 C（選配）：<定位短名> |
| :--- | :--- | :--- | :--- |
| 總學分／課程組成 | 15（核心 9＋選修 6） | 18（核心 12＋選修 6） | ... |
| 硬約束檢核 | 全部通過 | 全部通過 | ... |
| `<目標 1 名稱>`（依 model） | ... | ... | ... |
| `<目標 2 名稱>`（依 model） | ... | ... | ... |
| 加權總分（僅 `weighted`） | 84 / 100 | 82 / 100 | ... |
| 壓力測試下限（S1／S2） | 落選最低 12／停修後 12 | 落選最低 12／停修後 15 | ... |
| 主要獲益 | ... | ... | ... |
| 主要代價／風險 | ... | ... | ... |
```

---

## 6. 從 v2.0 遷移至 v3.0 步驟

1. 確認既有 `student_profile.json` 的備份（複製舊版至 `paths.archive_dir`）。
2. 將 `schema_version` 更新為 `"3.0"`。
3. 依據原本的 `priority_order` 與使用者的實際需求，與使用者確認：
   - 哪些屬於硬約束（`hard_constraints`）？是否允許延畢（`targets.allow_extended_study`）？
   - 採用哪種 `decision_model.mode`（`lexicographic`／`tiered`／`weighted`／`pareto`）？
   - 是否需要為特定未來學期加入 `semester_overrides`？
4. 將舊的 `priority_order` 移除（或改由 `decision_model` 完整取代）。
5. 補齊既有 `current_plan.courses[]` 的選用嚴謹欄位（`category`、`evidence_tier`、`risk_level`、`risk_reasons`）與 `backups[].replaces`。
6. 執行 `validate_workspace.ps1` 確認零錯誤，並於 `CHANGELOG.md` 記錄「Schema v2.0 → v3.0 遷移」。
