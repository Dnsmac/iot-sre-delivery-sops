---
description: Ponytail 模式开关 — 最小改动（lite|full|ultra|off，默认 full），会话内生效
---

**触发 `/ponytail` 时：**

1. `use_skill` 加载 `ponytail`（全文生效；不可用则 **Read** `~/.cursor/skills/ponytail/SKILL.md` 全文）
2. 命令后的参数即本次档位（无参 = `full`）：

| 参数 | 行为 |
|------|------|
| `lite` | 只做要求的；更小的替代方案一句话给出，由你选 |
| `full`（默认） | 完整 Ponytail 规则 |
| `ultra` | 额外质疑需求：没有依据的部分先反驳，再问（等同 `/cudec`） |
| `off` / `stop` / `normal mode` | 关闭，回到普通模式 |

**回复第一行必须是：** `[PONYTAIL <档位>] 最小改动。`

**优先级（从高到低，不可颠倒）：**

1. 安全、信任边界校验、防数据丢失的错误处理、可访问性、用户明确要求 → **不可砍**
2. BSP/BUC **授权红线**、**编码硬门禁 6 条**、Gate 4 文档对账 → **不可突破**
3. Ponytail → 只决定「怎么写最小」，**不决定**「能不能改」

**与其它命令：**

| 命令 | 关系 |
|------|------|
| `/cudec` | `ultra` 档固定别名，二者等价 |
| `/bsp` / `/buc` | 档位在 Gate 2～5 内生效，不改变 Phase A 授权流程 |
| `/ponytail-review` | 改动评审（只读） |
| `/ponytail-audit` / `-debt` / `-gain` / `-help` | 一次性报告类 |
| `/bs` | 头脑风暴，**明确排除** Ponytail |

**收尾：** 回复末尾一到两行 —— 跳过了什么、什么风险必须知道。

---
我的需求（选填，本次要改的东西）：
