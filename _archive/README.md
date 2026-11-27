# _archive · 归档区（2026-10-23）

> **这里的东西一律不作为结论依据。** 保留原相对路径，为了能原样搬回去。
> 完整清单（原路径 / 文件数 / 归档原因）：[`MANIFEST.tsv`](MANIFEST.tsv)

## 为什么会有这个目录

2026-10-23 仓里堆了 47 项、135 个文件的历史产物，大部分是 7-9 月的旧计划、旧简历、旧 JD。
**一个都没删**，只移到这里。删不删由你决定，现在只是让它不出现在眼前。

## 归档了什么

| 原位置 | 内容 | 为什么归档 |
|---|---|---|
| `PLAN.md` | 10 周总纲 v3.3 | 排期到 12-15，已被 10-23 日历取代 |
| `项目进度实际步骤.md` | 7-23 执行步骤 | 同上 |
| `05-Interview-Prep/冲刺日历-2026-09-02.md` | 旧日历（60K） | 已作废，被 10-23 版取代 |
| `05-Interview-Prep/冲刺日历-深审计-2026-09-03.md` | 对旧日历的审计 | 随日历作废 |
| `05-Interview-Prep/面试准备实际步骤.md` | 旧执行步骤 | 同上 |
| `05-Interview-Prep/简历_草稿.md` / `简历_最终版.md` | 旧简历 | bullet 规格（6 条 4 条空位），不可投 |
| `05-Interview-Prep/resume/archive/` | 15 个历史简历 PDF/HTML | 8 月迭代备份，约 3.5M |
| `05-Interview-Prep/resume/三版/` | 三方向版本 | 8 月产物 |
| `05-Interview-Prep/resume/甲方备案/` | 外包备案说明 | 指向 `D:\鸿讯文件`，不对外投 |
| `05-Interview-Prep/JD采集/JD-01～19` | 9 月采集的 19 份 JD | 50 天前，由 `2026-10-23-在招池.md` 取代 |
| `05-Interview-Prep/JD匹配度分析-*.md` 等 3 篇 | 9 月岗位地图 / 匹配分析 / 21 天计划 | 9 月口径 |
| `05-Interview-Prep/行业雷达/` | 周报系统 | 停在 2026-W22，无新增 |
| `tools/industry-radar/` | 行业雷达脚本 | 雷达停更即无用 |
| `05-Interview-Prep/口述稿/mock-01～05-复盘.md` | 5 份空模板 | 内容完全相同，留 `_复盘模板.md` 即可 |
| `05-Interview-Prep/IoT主线规划-填空版.md` | 9 月填空模板 | 未完成且路径已变 |
| `docs/superpowers/` | 历史 spec / plan 设计稿 | 文档真相源已声明非运行时真相 |
| `docs/今天怎么开始.md` / `docs/Cursor指令.md` | 旧排课话术 | 指向死日历 |
| `03-Observability/` | 空壳目录 | 只有 README + .gitkeep，从未使用 |
| `templates/house/` | 城中村租房数据 2.2M | 与求职无关 |
| `未命名.base` | Obsidian 空库残留 | 空文件 |

## 怎么恢复

**单个文件**（在原位置重建同名路径即可）：

```bash
# 例：恢复旧日历
mv _archive/05-Interview-Prep/冲刺日历-2026-09-02.md 05-Interview-Prep/
```

**整批回滚**（本仓有 git，最干脆）：

```bash
git log --oneline -5          # 找到重构前的提交
git checkout <commit> -- .    # 只恢复文件，不丢新文件
```

**要彻底删掉归档区**：先跑 `du -sh _archive`，确认后 `rm -rf _archive`。
⚠️ 这一步不可逆，执行前请自己确认一遍 `MANIFEST.tsv`。
