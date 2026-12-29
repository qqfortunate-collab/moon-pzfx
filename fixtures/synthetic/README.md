# 手工构造的格式边界用例

[edge.pzfx](edge.pzfx) 只用于测试提取器。它包含有意构造的错误，未使用真实数据或第三方项目文件。此文件单独计算，不能算作第 7 份公开样例。

预期得到 7 张表的清单、11 条 Y 位置记录、4 条表级诊断，文件退出码为 2。前两表标题相同，文档顺序与引用顺序相反，结果中均须保留。

| 表号 | 引用序号 | 状态 | 输出行数 | 检查点 |
| --- | ---: | --- | ---: | --- |
| Table1 | 2 | ok | 4 | 角色 mean、sd。保留 `5.00`，值 7 标记划除，第 2 行标准差为 missing。列名为 `A, "B"` |
| Table2 | 1 | ok | 4 | 角色 mean、sem。首行 X 标记划除，均值 0 有效，SEM 显式为空。次行 SEM 为 `0,2` 且标记划除 |
| Table3 | 3 | ok | 3 | 角色 mean、sem、n。数值原文依次为 8、0.4、6 |
| Table4 | 4 | unsupported | 0 | `UNSUPPORTED_Y_FORMAT`，不能把非约定枚举 SEM 猜成 SE |
| Table5 | 5 | invalid | 0 | `COLUMN_MISMATCH`，声明 3 子列，实际只有 2 子列 |
| Table6 | 6 | invalid | 0 | `X_CONFLICT`，普通列与高级列的 X 值不一致 |
| Table7 | 7 | invalid | 0 | `INVALID_EXCLUDED`，maybe 不是约定的布尔值 |
