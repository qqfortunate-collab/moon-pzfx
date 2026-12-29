# 逐表验收清单

以下为预期结果。共 6 份来自公开记录的表格样例，17 张表中应导出 15 张，逐张说明跳过的 2 张。展开后共有 **717 个 Y 位置，其中 710 个有值、7 个为空**。这里的计数描述表格结构，不代表样本量。

[来源及许可](NOTICE.md) · [文件校验信息](sources.json) · [完整表级预期](expected/tables.csv) · [完整逐格预期](expected/cells.csv)

形状按“表内行数 × Y 列数 × 每列子列数”列示。序号按各自文件的文档顺序从 1 开始。文件相同、标题相同或 ID 相同都不能作为独立的跨文件主键。

| 文件 | 序号和 ID | 原标题 | 形状 | 预期处理 | 输出行 | Y 空位 |
| --- | --- | --- | --- | --- | ---: | ---: |
| [c1](tables/c1.pzfx) | 1 · Table0 | Data 1 | 3 × 11 × 3 | 均值、SD、N | 99 | 0 |
| [c3](tables/c3.pzfx) | 1 · Table0 | Data 1 | 3 × 11 × 3 | 均值、SD、N | 99 | 0 |
| [c6](tables/c6.pzfx) | 1 · Table0 | Data 1 | 3 × 11 × 3 | 均值、SD、N | 99 | 0 |
| [c7](tables/c7.pzfx) | 1 · Table0 | Data 1 | 3 × 11 × 3 | 均值、SD、N | 99 | 0 |
| [viability](tables/viability.pzfx) | 1 · Table40 | Calibration Curve | 7 × 1 × 3 | 3 次重复 | 21 | 0 |
| viability | 2 · Table38 | Cell Viability 24H | 5 × 2 × 3 | 3 次重复，保留行名 | 30 | 0 |
| viability | 3 · Table39 | Cell Viability 48H | 5 × 2 × 3 | 3 次重复，保留行名 | 30 | 0 |
| viability | 4 · Table43 | Viability Assay 4000 | 3 × 5 × 3 | 3 次重复 | 45 | 0 |
| viability | 5 · Table44 | Viability Assay 8000 | 3 × 5 × 3 | 3 次重复 | 45 | 0 |
| viability | 6 · Table53 | Viability Assay 4000 24H % Calculation P | 3 × 5 × 1 | 跳过 OneWay，保留诊断 | 0 | — |
| viability | 7 · Table54 | Viability Assay 4000 48H % Calculation P | 3 × 5 × 1 | 跳过 OneWay，保留诊断 | 0 | — |
| viability | 8 · Table59 | Viability Assay 4000 % Viability | 3 × 5 × 3 | 3 次重复，继续处理 | 45 | 0 |
| [viability-ic50](tables/viability-ic50.pzfx) | 1 · Table0 | Viab LME141 24H | 7 × 1 × 3 | 3 次重复 | 21 | 0 |
| viability-ic50 | 2 · Table1 | Viab LME141 48H | 7 × 1 × 3 | 3 次重复 | 21 | 0 |
| viability-ic50 | 3 · Table2 | Viab LME141 72H | 7 × 1 × 3 | 3 次重复 | 21 | 1 |
| viability-ic50 | 4 · Table28 | IC50 Viability Abs 24H | 6 × 2 × 2 | 2 次重复，第 2 组保留整条空子列 | 24 | 6 |
| viability-ic50 | 5 · Table33 | IC50 Viability % 24H | 6 × 1 × 3 | 3 次重复 | 18 | 0 |

## 验证要点

1. 四份 c 系列文件的表头相同，结果分开保留。各有 33 个均值、33 个标准差和 33 个样本量，不能并成 99 次重复测量。带粗体样式的标题提取后保留空格与 `µ`。
2. `viability.pzfx` 外层为样式表容器。必须找到内部数据，表序从 Table40 开始，不能按数字排序。总计 216 行。Table53、Table54 分别报告 `UNSUPPORTED_TABLE_TYPE`，文件退出码为 2。其余 5 份文件的期望退出码为 0。
3. `viability-ic50.pzfx` 总计 105 行。Table2 的空位是第 7 行、第 1 个 Y 列、第 3 子列。Table28 的 6 个空位在第 2 个 Y 列、第 2 子列。列标题为空时靠索引区分，不能把两列合并。
4. 汇总 717 个 Y 位置中，269 个原值含小数逗号。直接按逗号切分 CSV 会得到错列。请使用遵循双引号规则的读取器比对原文。全部公开样例的划除数为 0。
5. 相同 X 在普通列和高级列中各出现一次，导出只保留一份。逐行对照 `expected/cells.csv` 的表号、行号、Y 列号、子列号、角色、原文及状态。

公开样例未覆盖的情形单独见[手工构造的边界用例](synthetic/README.md)，不并入上述计数。预期文件是开发前的核对依据，MoonBit 实现完成后仍需独立对照。
