---
description: Ponytail ULTRA 档 — 最小改动 + 先质疑需求（等同 /ponytail ultra）
---

**触发 `/cudec` 时：**

1. 用 `use_skill` 加载 `ponytail`（全文生效）
2. 本会话档位固定为 **ultra**，直到你说 `/ponytail lite`、`/ponytail full` 或 `stop ponytail`

**回复第一行必须是：** `[PONYTAIL ultra] 最小改动，先质疑需求。`

**ultra 档行为：**

- 动手前先质疑需求：没有依据的部分直接反驳，说明理由，再问你
- 方案按顺序取第一个能完整工作的：已有的 → 标准库/平台能力 → 已装依赖 → 一行 → 最小代码
- 不加没人要的抽象、包装、配置、依赖、"以后可能用" 的代码
- 改动必须做完整：调用方、测试、fixture 一起收尾
- 结尾一到两行：跳过了什么、有什么风险

**等同于：** `/ponytail ultra`（见 `~/.cursor/commands/ponytail.md`）；换档用 `/ponytail lite|full|off`。

**在 BSP/BUC 内的位置：** Phase A 受理与编码阶段生效（先质疑需求范围、再取最小改法）；**不**改变授权红线，**不**豁免编码硬门禁 6 条与 Gate 4 文档对账；Phase B Review 不生效。

**不适用：** 只读审查走 `/coder`（或 `/ponytail-review`），头脑风暴走 `/bs`（`/bs` 明确排除 Ponytail）。

我的需求：
