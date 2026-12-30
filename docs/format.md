# 首版数据结构和错误处理

适用对象为旧版 PZFX 中的数值 XY 表、单列观测型 OneWay 表和并排重复测量型 TwoWay 表。命令行 `--xy-only` 与库参数 `xy_only=true` 均可保留原有的 XY 范围。本文约定预期行为，方便不同实现用相同输入独立核对。

## 1. 定位文件与数据表

1. 读取 UTF-8 XML，允许文件头 BOM。不执行样式表，不加载外部资源，拒绝 DTD。文件识别分两种情况。
   - 有命名空间时，识别 `http://graphpad.com/prism/Prism.htm` 中的 `GraphPadPrismFile` 根节点或 XSLT 1.0 `xsl:stylesheet` 直接包裹的唯一同名节点。按 URI 匹配，不依赖前缀。
   - 对于 [R pzfx 0.3.1 样例](https://github.com/cran/pzfx/blob/0.3.1/inst/extdata/exponential_decay.pzfx) 这样的无命名空间文件，文档根必须直接是 `GraphPadPrismFile`，且带有 `PrismXMLVersion="5.00"`。只匹配无命名空间的数据节点。拒绝未知命名空间、没有版本标记或被其他元素包裹的无命名空间文档。
2. 只枚举该节点的直接子元素 `Table` 和 `HugeTable`。后者也必须出现在结果中，但首版不提取。忽略信息页、样式模板和图形数据中的同名标签。
3. 以文件名与从 1 开始的文档序号 `table_no` 定位一张表。保留原始 `ID` 和 `TableSequence/Ref` 中的位置 `sequence_no`。不可按标题合并表，也不可按 ID 排序。缺少引用顺序时记录空值。遇到重复 ID、重复引用或悬空引用，提示引用不可靠，受影响的引用序号置空，仍可根据文档顺序逐张定位。
4. 支持 `TableType=XY`、`XFormat=numbers`、单列 X。先看 `XColumn`。若同时存在 `XAdvancedColumn`，比较两列的值、空位和排除状态。数据等同则仅输出一个 X，冲突需报错。没有普通 X 时只接受结构相同的单数值子列。没有 X、复合 X 和日期 X 不纳入首版。

旧文件有时只写出行名栏的显示宽度，或保留一个没有内容的 X 栏。单独存在的空占位栏（无标题、无子列、未声明非零子列数）视为缺省。若另一种 X 栏有数据，保留其标题和数值。缺少两种 X 栏、重复声明同一种 X 栏或两列存在冲突时仍报告问题。

### 没有数值 X 的表

OneWay 原始值沿行排列，每个系列只有 1 个子列。仅接受 `XFormat="none"`、无有效 X 列且未声明 `YFormat` 和 `Replicates` 的单子列结构，参考 [GraphPad 数据布局说明](https://www.graphpad.com/guides/prism/latest/user-guide/stacked_vs__side-by-side_repli.htm) 和 [R pzfx 的写入器](https://rdrr.io/cran/pzfx/src/R/write_pzfx.R)。每条观测保留原 `row`、`row_title` 和 `series_no`，`sub_no` 为 1，`role` 为 `value`。不推断不同列同行之间一定配对。

TwoWay 的重复观测并排存放。仅接受 `XFormat="none"`、无有效 X 列、`YFormat="replicates"` 的结构。把原始行名保存在 `row_title` 中，`series_no` 与 `series_title` 表示所在的组，`sub_no` 区分同一组内的观测，`role` 为 `replicate`。单个子列仍按重复测量保留。显式空值和短列尾部缺项保留不同状态。若声明了 `Replicates`，必须与实际子列数一致。没有 Y 类型标记或属于汇总格式的 TwoWay 表报告 `UNSUPPORTED_Y_FORMAT`。

无 X 的表使用 `x_raw=""`、`x_state="missing"`、`x_excluded=false`，不把行号或行名当成 X。离线预览省略 X 栏，筛选异常时不计本来就没有的 X。带有非空 `ExtTableType` 的扩展表单独报告不支持，避免把 Nested 等表型混为常规数据。

## 2. 识别 XY 的数据含义

直接读取表的 `YFormat`。文件中标记为 `SE` 或 `SEN` 的误差列，导出角色为 `sem`，即均值标准误。不得从列数或者标题猜测角色。

| YFormat | 每个 Y 列的子列数 | 由左至右的角色 |
| --- | --- | --- |
| `replicates` | 正整数，可为 1 | 每个子列为 `replicate`，用 `sub_no` 区分测量序号 |
| `SD` | 2 | `mean`、`sd` |
| `SE` | 2 | `mean`、`sem` |
| `SDN` | 3 | `mean`、`sd`、`n` |
| `SEN` | 3 | `mean`、`sem`、`n` |

同一张表的各 `YColumn` 需有相同的子列数。以直接 `Subcolumn` 的实际个数核对角色和显式声明的 `Subcolumns`。重复测量再核对存在的 `Replicates`。声明和结构不符时整张表报错，避免角色错移。没有声明时按实际结构及已知角色核对。汇总表的 `n` 只表示源文件给出的样本量，不参与还原计算。

### 位置和文本

重复次数和子列数按正整数比较，允许前导零、正号及首尾 XML 空白。划除标记也接受首尾 XML 空白。上述规则仅用于读取对应属性，单元格原文中的空格和小数符号保持不变。

- 对表、X、Y 和子列，取各自直接的 `Title`，按原序拼接其中所有文本片段，包含嵌入的粗体、上下标和对齐标签。保留标题中的空格和符号。无标题则留空，用序号区分同名列和无名列。
- Prism 命名空间内的 `<BR/>` 和 `<br/>` 各保留为一个换行符（LF）。CSV 会给含换行的字段整体加引号，记录之间仍用 CRLF 分隔。
- 行名取自 `RowTitlesColumn/Subcolumn/d`。子列优先保留直接标题。只有重复测量列可从 `SubColumnTitles/Subcolumn` 补全标题。共享标题（OwnSet=0）取第一个 `d`，独立标题（OwnSet=1）按 Y 列序号取对应 `d`。存在多个候选且归属不明确时，保留原始数值及已有标题，对需要补全的标题留空并报告 `SUBTITLE_WARNING`。汇总列始终按统计角色解读，不套用重复测量的标题。
- 一个 `Subcolumn` 中只对直接的 `d` 顺序编号。表行数为 X、行名及各 Y 子列的最大长度。短列仅在尾部补位置，不能因中间空值而前移。输出顺序为文档表序、表内行号、Y 列号、子列号，均从 1 开始。
- 非空值保留 XML 解码后的原文，如 `0,298`、`1.20`。不自动替换小数点、不按区域设置猜千位符、不转浮点数。CSV 中带逗号的值必须整体引用。
- `state` 分为 `value`（有文本）、`empty`（存在空白或空的 `d`）、`missing`（尾部没有写入该位置）。空白文本按原文保留，未写入的位置 `raw` 为空串。不得擅自补零。
- `d@Excluded` 与 `state` 独立。`1`、`true` 为真，`0`、`false`、未提供为假。划除值照常保留。不能因为出现该属性就判断为真。短列补出的位置排除状态为假。

## 3. 输出

每个输入文件产生一份表清单与一组按坐标展开的 Y 数据。CSV 使用 UTF-8、逗号分隔、首行字段名和 CRLF 行尾。字段含逗号、换行或双引号时加双引号，内部双引号写两次。JSON 顶层对象含 `tables`、`cells`、`diagnostics` 三个数组。前两个数组的对象字段与下面的 CSV 一致。JSON 的编号和计数为整数，布尔值为布尔型，数字原文和标题为字符串，缺失的可选计数或编号为 null，对应 CSV 空字段。

| 记录 | 字段及约定 |
| --- | --- |
| [tables.csv](../fixtures/expected/tables.csv) | 每表一行。`file` 为输入文件名，`table_no`、`table_id`、`sequence_no` 记录两种顺序和原 ID。`table_title`、`table_type`、`x_format`、`x_title`、`y_format` 记录表头 |
| 表的形状 | `rows`、`series`、`width` 表示数据行数、Y 列数、每列子列数。`roles` 按顺序用竖线分隔。对无法识别的形状，未知项留空 |
| 表的结果 | `status` 为 `ok`、`unsupported` 或 `invalid`。`code` 是首个阻止导出的原因，成功时为空。`output_rows` 是输出 Y 位置数，成功时等于行数 × Y 列数 × 子列数。跳过的表为 0，`empty_y` 和 `excluded_y` 留空。成功表的前者计入 empty 和 missing，后者统计划除位置 |
| [cells.csv](../fixtures/expected/cells.csv) | 每个可读 Y 位置一行，保留 `file`、`table_no`、`table_id`。`row`、`row_title`、`x_raw`、`x_state`、`x_excluded` 描述对应行。X 值不单独计入输出行数 |
| Y 位置 | `series_no`、`series_title`、`sub_no`、`sub_title` 记录原列位置和文本。`role`、`raw`、`state`、`excluded` 记录含义、原值、空位类型和划除标记 |
| 诊断 | 每项给出 `file`、`code`、`message` 和可定位的 `table_no`、`table_id`、`series_no`、`sub_no`、`row`。命令行在标准错误中报告，不混入输出数据。错误消息应给出观察到的值和预期条件 |

## 4. 错误和退出状态

| 退出码 | 条件 | 处理 |
| --- | --- | --- |
| 0 | 全部表可导出，可能有 `SEQUENCE_WARNING` 或 `SUBTITLE_WARNING` | 保留所有输出和警告 |
| 1 | `INPUT_IO`、`OUTPUT_IO`、`INVALID_XML`、`UNSUPPORTED_FILE`、`NO_TABLES` | 文件级失败，不报告成功。不得改写源文件或把旧输出当作新结果 |
| 2 | `UNSUPPORTED_TABLE_TYPE`、`UNSUPPORTED_X_FORMAT`、`UNSUPPORTED_Y_FORMAT` | 记录为 unsupported，保留表清单并继续其余表。即使所有表都不支持，也报告 2 |
| 2 | `COLUMN_MISMATCH`、`X_CONFLICT`、`INVALID_EXCLUDED`、`NO_DATA` | 记录为 invalid，整表不导出数值，其余表继续。该表的半成品不能出现在结果里 |

文件级失败优先于表级问题。按表类型、X 格式、Y 格式、列结构、值状态依次检查，未知格式不得冒充无数据。所有错误均需给出明确原因。

## 资料

- [GraphPad 旧版文件说明](https://www.graphpad.com/guides/prism/latest/user-guide/pzf_vs__pzfx_file_format.htm)与 [FAQ 1638 的官方 XML 规范和样式表](https://www.graphpad.com/support/faq/prism-xml-style-sheet-and-schema-that-define-the-pzfx-format/)用于核对文件结构及枚举。
- [R pzfx 的列读取](https://github.com/cran/pzfx/blob/0.3.1/R/read_col.R)和[排除值处理](https://github.com/cran/pzfx/blob/0.3.1/R/read_subcol.R)可供交叉验证。对照时须明确保留或排除策略，不能把默认丢弃划除值的结果当作原文件。
