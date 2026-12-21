# 构建 Cassotis IME - 言泉输入法

本版本面向 Apple Silicon 和 macOS 14+，使用 Free Pascal 3.2.2、Xcode 命令行工具和 Python 3.11+，不依赖 Lazarus/LCL。其他系统和架构的验证范围见 [COMPATIBILITY.md](COMPATIBILITY.md)。以下命令均在本仓库根目录执行。

## 准备依赖

安装 Xcode 命令行工具（`xcode-select --install`）、Free Pascal 3.2.2 和 Python 3.11+。将 `fpc` 和 `python3` 加入 `PATH`；编译器也可通过 `CASSOTIS_FPC_BIN=/path/to/fpc` 指定。`/path/to/...` 是示例占位路径，请替换为自己的实际位置。

```sh
./scripts/check_environment.sh
```

词库是独立的 [Cassotis Lexicon](https://github.com/shenmin/cassotis-lexicon) 项目。检出其正式发布的 `v2.12.0` 标签后，用环境变量指定位置，无需放在固定目录或本仓库旁边。构建会按 `data/lexicon-inputs.json` 核对输入：

```sh
export CASSOTIS_LEXICON_ROOT="/path/to/cassotis-lexicon"
```

该目录必须包含 `data/generated/` 下简繁词库的 30 个生成文本，以及 `wubi86_table.txt`、`shape_input_sc.txt`、`shape_input_tc.txt`、`emoji_sc.txt` 和 `emoji_tc.txt`，共 35 个文件。构建时按 `data/lexicon-inputs.json` 验证输入 SHA-256，将简繁数据导入 schema 24 数据库，五笔、字形和表情共五张码表单独复制到同一资源目录；各表记录数和数据库摘要也记录在该清单中。带候选指纹的短词提升表、通用文本词频表和对话词频表均为必需输入，不能省略；构建及组包会检查词频表非空。词库生成过程和许可见词库项目自身的文档。

一个共享 ONNX 字符模型、词表和拼音读音表已随源码提供。共享字符模型以 `char_lm.onnx.000`、`.001`、`.002`、`.003` 分片保存，构建时按顺序原子合并并验证 SHA-256；合并文件不提交到 Git，安装应用仅携带合并模型。`data/runtime-assets.sha256` 记录模型和数据库 schema 的校验值。首次构建会下载官方 ONNX Runtime 1.20.1 arm64 发行包，核对固定 SHA-256 后解压。GitHub 下载失败时，改用微软官方 NuGet 包中逐字节相同的原生库，同时核对压缩包及库文件的固定 SHA-256；校验不符会停止构建。这里只提取原生库，不需要安装 .NET。已安装的输入法无需编译器、Python、联网推理或另外下载模型。

繁体字形映射已作为源码表提供，正常构建不需要生成或下载。`tools/build_traditional_chars.py` 可从固定的 OpenCC 上游输入重新生成映射；来源与许可证见 [NOTICE.md](NOTICE.md)。应用同时携带 OpenCC 的 Apache-2.0 许可证。

## 构建

```sh
./rebuild_all.sh        # 清理 build/ 并完整重建
./build_all.sh          # 增量构建
./build_all.sh --force  # 重新编译 Pascal 单元
./clean_all.sh          # 清理构建产物
```

构建依次生成原生推理桥接库、FPC 引擎、简繁数据库、AppKit 前端和图形安装器，不依赖测试工具或语料。

构建脚本保留与 Delphi Win64 一致的浮点精度，使用 `-CF64`，并在编译参数改变时重新生成 Pascal 单元。引擎也包含 FPC 3.2.2 ARM64 最小整数比较问题的等价写法修正；请保留这些适配，避免有效候选被误判为缺失。

| 输出 | 用途 |
| --- | --- |
| `build/arm64/Cassotis.app` | 输入法应用，包含引擎、运行库、模型与词库 |
| `build/arm64/言泉输入法安装器.app` | 图形安装器；打包时加入安装负载 |
| `build/arm64/bin/` | 引擎、词库导入器、输入源管理工具及推理运行库 |
| `build/dictionaries/` | 简繁 SQLite 数据库及导入记录 |
| `build/arm64/units/`、`logs/`、`symbols/` | 编译中间文件、日志与调试符号 |

`VERSION` 控制显示版本，`BUILD_NUMBER` 控制应用和安装器的 `CFBundleVersion`。修改后需重新构建；打包器会拒绝版本或构建号不匹配的旧应用。

## 从源码安装

```sh
./install.sh
./uninstall.sh
```

以当前桌面用户运行，不要使用 `sudo`。安装后在“系统设置 → 键盘 → 文字输入 → 编辑 → + → 中文（简体）”中添加言泉输入法，再从菜单栏选用。应用安装到 macOS 的当前用户输入法目录 `~/Library/Input Methods/`；升级和卸载保留用户数据。数据与日志位置见 [CONFIGURATION.md](CONFIGURATION.md)。

## 打包与签名

```sh
./scripts/package.sh
```

输出位于 `dist/`，包括带图形安装器的 DMG、命令行安装 ZIP 和各自的 SHA-256。默认 `-local` 包使用临时签名。

DMG 图形安装器在文件安装成功后请求系统启用输入法，按需显示 macOS 的授权确认。确认启用后可直接从输入菜单选用；未成功时提供“重试启用”和键盘设置入口。命令行安装保留上述手动添加步骤。

Developer ID 签名的 DMG 固定命名为 `cassotis-ime-macos-<版本号>-arm64-installer-signed.dmg`，例如 `cassotis-ime-macos-2.12.0-arm64-installer-signed.dmg`。后续版本只替换版本号；完成公证后也保持此名称。未指定签名身份的本机构建使用 `-installer-local.dmg` 后缀。

DMG 附带普通与 Retina 分辨率的背景，自动保存安装器与说明文件的位置。打包步骤需要已登录的 macOS 桌面，由系统 Finder 设置镜像外观；如系统首次询问终端是否可以控制 Finder，请允许。背景已随源码提供，不需要下载字体或访问官网。临时镜像在完成或失败后自动清理；若系统仍占用挂载卷，脚本会保留并显示其位置。

拥有 Developer ID 证书时，可以使用自己的身份和钥匙串公证配置：

```sh
./scripts/package.sh --identity 'Developer ID Application: YOUR NAME (TEAMID)' --notary-profile YOUR_PROFILE
```

指定 Developer ID 身份时，打包器默认要求同时提供 `--notary-profile`，并在打包前验证公证凭据。流程依次对输入法、安装器和最终 DMG 提交 Apple 公证，每一层确认通过后装订并验证自身票据。输入法和安装器还须通过系统分发检查，最终磁盘镜像须通过 Gatekeeper 检查。仅供开发排查的签名包可显式添加 `--allow-unnotarized`，此选项不适用于正式发布。`-signed.dmg` 文件名本身不能证明已公证。证书、私钥和钥匙串配置由构建者自行管理。打包器使用暂存副本，不修改已安装应用。

评分方法、测试环境和汇总结果见 [BENCHMARK.md](BENCHMARK.md)。测试程序、桌面自动化、基准工具、语料和逐例诊断不随源码分发。

应用组装时会校验模型清单，只保留运行参数、模型校验值和来源信息。模型清单不包含训练路径或逐例评估记录。
