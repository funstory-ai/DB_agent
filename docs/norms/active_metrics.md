# 活跃指标统一口径（13 个翻译事件）

> **非任务大类**。凡新需求涉及「活跃 / DAU / WAU / MAU / 留存 / 活跃天数 / 活跃设备 / 活跃用户」，
> 先读本文件再写 SQL。这是跨 `query` / `dashboard` / `audit` 复用的口径规范。
> 定案来源：用户 2026-12-10；落地样板：T157（定稿 `sql/reports/dashboard_fullfunction_translate_metrics_20261208.sql`）。

## 0. 一句话定案（强制）

1. **新任务默认口径**：今后所有新查询 / 新看板 / 新分析，只要涉及「活跃」，一律以 **13 个翻译事件的并集**为基础定义，不再默认用单一 `translate_page`（网页翻译）。
2. **老报表数字保留老口径**：已交付的历史报表数字（飞书已填格、核心月报、datapack、既有 Superset 看板等）**不回填、不重算、不替换**（P044）。本口径只用于**新列 / 新任务 / 新图**。
3. **显式例外才用老口径**：仅当用户明确点名「网页翻译日活 / 网页翻译月活 / translate_page 口径」时才用 `translate_page` 单事件，并在结论里写明。不得因为「和历史比」就默认沿用老口径——正确做法是新口径单列一行，历史格保持原样。
4. 跨事件汇总必须 **`COUNT(DISTINCT device_id)`**，禁止把各事件的 device_count 相加。

## 1. 事件全集（13）

来源 = T025 的 14 个翻译业务剔除侧栏 `translateTextInSidePanel`（用户 2026-12-08 明确不算翻译功能）；`openSidePanel` 本就不进行为统计；BabelDoc 账号级、不走 `user_behaviour`，不并入。

| # | event_name | 类型 | 说明 |
|---|-----------|------|------|
| 1 | `translate_page` | 原生 | 网页翻译；**含各 page_type**（PDF/电子书是它的切片），不要从网页分母里挖走 |
| 2 | `translate_video_subtitle` | 原生 | 视频字幕 |
| 3 | `selection_translate` | 原生 | 划词（≠圈选） |
| 4 | `translate_input` | 原生 | 空格翻译；无 `space_translate` 埋点 |
| 5 | `mouse_hover_translate` | 原生 | 悬浮 |
| 6 | `translate_image_client` | 原生 | 免费图片 |
| 7 | `translate_image` | 原生 | Pro 图片 |
| 8 | `use_ai_subtitle` | 原生 | AI 字幕 |
| 9 | `translate_manga` | 原生 | 漫画 |
| 10 | `screenshot_area_translate` | 原生 | 圈选；一次操作多同名事件，PV 会放大，只比 UV |
| 11 | `translate_pdf` | **合成** | `translate_page` + `page_type='pdfReader'` + `main_frame='1'` |
| 12 | `translate_pdf_pro` | **合成** | `page_type='pdfProReader'` + `main_frame='1'` |
| 13 | `translate_ebook` | **合成** | `page_type='ebookBuilder'` + `main_frame='1'`（≠ `ebookReader`） |

事件定义细节见 [`translate_biz.md`](translate_biz.md)；禁止各任务自行发明事件名。

## 2. ★ 三张表的事件名覆盖不同（最容易写错）

只读实测（2026-12-10）：

| 表 | 命中几个翻译事件 | 坑 |
|----|------------------|----|
| `immdata.user_behaviour` | **10 个原生** | **没有** `translate_pdf` / `translate_pdf_pro` / `translate_ebook` 字面量；PDF/电子书靠 `translate_page` 的 `page_type` 覆盖。IN 列表里写全 13 个不会漏数（后 3 个命中 0 行），但不要以为 behaviour 里有这三个事件 |
| `immdata.imm_event_device_count_by_utf8_day`（日表） | **11 个**（10 原生 + 侧栏） | 同样**没有**合成事件；日表上做「13 事件」实际就是 10 个原生事件并集；侧栏需显式剔除 |
| `immdata.imm_device_event_by_utf8_week`（周表） | **14 个**（13 + 侧栏） | 唯一有合成事件的表；做 13 事件需 `event_name <> 'translateTextInSidePanel'` |
| `immdata.imm_translate_biz_firstuse_weekly_retention` | 13 业务（`biz_code`） | 做留存读这张，剔除 `biz_code='side_panel'`；BabelDoc 在另一张表，不并入 |

## 3. 主体与时间

| 项 | 规则 |
|----|------|
| 活跃主体 | **设备 `device_id`**（插件口径，与 T025 / T157 一致）；`COUNT(DISTINCT device_id)` 跨事件去重 |
| 账号级活跃 | 若需求明确要「活跃用户数」而非设备，须另行按 P016 双路径归并到 userid，并**标注与设备口径不可比**；不得把设备数当人数 |
| 转化主体 | 活跃看设备，但付费 / 转化分子仍按 P018 归 userid；两套主体不要混用 |
| 北京日 | `DATE(add_hours(created_ts, 8))`；`user_behaviour` 必须限 `created_ts` 范围，UTC 粗界为北京日 `D` → `[D-1 16:00, D 16:00)`，禁止对时间列套函数后过滤 |
| 移动端 | android/ios/ipados 的 `device_id` 大部分不在 `imt_deviceinfo`（P037）；涉及移动端须说明缺口 |

## 4. 剔除规则（与日表 TASK 对齐）

1. `version <> '1.11.4'`；
2. 侧栏 `translateTextInSidePanel` 不算（13 事件全集已不含；从周表读时需显式排除）；
3. Rule A 油猴集成流量：`install_from='official_userscript'` 且 (ios/Safari 或 macos/Maxthon)，与 TASK `update_imm_event_device_count_by_utf8_day` 一致；
4. **★ `NOT IN` 子查询必须 `device_id IS NOT NULL`**（P058）：T157 实测 Rule A 子集 28,092 行里有 3,282 行 NULL device_id，不加则 `NOT IN (…,NULL,…)` 使主查询全为 UNKNOWN，日活恒为 0。优先用 LEFT JOIN anti-join 或行内 CASE 等价写法交叉验证。
5. BabelDoc（账号级、走 `imm_babel_doc_record`）不并入设备活跃；单列留存。

## 5. 可复用 SQL 骨架

### 5.1 单日全功能日活（直查 behaviour，实测 1.4s / 1292 万行，无需新中间表）

```sql
-- 占位符由调用方注入北京日 D 的 UTC 粗界：
--   created_ts >= '<D-1 16:00:00>' AND created_ts < '<D 16:00:00>'
SELECT DATE(add_hours(created_ts, 8)) AS dates,
       COUNT(DISTINCT device_id) AS dau_13func
FROM immdata.user_behaviour
WHERE created_ts >= '<D-1 16:00:00>' AND created_ts < '<D 16:00:00>'
  AND version <> '1.11.4'
  AND event_name IN (
    'translate_page','translate_video_subtitle','selection_translate','translate_input',
    'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
    'translate_manga','screenshot_area_translate',
    'translate_pdf','translate_pdf_pro','translate_ebook'
  )
  AND device_id NOT IN (
    SELECT DISTINCT device_id FROM immdata.user_behaviour
    WHERE created_ts >= '<D-1 16:00:00>' AND created_ts < '<D 16:00:00>'
      AND version <> '1.11.4'
      AND device_id IS NOT NULL                 /* ★ 不可省，见 P058 */
      AND LOWER(TRIM(install_from)) = 'official_userscript'
      AND (LOWER(TRIM(os_name)) = 'ios'  AND TRIM(browser_name) = 'Safari'
        OR LOWER(TRIM(os_name)) = 'macos' AND TRIM(browser_name) = 'Maxthon')
  )
GROUP BY dates;
```

### 5.2 单周全功能周活（读周表，周一 UTC 00:02 就绪）

```sql
SELECT week_start_day, COUNT(DISTINCT device_id) AS wau_13func
FROM immdata.imm_device_event_by_utf8_week
WHERE event_name IN (
  'translate_page','translate_video_subtitle','selection_translate','translate_input',
  'mouse_hover_translate','translate_image_client','translate_image','use_ai_subtitle',
  'translate_manga','screenshot_area_translate','translate_pdf','translate_pdf_pro','translate_ebook'
)
GROUP BY week_start_day;
```

### 5.3 留存

读 `imm_translate_biz_firstuse_weekly_retention`，`biz_code <> 'side_panel'`，取 `cohort_week_start` + `ret_w1..w4_devices`；全功能周留存按 T157 §5 观察口径（窗口内首用，与 T025 全历史 cohort 不可比），**不挂板、不与历史数直接对比**。

> 完整分功能 / 全功能 / 留存 SQL 见 `sql/reports/dashboard_fullfunction_translate_metrics_20261208.sql`，不要另起一套。

## 6. 新老口径隔离（P044 的具体落点）

| 载体 | 老口径（保持不动） | 新口径（只做新增） |
|------|-------------------|-------------------|
| 飞书概览 new `yMUE15` | C 列「网页翻译日活(dau)」、G=E/C | B 列「全功能日活」（T157 已填 340 天） |
| 飞书月活 `wbiWtt` | E 列「月活(user自建)」 | F 列「全功能月活」（T157） |
| 飞书周活 / 周留存 | H/I 列周活/增幅；留存格 | J/K（周活）、D/E（周留存）全功能列 |
| 核心月报 / datapack | 历史各期正文与 Excel 数字 | 新一期如需活跃，另起「全功能」行，注明口径 |
| Superset 既有看板 | 原图 SQL 不改 | 新 Dataset `ds_fullfunction_weekly_active` |

**禁止**：拿 13 事件数去改历史格、回填老列、或用新数解释老数字的差异。发现差异先在任务文档写清两套口径，按 P043 标注，不臆断原因。

## 7. 交付前检查清单

- [ ] SQL 的 `event_name IN` 是否 13 个（周表）/ 10 个原生（behaviour/日表，靠 translate_page 覆盖 PDF/ebook）？
- [ ] 是否排除侧栏、BabelDoc、`1.11.4`、Rule A？
- [ ] `NOT IN` 子查询是否带 `device_id IS NOT NULL`？
- [ ] 是否 `COUNT(DISTINCT device_id)` 跨事件去重，而非相加？
- [ ] 是否限定 `created_ts` 范围、用北京日切分？
- [ ] 是否在结论里写明「13 事件全功能口径」并与老报表数字隔离？
- [ ] P019 抽样：抽日 / 抽周核对 grain 唯一、全功能值介于 MAX(单事件) 与 Σ(单事件) 之间。

## 关联

- T157（定案与飞书/看板落地）、T025（分业务周留存）、T166（11 类翻译事件 union 的老核对，属历史口径）
- [`translate_biz.md`](translate_biz.md) 事件定义 · [`web_events.md`](web_events.md) 网站访问（不是翻译活跃）· pitfalls P044 / P058
