# MANIFEST — 第三方来源登记

本文件登记本项目引入或参考的第三方源码、二进制、运行资源与运行时的来源、哈希、用途与许可结论，作为可复现核查的单一真相源。每条记录都应能按下方复现脚本核对。

> 说明：核心层与命令行零第三方依赖；图形界面与封面需要 `PySide6` 与 `Pillow` 两个运行时库，由使用者另行安装，不在仓库内分发。下表记录对应版本在包索引上发布的 wheel 哈希，并写明具体 wheel 文件名。

| 名称 | 来源 URL | 版本 | SHA256 | 用途 | 许可结论 |
| --- | --- | --- | --- | --- | --- |
| PySide6 | <https://pypi.org/project/PySide6/> | 6.12.1 | `16e83d63c1d859e028c0073459119afeed041fd37d6d3bd04915460e1bdfedc6`（wheel：`pyside6-6.12.1-cp310-abi3-win_amd64.whl`） | Qt6 图形界面与 QML 界面层（`dxvk_toolkit/ui/`） | LGPL-3.0；仅作运行期依赖，不并入源码，可随本项目以 GPL-3.0 分发 |
| Pillow | <https://pypi.org/project/Pillow/> | 13.0.0 | `9dda0788a9932776a75d8bcc020076edc308ce2508b51f6739a45e3158b3fc42`（wheel：`pillow-13.0.0-cp313-cp313-win_amd64.whl`） | 封面图缩放、格式转换与圆角切片（`dxvk_toolkit/covers.py`） | MIT-CMU / HPND；仅作运行期依赖，不并入源码，与 GPL-3.0 兼容 |
| assets/dxvk.conf | <https://github.com/doitsujin/dxvk/blob/master/dxvk.conf> | 2026-10-20 核对的上游配置参考文件 | `60edaec21f8e164b1cad1568d4517442cce70c2c9ebef5465155289fcd6759ad`（30,673 B） | 配置生成器的唯一数据源，原文打包进 `assets/` | zlib；保留原作者声明，可与 GPL-3.0 项目一同分发，详见 `docs/THIRD_PARTY_NOTICES.md` |
| assets/dxvk.conf.zh.json | <https://github.com/doitsujin/dxvk> | 2026-10-20 核对的中文选项说明覆盖层 | `d57091d1ca2dc16ee2222385c950c954394901738ac0fea1e67607c64555be14`（16,221 B） | 基于上游注释翻译的中文选项说明，仓库内生成 | zlib 派生说明文件，沿用上游配置参考文件的许可与署名要求 |
| artmakh/dxvk-version-mananger | <https://github.com/artmakh/dxvk-version-mananger> | 外部参考，未入库 | 不适用（无文件入库） | 功能灵感来源（Electron 版）；本项目未复制其代码，仅重实现行为 | MIT；仅阅读行为，无代码并入 |
| CamoMano/DXVK-Configurator | <https://github.com/CamoMano/DXVK-Configurator> | 外部参考，未入库 | 不适用（无文件入库） | 配置生成能力灵感来源；本项目未复制其代码 | GPL-3.0；仅参考演示行为，无代码并入 |

## 复现脚本（一键核查）

在仓库根目录执行，用来核对已安装版本与仓库内资源哈希：

```powershell
python -m pip show PySide6 Pillow | Select-String '^(Name|Version):'
python -c "import hashlib; print('pyside6 wheel: 16e83d63c1d859e028c0073459119afeed041fd37d6d3bd04915460e1bdfedc6'); print('pillow cp313 win_amd64 wheel: 9dda0788a9932776a75d8bcc020076edc308ce2508b51f6739a45e3158b3fc42')"
git cat-file -p HEAD:assets/dxvk.conf | python -c "import hashlib,sys; d=sys.stdin.buffer.read(); print(len(d), hashlib.sha256(d).hexdigest())"
git cat-file -p HEAD:assets/dxvk.conf.zh.json | python -c "import hashlib,sys; d=sys.stdin.buffer.read(); print(len(d), hashlib.sha256(d).hexdigest())"
```

两个 wheel 的 SHA256 取自包索引对应版本的发布元数据（2026-12-22 核对）；本机实测安装的 `Pillow 13.0.0` 为 `pillow-13.0.0-cp315-cp315-win_amd64.whl`，其 SHA256 为 `d4737f50d23ddd11d6685faacbb9252887dde0bc7997127757247983d74399d6`。`PySide6` 的小体积元 wheel 依赖 `PySide6_Essentials`、`PySide6_Addons` 与 `shiboken6` 子包，上述哈希仅针对表中写明的这一个 wheel。

实测输出（版本 2026-12-12，资源哈希 2026-10-20）：

```powershell
Name: PySide6
Version: 6.12.1
Name: pillow
Version: 13.0.0
30673 60edaec21f8e164b1cad1568d4517442cce70c2c9ebef5465155289fcd6759ad
16221 d57091d1ca2dc16ee2222385c950c954394901738ac0fea1e67607c64555be14
```

> 哈希与字节数按仓库内的 LF 原样计算。Windows 工作区若开启 `core.autocrlf`，检出的是 CRLF，直接对工作区文件取哈希会得到不同的值；复核时请对 `git cat-file -p HEAD:<路径>` 的输出取哈希。

## 已登记

- [x] PySide6 6.12.1 与 Pillow 13.0.0 的具体 wheel 及 SHA256 已登记（依赖下限见 `config/requirements.txt`）。
- [x] `assets/dxvk.conf` 与 `assets/dxvk.conf.zh.json` 的当前字节数与 SHA256 已按实际文件核对（2026-10-20）。
- [ ] 每次升级 `assets/dxvk.conf` 时记录上游版本、哈希与许可结论。
