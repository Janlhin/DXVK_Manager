# TASKS.md — 任务与待裁决台账

字段：ID · 标题 · 类型 · 依赖 · 规模 · 状态 · 验收 / 下一步。每条任务与待裁决项在下方「逐条台账」中另有提出时间、问题、方法与解决时间。
已决条目一律保留，不删除；完成判据均以可机器判定的命令 + 期望退出码给出。工程约束见根目录 [AGENTS.md](AGENTS.md)，历史决策见 [DECISIONS.md](DECISIONS.md)。

| ID | 标题 | 类型 | 依赖 | 规模 | 状态 | 验收 / 完成判据 |
| --- | --- | --- | --- | --- | --- | --- |
| T1 | `verify` 聚合脚本（pytest stdlib 套件） | chore | — | 低 | ✅ 已建（本次基线） | `.\scripts\verify.ps1` 退出 0 |
| T2 | 五份工程文档（README/AGENTS/DECISIONS/TASKS/MANIFEST）+ 接手报告 | docs | — | 中 | ✅ 已建（本次基线） | 结构校验通过 |
| T3 | CI 跑测试 + lint + 提交信息前缀检查 | ci | T1 | 高 | ✅ 已建（本次基线） | push 后 GitHub Actions 全绿；⚠️ 2026-10-14 发现：pyright `--warnings` 语义为「有 warning 即 exit 1」，Linux runner 无 PySide6 必产生 import warning → 自 T9 接入起 CI **从未实际绿过**（T8/T18 的「CI 跑绿」当时为误记）；移除旗标（`152c705`）后 **CI 首次全绿**（run 38586625832） |
| T4 | 提交信息前缀门禁配置 | chore | — | 低 | ✅ 已建（本次基线） | PR 提交信息符合约定前缀 |
| T5 | 声明 PySide6/Pillow 运行时依赖清单 | chore | — | 低 | ✅ 已完成 | MANIFEST.md 已登记 PySide6 6.12.0 / Pillow 12.3.0 + dxvk.conf SHA256；复现脚本实测输出已附（2026-12-22 已按 6.12.1 / 13.0.0 与本仓实际哈希复核） |
| T6 | 静态检查达标（ruff 零警告） | chore | T3 | 中 | ✅ 已完成 | `ruff check .` 退出 0；67 项违规已清零（38 F401+9 UP035+9 UP037+5 I001+2 E741+2 W292+1 UP031+1 F841）；`scripts/verify.ps1` 已接入 ruff 门禁；confspec re-export 加 `__all__` |
| T7 | 死代码治理（vulture/ruff unused） | chore | T6 | 中 | ✅ 已完成 | vulture 零报告（80% 置信度）；清理 4 项白名单死代码：parse.py 不可达代码、util.py 未使用参数 max_bytes、GameCard.qml 死属性 selected；`nul` 文件已由用户在 PowerShell 中手动删除（Windows 保留名） |
| T8 | 运行时边界校验（confkit 解析入口） | feat | — | 中 | ✅ 已建（本次） | `validate.py` + `parse`/`confspec` 守卫 + `tests/test_validate.py`；push 后 CI 跑绿 |
| T9 | 引入 pyright 类型检查（Python 无编译期类型） | chore | — | 中 | ✅ 已完成 | pyright 1.1.414 接入 scripts/verify.ps1 + CI typecheck job；basic 模式；核心层零错误零警告；reportAttributeAccessIssue 降为 warning（PySide6/QML 动态属性假阳性）；util.py 类型注释修复（4 元组声明错误） |
| T10 | UI：封面圆角方案 B（缓存切片） | feat | — | 中 | ✅ 已建（本次，待真机验证） | `covers.ensure_card/ensure_round` 切圆角变体；`models` 暴露 `coverCardUrl`/`coverRoundUrl`；`bridge` 取封面时生成；QML 卡片绑 card、列表头像绑 round；详情弹窗保持原图（待裁决，见下方） |
| T11 | UI：列表右侧空白（方案 A/B） | feat | — | 中 | ✅ 已完成（待真机验证） | 方案 A：名称列限宽 42%（max 480px）+ 元数据列从名称右侧延伸到状态徽标左侧；Column 改为两个独立 Text 水平排列 |
| T12 | UI：列头排序回归 | feat | T11 | 中 | ✅ 已完成（2026-10-14 裁决，待真机验证） | 资源管理器式列头：`GamesPage.qml` 新增 `SortHead` 组件（悬停底色 + 升/降箭头，点击 `bridge.setSort(key)` 与 models.py 既有列头语义一致）；`ListView.OverlayHeader` 需显式 `width: gameList.width`（否则 header 宽 0），首行下移 33px 防遮挡；DXVK 列经隐形占位链（chipPH/detailPH/folderPH）与状态徽标精确对齐；离屏几何探测 + 渲染截图双验证 |
| T13 | UI：配置页信息模型重构 | feat | — | 高 | 🟡 Phase 1 已完成 / Phase 2 未落地 | Phase 1 Python 数据层已建：ConfigListModel 新增 `modifiedCount`/`modifiedSummary`/`resetOption`；bridge 暴露 `modifiedSummary()`/`resetOption(key)`（2026-10-20 补上 reset 的持久化，此前重置后会被下次加载还原）。Phase 2「已改清单」面板**并不存在**：`ConfigPage.qml` 无任何 `modified` / `resetOption` 引用，两个接口当前没有调用方；本次审计据实修正此前「已落于 ConfigPage.qml」的误记。完成判据：新增面板与用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0，`./scripts/verify.ps1` 退出 0 |
| T14 | UI：注释开关入配置页 | feat | — | 低 | ✅ 已完成（2026-10-14 裁决） | 候选 A + 方案 ①：预览栏「带注释」开关（`ConfigPage.qml` DarkSwitch + `conf_comments` 设置键），与设置页原开关共用同一键；SettingsPage 判断放宽为 `!== false` 与 Python 默认 True 对齐；标题绑定控件行左缘 + elide，杜绝英文长文案重叠 |
| T15 | 英文版 i18n | feat | — | 高 | ✅ 已完成（2026-10-14 裁决：全量落地，待真机验证） | 路线 A（qsTr/lupdate/lrelease）：8 个 QML 上下文 + bridge 71 处 tr() + GameListModel `_tr()`；`assets/i18n/app_en.ts/.qm` 236 条全译；设置页「界面语言」卡片（`ui_lang`，重启生效）；选项说明语言独立（confkit `_en` 后缀字段）、预设名保持逻辑键不译、SLANG 搜索别名为数据不译；英文离屏四页渲染验证（分组头/状态徽章/版本类别徽章均已随语言切换），修复预览栏标题重叠与「版本更新」徽章漏译；维护工具 `tests/i18n_fill.py`（词条回填）+ `tests/i18n_probe.py`（抽查+渲染） |
| T16 | 作者身份改写（公开前） | chore | — | 低 | ✅ 已完成 | git-filter-repo 改写 77 个提交：`agent@local` → `Janlhin <72262030+Janlhin@users.noreply.github.com>`；备份在 `dxvk-version-manager-py-backup-20261009-182318`；本地 git config 已设；重写后历史已在远端（2026-10-14 常规推送 `7030660..18f19ac` 确认 origin 即改写后基线，无需 force push） |
| T17 | node-app / web-configurator 处置 | chore | — | 低 | ✅ 已完成（2026-10-14 裁决） | **明确排除出仓库**（许可隔离依 `DECISIONS.md`「2026-10-09 仓库结构与接手基线」）；2026-10-14 迁移精简时已删除 `D:\Projects\DXVK_Manager` 下的两份副本（伞形库提交 `e7de9b8`，删除前与 C 盘正本逐字节比对一致），正本保留在 C 盘源目录；伞形库根 `.gitignore` 排除 `/node-app/`、`/web-configurator/` 防再入库 |
| T18 | 核心层测试覆盖率（build/model/parse round-trip） | test | — | 中 | ✅ 已建（本次） | `tests/test_build.py` 15 例全绿；纳入 `verify` 门禁；push 后 CI 跑绿 |
| T19 | pyright 门禁修复（消除动态库假阳性 error） | chore | T9 | 低 | ✅ 已完成 | 排除 GUI 测试脚本（`qml_smoke.py`/`render_pages.py`）出类型门禁；`bridge.py` 的 `Signal("QVariantList"/"QVariantMap")` 加 `reportArgumentType` ignore；`covers.py` 文件级放宽 `reportOptionalMemberAccess`（Pillow 可选且无 stub）；pyright 现 **0 errors** |
| T20 | **整体重写：编译语言 + 从零设计多语言支持（终极形态评估）** | refactor | — | 特大 | 待裁决（**最核心长线项**） | 语言候选 Go / Rust / C++ / C# / TypeScript；PS7 定位为编排层、不作重写主体；多语言支持自首日起为架构约束而非事后补丁。完成判据：裁决条目写入 `DECISIONS.md` 且 `./scripts/verify.ps1` 退出 0；若启动重写，新增实现后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0、`./scripts/verify.ps1` 退出 0。裁决点与可复用资产见下方附注 |
| T21 | 配置页文档角标 + 提示卡排版重构 | feat | — | 中 | ✅ 已完成（2026-10-15） | 选项行 label 右侧 ⓘ 角标 → 可滚动文档卡：说明/示例/DXVK 原文三区、示例与原文等宽暗底代码块、高度封顶 70%、✕ 与点击外部关闭；`ConfigListModel` 选项行新增 `doc` role（`OptionGroup.doc_parts()`）；悬停 DarkTip 保留显示中文摘要；`fab210c` 补修代码块高度塌陷（TextEdit 溢出压住下一节） |
| T22 | README / 第三方致谢措辞批改 | docs | — | 低 | ✅ 已完成（2026-10-15） | 「Python 重写版」→「独立实现，未复制任何第三方代码；功能设计参考其行为」（`docs/THIRD_PARTY_NOTICES.md` 同步）；删过时的「未实现：封面图显示」；「两类文件」→ 补 dxvk.conf 与伴生文件；界面表补设置页新卡片、游戏墙三段分组、ⓘ 文档角标；「本机 py -3.13」→「于 Python 3.13 验证」、命令统一 `py -3`；开头依赖去重；外部书名引用改为指向 `AGENTS.md` |
| T23 | 平台标签多语言（米哈游 / 手动添加） | fix | — | 低 | ✅ 已完成（2026-10-15，待真机英文验证） | `models.py` 行数据与筛选 chip 的 platformLabel 均过 `_tr`；`i18n_fill.py` GAME_LIST_MODEL 补 10 个平台名 + 「全部」共 11 词条；管线重跑 290 条全译；新增 4 个模型测试（翻译/原始键/筛选/过滤）；QML 配色与详情弹窗改走原始 platform key（顺带修复米哈游/Battle.net 平台色从未命中的老问题）；英文探测 0 failures |
| T24 | 版本库元数据补全（CLI 下载路径） | fix | — | 低 | ✅ 已完成（2026-10-15，待真机复验 date/size） | 根因：GitHub API 限流时 jsDelivr 兜底写入的缓存无 date/size，6h TTL 内详情面板恒显 "-"（本机缓存 95 条全空实证）。修复：① `cache_releases` 写入时合并旧缓存已知的 date/size（兜底列表不再擦除元数据）；② `download_release` 成功后 `_note_download` 把真实归档体积写回缓存条目，列表仍缺元数据时标记 stale 促下次刷新；③ jsDelivr 路径追加 atom feed 日期回填（覆盖最新约 10 个版本）。CLI 与 UI 下载路径同时覆盖。新增 4 个缓存测试。「尚未下载」之谜结案：旧 Tk UI 空态文案（提交 2a117ce 已删），截图来自旧进程，现行 QML 无此串 |
| T25 | 界面语言热切换（ui_lang 免重启） | feat | — | 中 | ✅ 已完成（2026-10-15） | 原 T20 列出的「已知欠账」。实现：① `app_qml.set_language(lang)` 运行时换翻译器（模块级持 `_current_translator` 与 `_engine`），装/卸后 `engine.retranslate()` 刷新全部 QML `qsTr` 绑定（实测单纯增减翻译器不会自动刷新，必须显式 retranslate）；② `GameListModel.retranslate()` 重建 Python 侧已解析字符串——平台标签（存 `platformLabelSrc` 源串）+ 状态徽章（行内存原始 `GameStatus` 于 `_status`，`_status_tuple` 复用）；③ `bridge.setSetting` 在 `ui_lang` 变更时调 `_apply_language`：换翻译器 + `model.retranslate()` + 重译 `_config_target_name` 并发 `configTargetChanged` + 发 `languageChanged`；④ `GamesPage` 接 `onLanguageChanged` 重拉 `platformOptions`/`dxtkCounts` 刷新筛选栏；⑤ 扫描 worker 改为传原始 `GameStatus`，`_apply_statuses` 内部用 `status_for` 重算（为热切换铺路）；⑥ 配置说明文案（docs_language）刻意不随 ui_lang 切换。设置页提示改「切换后立即生效」。新增 3 个 retranslate 单测；`i18n_probe` 加运行时热切换断言；实测 QML qsTr 双向刷新正常 |
| T26 | Epic 扫描器改用 EGL v2 权威清单 | fix | — | 中 | ✅ 已完成（2026-10-15） | 根因：原 `scan_epic_games()` 只读 `ProgramData\Epic\EpicGamesLauncher\Data\Manifests\*.item`（EOS 路径，无游戏清单，本机该目录不存在）→ 7 个 Epic 游戏全漏。真机取证：本机 Epic 为 EGL v2，数据在 `com.epicgames.eglv2`（注册表 `Software\Epic Games\EpicGamesLauncher` 的 `AppDataPath` 指向）；权威清单 `installations.jsonl`（每行含 `dir`/`namespace`/`complete`，首行 header 无 dir），显示名靠 `cache\prod\catalog-cache.json` 按 `namespace` 反查 `item.title`。改动：新增 `_egl_data_root`/`_epic_installations`/`_epic_catalog_titles`/`_epic_legacy_manifests`；`scan_epic_games()` 默认走权威清单（跳过 header、丢弃盘上缺失目录、同目录合并取已装条目、namespace→标题做显示名），旧 `.item` 目录作兜底。实测：本机 7 个（3 out of 10 EP1–5、Alan Wake Remastered、Control）全识别且名称正确。门禁：launcher 测试 +2（installations.jsonl 解析、无 catalog 回退文件夹名）。commit `5547199`，push `161be03..5547199` |
| T27 | WeGame 扫描器改盘扫 rail_apps | fix | — | 中 | ✅ 已完成（2026-10-15） | 根因：原 `scan_wegame_games()` 只读 `HKCU\Software\Tencent` 且要求 `InstallLocation`+`DisplayName` 并存；三角洲（Delta Force）注册表在 `HKCU\Software\Rail\Dfmclient-Win64-Test` 仅 `InstallPath` 且键名不符 → 漏掉，只剩无畏契约命中。真机取证：WeGame 权威清单在盘上 `D:\WeGameApps\rail_apps\`，每游戏一个 `Name(appid)` 文件夹（`DeltaForce(2001918)`/`无畏契约(2001715)`）；中文名可靠来源是目录内 `<显示名>卸载.exe`（三角洲行动卸载.exe → 「三角洲行动」）。改动：新增 `_wegame_apps_roots`（探测 C:/D:/E:/F: 的 `WeGameApps\rail_apps` 与 `rail_apps`）、`_wegame_display_name`（优先卸载程序名、回退文件夹名）、`_wegame_games_from_rail_apps`（解析 `Name(appid)`）、`_rail_apps_game_id`（按 rail id 去重）；`scan_wegame_games()` 改为盘扫为主源、注册表 `Software\Tencent` 兜底，按 `(id)` 合并避免无畏契约「根目录」与「`\live` 子目录」重复。实测：返回 2 个（三角洲行动 2001918、无畏契约 2001715），无重复、中文名正确。门禁：launcher 测试 +3（中文名提取、无卸载程序回退、注册表子目录去重）；整套 104 全绿。commit `53fef36`，push `5547199..53fef36` |
| T28 | PyInstaller 单文件打包 + GitHub v1.0.0 Release | build/release | — | 中 | ✅ 已完成（2026-10-15） | 新增 `dxvk_manager.spec`（onefile / windowed；`hiddenimports` 覆盖 PySide6 Qt 子模块，`datas` 带 `assets` 与 `dxvk_toolkit/ui/qml` 进 `_MEIPASS`；QtQuick/Controls/Layouts 的 QML 库由 `PySide6.QtQuickControls2` 钩子收集）+ `pyi_launch.py` 冻结入口（委托 `dxvk_toolkit.__main__.main`，规避顶层脚本相对导入问题）。独立 `venv_build` 用官方源装 `PySide6==6.12.0`/`Pillow`/`PyInstaller 6.22.3`。产物 `dist/DXVK-Version-Manager.exe` 单文件 172M：CLI `--scan-games`（扫出 46 个 Steam 游戏）与 offscreen GUI 冒烟（进程存活 7s，QML 引擎加载成功）均通过。`.gitignore` 排除 `venv_build/`、`dist/`。代码 `__init__.py` 的 `APP_VERSION="1.0.0"` 已就位。提交 `28edc95`，annotated tag `v1.0.0`，`gh release create` 在 `Janlhin/DXVK_Manager` 发布并附 exe 资产（release 页验证 published，非 draft/prerelease） |
| T29 | 项目许可由 MIT 变更为 GPL-3.0 | docs | — | 中 | ✅ 已完成（2026-10-15） | 用户指定「项目 License 是 GPL 3.0」。改动：① `LICENSE` 全文替换为 GNU GPL v3.0 官方文本（gnu.org 原文 35,149 B，SHA256 `3972dc97…36986`；原 MIT 文本移除）；② `README.md`「许可证与致谢」改 GPL-3.0 并补版权行（© 2026 DXVK Version Manager（Python edition）贡献者）；③ `docs/THIRD_PARTY_NOTICES.md` 首句与结语同步（删除「可自行选择以 GPL-3.0 分发」过时表述）；④ `DECISIONS.md` 追加决策记录。核查无其余落点：`config/pyproject.toml` 无 [project] 元数据表、源码文件头无 MIT 声明、伞形库 docs 无「本项目 MIT」表述。GitHub licensee 识别将由 MIT 自动更新为 GPL-3.0；v1.0.0 Release 说明补「许可证」章节。commit `c063d17` |
| T30 | README 全面加入 emoji 风格 | docs | — | 低 | ✅ 已完成（2026-10-15） | 用户要求「README 要多 emoji」。改动：主标题 🎮 + 八个章节标题（🚀🖥️💻📁🛠️🆚🧪📜）+ 功能清单 4 条 + 界面表五个页面 + 实现要点 8 条 + 与原版差异（✅/✨ + 6 条） + 开发校验段 + 许可致谢 4 条，全部加 emoji 前缀；代码块与命令行示例保持原样。纯视觉升级，+50/-50 成对替换无内容变更（已逐行核对 diff）。commit `feb2e07`（2026-12-22 根目录整理时按统一文档风格改为纯文本，功能描述未删减） |
| T31 | 安装前反作弊警告 | feat | — | 中 | 待办（未开工，2026-10-15 记录） | 背景：2026-10-15 同类工具盘点——为带反作弊的在线游戏安装 DXVK 存在封号风险，安装/接管前应有明确警告。方向：安装/接管流程前检测反作弊信号（游戏目录及子目录内的反作弊组件文件、在线游戏特征等，具体信号清单与提示文案待裁决），命中则弹警告确认后才继续。边界：功能概念可参考（同类工具 DXVK-Studio-CE 已实现），但**必须独立实现**——其许可禁止复用代码/架构/设计；本项目与其零关联。完成判据：新增信号检测与确认弹窗用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0，`./scripts/verify.ps1` 退出 0 |
| T32 | 支持全部 DXVK 及其衍生版本选择 | feat | — | 高 | 待办（未开工，2026-10-15 用户确定方向） | 用户原话：「未来将支持所有 DXVK 及其衍生版本选择」。现状：版本来源仅「官方 DXVK + DXVK-GPLAsync」两段切换。目标：扩展为全部 DXVK 衍生分支（fork）可选，覆盖版本列举 / 下载 / 缓存 / 安装 / UI 分组全链路。待调研项：收录清单（如 DXVK-Sarek、dxvk-nvapi 等）、各源分发形态（Release 资产 / CI 构建 / 仅源码）与授权、优先级与范围裁决。完成判据：收录清单写入 `MANIFEST.md`，新增来源的列举/下载/缓存/安装用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0，`./scripts/verify.ps1` 退出 0 |
| T33 | 窗口版 curl 控制台闪烁修复 | fix | — | 低 | ✅ 已完成（2026-10-15） | 用户实机反馈：启动 exe 后「一直弹 curl.exe」。根因：PyInstaller 无控制台构建下，`net.py` 的 curl 回退（`_curl_get` / `_curl_download` 两处 subprocess 调用）每次都会为控制台子进程新开可见窗口；本机 urllib 直连不稳使回退频繁 → 持续弹窗。修复：两处加 `CREATE_NO_WINDOW`（`_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)`，跨平台安全）。验证：pytest 104 / ruff / pyright 全绿；源码级 `_curl_get`/`_curl_download` 实测通过；重打包后 offscreen 冒烟通过。已替换用户本机 `Downloads\Programs` 下的 exe（旧版备份为 `.exe.old`）。commit `f0a2d82` |
| T34 | v1.0.1 发布（curl 弹窗修复版）+ v1.0.0 替换 | release | — | 低 | ✅ 已完成（2026-10-15） | 用户指令：「把修复版发成 v1.0.1 Release，GitHub release 换掉」。执行：① 版本号 1.0.0→1.0.1（`__init__.APP_VERSION` + `app_qml.setApplicationVersion`，commit `f2b1efd`）；② 重打包 exe（172M、offscreen 冒烟通过），并替换用户本机 Downloads 副本（17:40 版）；③ tag `v1.0.1` 推送（push `d9d2d85..f2b1efd` + new tag）；④ `gh release create --latest` 发布完成并上传资产（`DXVK-Version-Manager.exe`，180,233,444 B，uploaded）；⑤ **v1.0.0 换掉**：旧资产删除（assets 归零）、说明置顶「已废弃」提示并指向 v1.0.1。备注：沙箱守卫两次中断长链命令（冒烟后/大文件 cp），拆分为单步后全部完成 |
| T35 | 部分游戏无封面（海报）补齐 | feat | — | 中 | 待办（未开工，2026-10-15 用户记录） | 现象：部分游戏在游戏墙卡片 / 详情弹窗中没有封面。根因（2026-10-20 复核）：封面只由 `covers.source_urls` 生成 **Steam CDN** 地址（按 appid），因此 ① 非 Steam 平台（Epic / GOG / Ubisoft / WeGame / 米哈游 / 手动添加）天然无封面；② Steam 游戏取不到 `library_600x900` 等资源时也没有兜底图。原记录所说的「经 PCGamingWiki 查询」已与代码不符，`metadata.py` 亦已按 T36 删除，接入时按新数据源重新实现。方向（待裁决）：① 扩展封面源（分层）：**无凭据层**——Steam 按 appid 直取 Steam CDN 头图兜底；**第三方图库层（用户自备免费 API key，设置页配置）**——**IGDB**（Twitch 开发者 app → Client ID/Secret 换 OAuth token，约 60 天需刷新；限速 4 req/s；免费、非商用；封面 + 完整游戏元数据）、**SteamGridDB**（专做游戏库美术的社区库：Grid 竖版/横版、Hero、Logo、Icon；免费 API key；支持按 Steam appid 或名称检索）、RAWG 等其他源按需调研；回退顺序与优先级待定；② 手动指定封面（详情弹窗选本地图片，写入 `games-meta` 缓存）；③ 兜底占位卡（首字母 + 平台色；`GameDetailDialog` 已有空态雏形）；④ 失败标记与重试策略（复用网络模块的代理 / curl 回退链）。凭据、授权与配额以各家现行条款为准（接入时复核）。用户原话：「有些游戏没海报，写入文档，之后要弄」；2026-10-15 补充：「T35 可以增加 IGDB 等平台的封面」。完成判据：新增多平台封面源与占位卡用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0，`./scripts/verify.ps1` 退出 0 |
| T36 | 死代码与休眠模块处置 | chore | — | 低 | ✅ 已完成（2026-10-20） | 按 `AGENTS.md` 删除分级执行：① 删除休眠模块 `dxvk_toolkit/metadata.py`（PCGamingWiki，无调用方）与 `paths.meta_dir()`；② 删除 `covers.py` 的 Tk 遗产（`CoverLoader`/`photo_for`/`platform_placeholder`/`placeholder_image`/`_PHOTO_CACHE`/`forget`/`ImageTk` 依赖），文件 505→256 行；③ 删除 `util.py` 的 `guess_main_executable`/`ensure_unique_dir_name`/`human_age`/`clear_dxvk_probe_cache`；④ 删除 `steam.has_backups`（连同 `_BACKUP_SUFFIX`）、`sources.installed_size`、`confkit.validate.validate_config_values_text`、`bridge.coverUrlFor`。ruff/pyright 零错误、116 项测试全绿、QML 冒烟 PASS。同步更新 README/`docs/THIRD_PARTY_NOTICES.md`（移除 PCGW 行）与包 docstring。 |
| T37 | 架构整改：拆分 bridge / steam / QML | refactor | T13 | 高 | ✅ 已完成（2026-10-20） | 四步全部落地：① `steam.py` 的检测半部拆为 `dxvk_toolkit/detect.py`（338 行），`installer` 改为导入 `detect`，解除「安装层反向依赖发现层」；`steam` 保留检测名转发以兼容既有调用与测试；② 配置目标存储与预设迁至 `ui/config_store.py`（无 Qt 依赖、可单测）；③ QML 侧建立回归网（`tests/qml_check.py` 静态结构与词条基线 + `tests/qml_components.py` 组件级离屏加载），随后 `ConfigPage.qml`（1595→装配层）拆为 8 个子组件，`DarkSwitch`/`MiniButton` 提取为共享件，`SettingsPage.qml` 同步改用共享件；④ `ui/bridge.py`（1306 行）拆为 `ui/bridge/` 包：`facade.py` 保留全部槽与信号（QML 零改动）+ `library.py`/`versions.py`/`config.py`/`settings.py` 四个领域服务 + `jobs.py`（线程池/忙碌计数/在途去重）+ `base.py`（公共基类，翻译上下文固定为 `Bridge`）。新增 `tests/test_bridge_contract.py` 钉住 54 槽 + 15 信号的名称与参数个数。验证：pytest 全绿、ruff/pyright 干净、QML 两道门禁通过、qml_smoke 0 问题；拆分前后 6 个页面截图 5 个逐像素一致（settings 页差异经同版本自比对证实为离屏渲染抖动）。 |

## 逐条台账：提出时间 / 问题 / 方法 / 解决时间

| ID | 提出时间 | 问题 | 方法 | 解决时间 | 完成判据（命令 + 期望退出码） |
| --- | --- | --- | --- | --- | --- |
| T1 | 2026-10-09 | 无统一本地校验入口，检查结果不可复现 | 建立聚合脚本并接入核心测试套件 | 2026-10-09 | `.\scripts\verify.ps1` 退出 0 |
| T2 | 2026-10-09 | 工程目标、规则、决策与来源缺少单一真相源 | 建立根目录五份文档与接手报告 | 2026-10-09 | `.\scripts\verify.ps1` 退出 0；文档结构检查退出 0 |
| T3 | 2026-10-09 | 持续集成未运行测试与静态检查 | 接入测试、lint、类型与提交信息前缀检查，移除 `--warnings` 旗标 | 2026-10-14 | `.\scripts\verify.ps1` 退出 0；CI 验证工作流全绿 |
| T4 | 2026-10-09 | 提交信息前缀缺少自动门禁 | 配置前缀检查并接入 PR 检查 | 2026-10-09 | `npx --no -- commitlint --from HEAD~1 --to HEAD` 退出 0 |
| T5 | 2026-10-09 | 运行期第三方依赖与来源未声明 | 建立依赖清单并附复现脚本与哈希 | 2026-10-09（2026-12-22 复核更新） | `python -m pip show PySide6 Pillow` 退出 0；`git cat-file -p HEAD:assets/dxvk.conf` 退出 0 |
| T6 | 2026-10-09 | 静态检查存在大量告警 | 逐项清零并接入门禁 | 2026-10-09 | `python -m ruff check --config config/pyproject.toml .` 退出 0 |
| T7 | 2026-10-09 | 存在不可达代码与未使用符号 | 按删除分级清理白名单项并核查剩余符号 | 2026-10-09 | `python -m ruff check --config config/pyproject.toml .` 退出 0 |
| T8 | 2026-10-09 | 配置解析入口缺少边界校验 | 新增校验守卫与对应测试 | 2026-10-09 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T9 | 2026-10-09 | Python 无编译期类型检查 | 接入 pyright basic 模式并纳入门禁 | 2026-10-09 | `python -m pyright -p config/pyrightconfig.json` 退出 0 |
| T10 | 2026-09-14 | 封面圆角在离屏后端无法用遮罩稳定渲染 | 缓存期用 Pillow 生成圆角与圆形切片 | 2026-10-09（待真机渲染验证） | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T11 | 2026-10-09 | 游戏列表行右侧留白过多 | 名称列限宽 + 元数据列填满剩余行宽 | 2026-10-14（待真机验证） | `python tests/qml_check.py` 退出 0 |
| T12 | 2026-10-14 | 列头排序与对齐回归 | 新增 `SortHead` 组件与离屏几何探测 | 2026-10-14（待真机验证） | `python tests/qml_check.py` 退出 0 |
| T13 | 2026-10-09 | 配置页信息模型缺少统计、重置与已改清单 | Phase 1 建立数据层与桥接接口；Phase 2 面板待落地 | Phase 1：2026-10-20；Phase 2：未解决（截至 2026-12-22） | Phase 2 落地后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T14 | 2026-10-09 | 注释开关藏在设置页，配置时不可见 | 预览栏就地开关，与设置页共用同一设置键 | 2026-10-14 | `python tests/qml_check.py` 退出 0 |
| T15 | 2026-10-09 | 界面只有中文 | 全量接入翻译工具链与维护脚本 | 2026-10-14（待真机验证） | `python tests/i18n_fill.py --check` 退出 0 |
| T16 | 2026-10-09 | 历史提交作者身份需统一 | 先备份再用筛选工具批量改写 | 2026-10-09（远端确认 2026-10-14） | `git log -1 --format=%ae` 输出约定邮箱且退出 0 |
| T17 | 2026-10-09 | 外部参考克隆是否入库与许可隔离 | 明确排除出仓库并在忽略规则中防再入库 | 2026-10-14 | `git status --short` 不含 `/node-app/` 与 `/web-configurator/` 且退出 0 |
| T18 | 2026-10-09 | 核心层构建与解析缺少往返测试 | 补充 15 个 round-trip 用例并纳入门禁 | 2026-10-09 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T19 | 2026-10-09 | 动态库属性触发类型检查假阳性 | 缩小检查范围并精确放宽规则 | 2026-10-09 | `python -m pyright -p config/pyrightconfig.json` 退出 0 |
| T20 | 2026-10-09 | 长期技术栈与多语言架构是否重写 | 挂起待裁决，保留可复用资产清单 | 未解决（待裁决，截至 2026-12-22） | 裁决写入 `DECISIONS.md` 且 `./scripts/verify.ps1` 退出 0；启动后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T21 | 2026-10-15 | 选项说明、示例与原文混成一段且长文本溢出 | 角标打开分区可滚动文档卡并约束高度 | 2026-10-15 | `python tests/qml_check.py` 退出 0 |
| T22 | 2026-10-15 | README 与致谢措辞过时 | 按当前实现改写并同步第三方声明 | 2026-10-15（2026-12-22 再整理） | `.\scripts\verify.ps1` 退出 0 |
| T23 | 2026-10-15 | 平台标签未随语言切换 | 统一走翻译函数并回填词库与模型测试 | 2026-10-15（待真机验证） | `python tests/i18n_fill.py --check` 退出 0 |
| T24 | 2026-10-15 | 兜底版本缓存缺少日期与体积 | 缓存合并、下载回填与日期补全 | 2026-10-15（待真机复验） | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T25 | 2026-10-15 | 切换界面语言需重启 | 运行时换翻译器并刷新 QML 与模型字符串 | 2026-10-15 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T26 | 2026-10-15 | Epic 扫描漏掉 EGL v2 安装的游戏 | 改读权威清单并按目录缓存反查标题 | 2026-10-15 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T27 | 2026-10-15 | WeGame 扫描漏掉仅写安装路径的游戏 | 盘扫应用目录为主源、注册表兜底并按 ID 去重 | 2026-10-15 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T28 | 2026-10-15 | 缺少单文件分发与正式发布 | 编写打包描述与冻结入口并发布资产 | 2026-10-15 | `python -m PyInstaller packaging/dxvk_manager.spec` 退出 0（打包环境） |
| T29 | 2026-10-15 | 项目许可定位需与 GPL-3.0 对齐 | 替换许可全文并同步声明与致谢 | 2026-10-15 | `.\scripts\verify.ps1` 退出 0 |
| T30 | 2026-10-15 | README 视觉风格要求 | 统一加入表情前缀（2026-12-22 改回纯文本） | 2026-10-15 | `.\scripts\verify.ps1` 退出 0 |
| T31 | 2026-10-15 | 为带反作弊的在线游戏安装 DXVK 有封号风险 | 安装/接管前检测信号并弹确认（待裁决信号清单与文案） | 未解决（待办，截至 2026-12-22） | 新增用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T32 | 2026-10-15 | 版本来源仅限官方与 GPLAsync | 扩展衍生分支全链路（待裁决收录范围与授权） | 未解决（待办，截至 2026-12-22） | 新增用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T33 | 2026-10-15 | 窗口版启动时 curl 回退弹出控制台窗口 | 为子进程创建标志加隐藏窗口位 | 2026-10-15 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 |
| T34 | 2026-10-15 | 修复版需发布并替换旧版本 | 升版本号、重打包、发布新资产并废弃旧资产 | 2026-10-15 | `python -c "from dxvk_toolkit import APP_VERSION; assert APP_VERSION == '1.0.1'"` 退出 0 |
| T35 | 2026-10-15 | 部分平台与资源缺失时出现无封面卡片 | 分层封面源、手动指定与占位卡（待裁决） | 未解决（待办，截至 2026-12-22） | 新增用例后 `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T36 | 2026-10-20 | 存在休眠模块与无调用方符号 | 按删除分级清理并同步文档 | 2026-10-20 | `python -m ruff check --config config/pyproject.toml .` 退出 0；`python -m pyright -p config/pyrightconfig.json` 退出 0 |
| T37 | 2026-10-20 | 桥接与 QML 单文件过大、难以验证 | 先建静态与离屏回归网，再分包与组件化 | 2026-10-20 | `python -m pytest -c config/pyproject.toml tests -q` 退出 0；`python tests/qml_check.py` 退出 0 |

## 待裁决项台账

| 项 | 提出时间 | 问题 | 方法 | 解决时间 | 完成判据（命令 + 期望退出码） |
| --- | --- | --- | --- | --- | --- |
| 详情弹窗大封面是否圆角 | 2026-09-14 | 详情弹窗沿用原图还是与卡片一致切圆角 | 当前保持原图，待用户给出具体选项后实现 | 未解决（待裁决，截至 2026-12-22） | 裁决落地后 `python tests/qml_check.py` 退出 0、`python tests/i18n_fill.py --check` 退出 0、`./scripts/verify.ps1` 退出 0 |
| T13 Phase 2「已改清单」面板 | 2026-10-09 | Python 侧统计与重置接口尚无 QML 调用方 | 补面板、接线与回归用例 | 未解决（进行中，截至 2026-12-22） | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T31 反作弊信号清单与提示文案 | 2026-10-15 | 命中信号范围与确认文案需拍板 | 给出 2–4 个具体方案与推荐项后实现 | 未解决（待裁决，截至 2026-12-22） | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T32 衍生版本收录范围与授权 | 2026-10-15 | 收录哪些分支、如何处理仅源码分发与授权 | 调研后在 `MANIFEST.md` 登记并扩展全链路 | 未解决（待裁决，截至 2026-12-22） | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |
| T35 封面数据源与凭据策略 | 2026-10-15 | 是否接受用户自备第三方 API key、回退优先级 | 分层实现无凭据源、自备凭据源与占位卡 | 未解决（待裁决，截至 2026-12-22） | `python -m pytest -c config/pyproject.toml tests -q` 退出 0 且 `./scripts/verify.ps1` 退出 0 |

## T20 附注：编译语言重写 + 从零设计多语言支持

**定位**：PySide6 版功能待办清零、界面稳定后的终极形态选项。承接 `DECISIONS.md`
「2026-09-13 架构决策：暂不换前端」——该决策明确「等功能待办清完、界面不再大改后再评估重构」，
本项即该评估的正式立项，**非近期工程**，标记待裁决挂起直至触发条件满足。

### 裁决点（启动前须逐项拍板）

1. **语言与 UI 栈**（初步对比，届时以原型验证为准）：
   - **C#**（Avalonia / WPF）——Windows 单平台最顺，GUI 生态与本地化资源体系（resx）成熟；
   - **Rust**（Slint / egui / Tauri）——内存安全 + 单文件分发；Slint 自带翻译体系，GUI 生态较新；
   - **Go**（Wails / Fyne / Qt bindings）——构建与分发最简，GUI 绑定层质量参差；
   - **C++ / Qt**——自 PySide6 迁移最平缓（QML 可大量直接复用），代价是内存安全与开发效率；
   - **TypeScript**（Electron 或 Tauri 壳；样式层 SCSS 与语言裁决正交，web 系 UI 均可用）——
     **原版蓝本即 TS/Electron（node-app），本领域可行性有实证**；多语言生态全候选最成熟
     （i18next / FormatJS：键名编译期类型检查、复数、语言热切换、伪本地化插件），与从零设计多语言支持
     的基线契合；代价：Electron 分发重（百 MB 级），Tauri 轻但壳需 Rust。许可注意：node-app 为
     MIT，重写借鉴其代码保留版权声明即合法；web-configurator 为 GPL-3.0，仍只能参照交互、不可复制代码；
   - **PowerShell 7 —— 不作重写主体**：GUI 无成熟出路（WPF 互操作仅 Windows，无 Avalonia 级方案）、
     脚本分发易被 AV 误报，本地化仅消息资源级机制（无复数/日期数字格式化/RTL）。
     其正确定位：**入口与编排层**（启动/诊断/verify 已是 PS1，维持现状），另可选伴生交付
     「PS7 模块 CLI 前端」（扫描/安装/还原命令化，供自动化场景），属增量交付、不计入重写。
2. **重写范围**：整体重写 vs 核心层先行移植（`parse`/`build`/`validate`/`sources` 为纯标准库逻辑，与 UI 完全解耦，可独立先行）。
3. **时机**：T13 收尾、真机验证清单清零后启动评估；与 bridge 拆分议题合并考虑。

### 从零设计多语言支持的基线（T15 的经验前置为架构约束）

- **源语言不硬编码**：源串即键或独立键名，文案全部外置——T15 的 71 处 tr() 逐文件补包、3 处漏译返工，即「事后补多语言」的代价实证；
- **词条校验进持续集成**：缺失/漏译键直接红（`tests/i18n_fill.py` 逐键断言思路升格为门禁）；
- **复数 / 占位符 / 日期数字走通用本地化格式**，禁止拼接串；预留 RTL；**语言热切换**（已于 T25 实现：`ui_lang` 免重启，换翻译器后 `engine.retranslate()` 刷新 QML + `GameListModel.retranslate()` 重建模型字符串）；
- **伪本地化测试**：拉长串 + 变音符暴露布局硬编码（T14 预览栏标题重叠即此类缺陷）；
- **逻辑键与展示文案分离**：预设名/模式名不得作为逻辑判断依据（对应「性能优先/纯净」不译的权宜之计）。

### 可复用资产

`confspec`/`curate` 的 dxvk.conf 知识库与 PURPOSE 数据、SLANG 别名表、设置/账本结构、
现有测试用例语义均可直接导出；QML 界面结构（若最终选 Qt 系）可参照移植；
node-app 的扫描/版本管理流程语义与 web-configurator 的 dxvk.conf 配置交互设计可作产品参照
（代码均不复制，许可边界见裁决点 1）。

> 可执行项（状态非「待裁决」）≥ 3；待裁决项占多数属接手期正常现象，不得为压低阻塞指标而擅设默认。
