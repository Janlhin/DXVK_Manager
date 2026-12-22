# 贡献指南

DXVK Version Manager（Python 版）是 Windows 桌面工具：核心层与命令行仅用标准库，图形界面用 PySide6，封面用 Pillow。
唯一规则载体见根目录 [AGENTS.md](../AGENTS.md)；文档索引见 [README.md](README.md)。

## 环境准备

- Python 3.13（运行时版本见根目录 `.python-version`）。
- 安装开发期依赖（ruff / pyright / pytest）：

```powershell
python -m pip install -r config/requirements-dev.txt
```

- 安装运行期依赖（PySide6 / Pillow）：

```powershell
python -m pip install -r config/requirements.txt
```

不装运行期依赖也能跑核心层与命令行，模型相关测试在缺少 PySide6 时自动跳过。第三方来源、哈希与许可结论见根目录 [MANIFEST.md](../MANIFEST.md)。

## 本地验收

本地与持续集成共用唯一验收入口：

```powershell
.\scripts\verify.ps1
```

唯一 npm 入口只转发到该脚本：

```powershell
npm run verify
```

`verify` 依次执行 `ruff` → `pyright` → `pytest tests` → QML 结构与词条基线 → 英文词库一致性 → 配置层金标准（含组件级离屏加载）。单项检查可单独运行：

```powershell
python -m ruff check --config config/pyproject.toml .
python -m pyright -p config/pyrightconfig.json
python -m pytest -c config/pyproject.toml tests -q
```

界面冒烟检查需要显示环境，不在无显示环境的必过门禁内；改动界面后请在本机手动运行。

## 代码与文档位置

- `main.py` — 主程序与命令行入口；`dxvk_toolkit/` — 核心层（confkit 配置核心、standalone 独立配置器、ui 界面与 bridge）。
- `tests/` — pytest 套件、金标准与基线数据。
- `config/` — 工具配置；`scripts/` — 验收入口与启动、诊断、检查脚本；`launchers/` — 无控制台窗口入口；`packaging/` — 打包描述与冻结入口。
- `docs/` — 索引、贡献指南、安全政策、接手报告、第三方致谢与历史审计快照，索引见 [docs/README.md](README.md)。
- 第三方来源登记见 [MANIFEST.md](../MANIFEST.md)；致谢与许可边界见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 提交规范

- 一个提交只做一件事（原子提交）；提交信息以 `feat:` / `fix:` / `docs:` / `refactor:` / `chore:` / `test:` 等前缀开头，正文写「为什么」。
- 重构与行为变更拆成两个提交；每个提交自身须通过 `.\scripts\verify.ps1`（退出码 0）。
- 先改文档再改代码（或同一提交内），见 [AGENTS.md](../AGENTS.md)。

## PR 要求

- PR 说明改动动机、影响面；本地先跑通 `.\scripts\verify.ps1`（或在 CI 结论里如实标注未跑项）。
- 持续集成在每次推送与每个 PR 的顶端提交上执行验证，不逐提交验证。
- 不引入运行期新的第三方依赖；工具链依赖进 `config/requirements-dev.txt`。
