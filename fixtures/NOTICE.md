# 样例署名及许可

此目录的 `tables/`、`expected/` 及逐表清单使用下列两组公开数据，按 [Creative Commons 署名 4.0 国际许可协议（CC BY 4.0）](https://creativecommons.org/licenses/by/4.0/)提供。应随引用或再分发的样例保留署名、来源、许可链接和改动说明。作者及 GraphPad 均未为本项目背书。

| 来源和署名 | 对应的样例 |
| --- | --- |
| Faten Q. Ibraheem、Nidhal K. Maraie、Basma Talib Al-Sudani、Ayad M.R. Raauf，2023 年 7 月 10 日，[Time response curves by graph pad prism](https://doi.org/10.5281/zenodo.8130954)，Zenodo，[记录及文件](https://zenodo.org/records/8130954) | `c1.pzfx`、`c3.pzfx`、`c6.pzfx`、`c7.pzfx` |
| Chiara Zanato，2024 年 11 月 4 日，[Cell Viability Assay](https://doi.org/10.5281/zenodo.14034468)，Zenodo，[记录及文件](https://zenodo.org/records/14034468) | `viability.pzfx`、`viability-ic50.pzfx` |

## 所做改动

2026 年 12 月 29 日核对两条记录的开放状态、许可和原始文件完整性。保留指定版本，避免后续更新造成预期结果变化。

- 从原文件复制数据表及表序，缩短文件名，移除创建信息、信息页、图形模板、样式处理指令和变换模板，规范化 XML 排版。保留一份样例中的外层样式表容器，以测试不同的文件结构。未运行其中的样式表。
- 保留表级及单元格级内容。预期 CSV 将受支持的 Y 位置展开，合并标题中的富文本片段，增加定位、类型和处理状态。未估算、纠正或重新计算原值。
- [来源清单](sources.json)列出原作者、原始文件名、下载链接、原字节数、Zenodo 提供的 MD5 和对应测试副本的 SHA-256。原件留在本地 Git 忽略目录中，不随样例发布。

`synthetic/` 中的边界样例由本项目自行构造，不来自这两条记录。上述数据许可不替代项目代码许可。
