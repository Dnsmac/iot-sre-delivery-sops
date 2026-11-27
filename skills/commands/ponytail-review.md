---
description: Ponytail 改动评审 — 逻辑/安全/负载/测试/性能/冗余，读关联代码，只读
---

**触发 `/ponytail-review` 时：**

1. `use_skill` 加载 `ponytail-review`（全文；不可用则 **Read** `~/.cursor/skills/ponytail-review/SKILL.md` 全文）
2. 审查范围默认：本会话改动；未指明时用 `git diff`（uncommitted + 当前分支相对 merge-base）
3. **读改动的调用方与相邻代码**，不只看 diff

**回复第一行必须是：** `[PONYTAIL REVIEW] 只读评审，报告不落盘。`

**重要性顺序：** 正确 → 安全 → 真实负载下成立 → 有测试 → 够快 → 够少（多一行就要被读、被测、被后续维护）。

**硬性：**

- **只读**，不改代码（除非用户同条写 `直接修 review 问题`）
- 每条 finding 用大白话讲清「为什么会在线上咬人」，按 **P0/P1/P2/P3** 排序
- 指出**可直接删掉/并掉**的行与文件
- 结尾 **Verdict**：`通过` / `建议修改`（列必改项）

**与兄弟命令分工（同一改动只选一套口径）：**

| 命令 | 管什么 |
|------|--------|
| **`/ponytail-review`** | 每行是否必要 + 最小改动的正确性 |
| `/code-review` | BSP/BUC 回归、hotfix readme 与配置一致性 |
| `/coder` | 五维：高并发 / 业务影响 / 性能 / YAGNI / 调用链 |

**轮次：** BUC Phase B 已 `通过` 的同一 commit → **禁止**再跑本命令；新发现走 `Review 衍生 #n+1`。
BUC 链内**默认不调用**本命令（Phase B 走 `code-review`，按需 `/coder`）。

---
审查范围（选填，默认本会话改动）：
