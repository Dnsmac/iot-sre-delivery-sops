---
description: Ponytail 速查卡 — 档位、命令、与 BSP/BUC 的关系，一次性显示
---

**触发 `/ponytail-help` 时：**

1. `use_skill` 加载 `ponytail-help`（全文；不可用则 **Read** `~/.cursor/skills/ponytail-help/SKILL.md` 全文）
2. 按卡片输出，不执行其它动作

**回复第一行必须是：** `[PONYTAIL HELP] 速查。`

**档位：**

| 档位 | 行为 |
|------|------|
| `lite` | 只做要求的；更小方案一句话给出 |
| `full`（默认） | 完整 Ponytail 规则 |
| `ultra` | 额外质疑需求（= `/cudec`） |
| 关闭 | `stop ponytail` / `normal mode` / `/ponytail off` |

**命令：**

| 命令 | 作用 |
|------|------|
| `/ponytail [档位]` | 开关 + 换档，会话内生效 |
| `/cudec` | 固定 `ultra` 别名 |
| `/ponytail-review` | 一次改动的只读评审 |
| `/ponytail-audit` | 全仓只读审计（一次性） |
| `/ponytail-debt` | `shortcut:` 技术债台账 |
| `/ponytail-gain` | 基准收益数字 |
| `/ponytail-help` | 本卡片 |

**与流程命令的关系：**

- `/bsp` / `/buc`：Ponytail 在 Gate 2～5 内生效，**不改变**授权红线与编码硬门禁 6 条
- `/code-review` / `/coder`：BUC Phase B 用这两套口径；`/ponytail-review` 独立使用，BUC 链内默认不调
- `/bs`：头脑风暴，排除 Ponytail

---
（无需输入）
