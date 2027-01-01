# moon-pzfx

Export legacy GraphPad Prism XY, OneWay and TwoWay tables to CSV and JSON with MoonBit. Preserve raw values, exclusions and column roles, and report skipped tables.

在 [GitHub 源码](https://github.com/qqfortunate-collab/moon-pzfx)根目录用 MoonBit 和 Node.js 24 运行一个完整示例，无需安装 GraphPad Prism。要在自己的程序里读取数据表，请看[作为库使用](#作为库使用)。

```shell
moon run cmd/main --target js -- fixtures/tables/viability.pzfx --out out/first
```

预期读取 8 张表、246 个 Y 位置，退出码 0。打开 `out/first/tables.csv` 查看表清单，`cells.csv` 查看原值，`report.json` 查看完整结果。再次运行请换一个输出目录。首次使用 MoonBit 时先运行 `moon update`。项目独立开发，未获 GraphPad 官方背书。

## 直接打开离线版

登录 GitHub，在 [Actions](https://github.com/qqfortunate-collab/moon-pzfx/actions/workflows/ci.yml) 选择最近一次成功的构建，在页面底部的 Artifacts 下载 `moon-pzfx-offline`，解压后双击 `moon-pzfx.html`。使用成品无需安装 MoonBit、Node.js 或 GraphPad Prism。

1. 打开后先看内置的模拟水温记录。第一张表保留每次测量，第二张表把均值、标准误和样本量分开显示。
2. 勾选“仅看空位或划除值所在行”，检查两处特殊位置。切换到“分组数据”比较 OneWay 与 TwoWay 的布局，或选“异常表格”查看跳过原因。
3. 拖入自己的 `.pzfx` 文件，按表名预览，再选择“数据 CSV”“表清单 CSV”或“完整 JSON”。筛选只影响屏幕上的行，下载结果包括全部可读表。

页面在浏览器本机运行，不向服务器传输文件。请使用支持 Web Worker 的现代浏览器。命令行和离线版共用同一个 MoonBit 库，离线版的原表布局仅用于阅读。

## 命令行快速开始

需要 [MoonBit 官方工具链](https://www.moonbitlang.com/download/) 和 [Node.js](https://nodejs.org/) 22.3 或更高版本，建议使用 Node.js 24。命令行使用 Node.js 内置文件接口，无需 npm 安装。首次构建会联网获取 [Milky2018/xml 0.6.1](https://mooncakes.io/docs/Milky2018/xml)（Apache-2.0）。数据解析和导出逻辑由 MoonBit 实现。

在含 `moon.mod` 的项目根目录打开终端。第一次安装完成后如果找不到 `moon`，请重开终端。下面的命令适用于 PowerShell 和 Bash。

```shell
moon version --all
node --version
moon update
moon check --target js --deny-warn
moon build --target js --release cmd/main --deny-warn
node _build/js/release/build/cmd/main/main.js fixtures/tables/c1.pzfx --out out/c1
```

示例应显示 1 张表、0 张跳过、99 个 Y 位置。打开 `out/c1` 里的三个文件查看结果。

| 文件 | 如何读 |
| --- | --- |
| `tables.csv` | 每张表一行，说明类型、行列数、子列含义、处理状态和错误码 |
| `cells.csv` | 每个 Y 位置一行。以文件、表序、行号、Y 列号和子列号定位。数字文本、空位和划除状态分别保存 |
| `report.json` | 同时包含 `tables`、`cells` 和 `diagnostics`，可用于脚本或其他工具 |

命令行只接收一个输入文件。路径含空格时用引号。输出目录可以新建，也可以已有，但不会覆盖同名文件。重复尝试请换一个输出目录。`--format` 支持 `csv`、`json` 或默认值 `both`。

```shell
node _build/js/release/build/cmd/main/main.js fixtures/tables/viability.pzfx --out out/partial --format json --xy-only
```

这个示例使用 `--xy-only` 重现仅导出 XY 的行为，**预期退出码是 2**。两张 OneWay 表会报告 `UNSUPPORTED_TABLE_TYPE`，其余 6 张表导出 216 个 Y 位置。默认模式也导出这两张表的 30 个位置。退出码 0 表示全部表已导出，1 表示用法、输入或写入失败，2 表示存在跳过或无效的表。请根据诊断核实跳过的内容。

如需用电子表格软件查看，建议按 UTF-8 导入 CSV，将 `x_raw` 与 `raw` 列指定为文本，避免程序自动改写精度或小数逗号。输出保留原始文本，请谨慎处理不可信文件中的公式式文本。

## 作为库使用

在自己的 MoonBit 工程根目录从 [Mooncakes](https://mooncakes.io/docs/qqfortunate-collab/moon-pzfx) 安装解析库。

```shell
moon add qqfortunate-collab/moon-pzfx@0.1.0
```

把以下导入项加入调用方的 `moon.pkg`。如果已有 `import` 块，只需加入其中的一行。

```moonbit
import {
  "qqfortunate-collab/moon-pzfx" @pzfx,
}
```

以下函数接收已读入的 UTF-8 文本，输出表清单并报告解析问题。

```moonbit
fn summarize(text : String) -> Unit {
  match @pzfx.parse(text, file="demo.pzfx") {
    Err(d) => println(d.describe())
    Ok(r) => {
      for d in r.diagnostics { println(d.describe()) }
      println(r.tables_csv())
    }
  }
}
```

成功时还可调用 `r.cells_csv()`、`r.json_text()`、`r.exit_code()`。大文件应预留足够内存。读取器把整个 XML 文档载入内存，导出也会构建完整的结果文本。

## 从源码验证

在快速开始的构建完成后运行以下命令。最后一项需要 Python 3.10 或更高版本，仅使用标准库；系统中命令名为 `python3` 时相应替换。

```shell
moon fmt --check
moon test --target js --deny-warn
moon test . --target wasm-gc --deny-warn
python tests/acceptance.py
python tests/check_package.py
```

JS 测试覆盖库、命令行参数和样例。Wasm-GC 测试仅覆盖与平台无关的库。验收脚本从含中文和空格的临时目录调用构建好的命令行，逐格核对 CSV 和 JSON，并验证格式选择、文件错误、拒绝覆盖和 7 个边界用例。仅检查测试资料可运行 `python tests/acceptance.py --fixtures-only`。

本机验证环境为 Windows x64、moon 0.1.20261218、moonc v1.0.0-rc3+59b6157b9、Node.js 24.22.1、Python 3.12.13。持续集成配置见 [ci.yml](.github/workflows/ci.yml)。

### 从源码生成离线页

在项目根目录运行以下命令，得到可独立使用的 `out/moon-pzfx.html`。页面内置三份模拟文件，构建过程只嵌入指定文件和依赖的开源声明。

```shell
moon build web --target js --release --deny-warn
node web/build.mjs
node tests/check_offline.mjs
```

最后一条命令在 Node.js 内运行成品内嵌的解析代码，对照六份公开样例、边界数据和异常输入。它不检测实际浏览器的界面渲染。

### 检查本地发行包

`python tests/check_package.py` 会在依赖已经就绪的前提下运行 `moon package --frozen`，核对归档文件和 6 份样例的校验值，再在临时工作区解压。独立的 MoonBit 消费端会导入这个解压后的包，调用 `parse`、`tables_csv`、`cells_csv` 和 `json_text`，核对标准误、划除标记和小数逗号。整个过程不登录或发布到 Mooncakes。空包或缺少源码时检查会失败。

### 使用第三方文件独立复核

另有一类旧版文件没有声明 XML 命名空间，根元素带有 `PrismXMLVersion="5.00"`。可以下载 [CRAN pzfx 0.3.1 原始样例](https://raw.githubusercontent.com/cran/pzfx/0.3.1/inst/extdata/exponential_decay.pzfx)，以原文件名保存在项目根目录，再运行以下命令。样例无需上传，Git 已忽略这类本地输入。

```shell
python tests/check_external.py exponential_decay.pzfx
```

脚本先检查原件的 SHA-256，再用 Python 标准库独立读取 XML，不依赖仓库内的预期 CSV。应核对出 13 行、2 个系列、每组 3 次重复，共 78 个位置，其中 4 个为空。所有位置都会逐项比对 CSV 和 JSON 的 16 个字段。

针对纵向记录和分组表，可在 [Zenodo 5636841](https://zenodo.org/records/5636841) 单独下载 `Tables_and_Graphs_for_Figures.pzfx`。保持原文件不变，从项目根目录运行下面的命令。外部原件不随项目打包。

```shell
python tests/check_grouped.py Tables_and_Graphs_for_Figures.pzfx
```

该原件有 29 张 OneWay 和 3 张 TwoWay 表。独立检查涵盖 743 个位置，其中 578 个有值、7 个显式为空、158 个是列尾缺项。三张 TwoWay 表分别有 1、3、5 个并排子列。

## 为什么要区分三列数

同一行里的三个数字可能是三次测量，也可能依次代表均值、标准差和样本量。仅按列数拆表会让导出的数据看起来正常，却改变了含义。读取器先检查文件中记录的列类型，再保留每个值的位置、标签和排除标记。

## 首版范围

- XY 表要求数值 X。区分重复测量、均值与标准差、均值与标准误，以及附带样本量的两种汇总格式。
- OneWay 表支持无 X、每个系列一列原始观测值的格式。各组可有不同长度，较短组尾部补上 `missing` 标记，不补零。
- TwoWay 表支持无 X 且 `YFormat="replicates"` 的并排重复测量。行名、组名和重复序号分别保存。暂不接收未验证的 TwoWay 汇总格式及 Nested 扩展表。
- 保留源表顺序、原始数字文本、行名、列标题、重复序号、空位和排除状态。CSV 与 JSON 使用一致的表号和坐标。
- 不支持的表格要列出名称、位置和原因。一个文件中其余可读表仍可导出，整次操作明确报告为部分成功。
- 不读取新版 `.prism` 或旧二进制 `.pzf`，不重建图形、分析结果、版式或项目文件。不会利用汇总值推测原始测量。

## 从样例了解预期

六份公开样例的默认导出共 17 张表、747 个 Y 位置。原有 717 个 XY 位置保持不变，[viability.pzfx](fixtures/tables/viability.pzfx) 的第 6、7 张 OneWay 表各增加 15 个位置。验收脚本另从原 XML 独立重建这 30 个位置并核对所有导出字段。

| 资料 | 内容 |
| --- | --- |
| [输入、输出和错误处理](docs/format.md) | 表的识别、字段含义、CSV 和 JSON 的对应关系、退出状态 |
| [仅 XY 模式的原始清单](fixtures/README.md) | 使用 `--xy-only` 或库参数 `xy_only=true` 时逐一重现 17 张表的旧版结果 |
| [表级预期](fixtures/expected/tables.csv) · [逐格预期](fixtures/expected/cells.csv) | 原有的 17 条表记录和 717 条 XY 位置记录，作为仅 XY 模式的固定对照 |
| [补充边界样例](fixtures/synthetic/README.md) | 公开材料未覆盖的标准误、划除值、尾部缺项、错误格式与引用顺序 |
| [样例授权与来源](fixtures/NOTICE.md) · [原始文件清单](fixtures/sources.json) | 作者、许可、改动、下载地址和校验值 |

样例仅供验证读取行为，切勿以 Prism 工程原件使用。

## 许可与署名

- 项目原创代码、文档和手工构造的边界用例采用 [MIT 许可](LICENSE)。
- 公开样例及衍生预期数据按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 提供。再分发时请保留[样例作者、来源和改动说明](fixtures/NOTICE.md)。
- XML 解析依赖 [Milky2018/xml](https://mooncakes.io/docs/Milky2018/xml)，采用 [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) 许可。分发包含该依赖的构建产物时请保留适用的许可与声明。
