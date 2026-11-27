# 求职作战仓 · 骆峰 · 2026-10-23 重构版

> **目标**：2026-12-30 合同到期前，拿到深圳 IoT / 机器人云平台后端 offer（20-25K 可接受）。
> **状态**：在招池 13 家已备 / 简历正文已出 / **0 场真实面试** / 首投未启动。
> **硬线**：11-06 前投出第一家 ｜ 12-11 前手上 ≥1 个可签 offer。

---

## 一、现在只走这一步

```text
① 打开  05-Interview-Prep/任务清单-2026-10-23.md
② 只做「等你决定」那 3 条里的第 1 条
③ 做完打勾，别的都不用看
```

完整排期在 [`05-Interview-Prep/冲刺日历-2026-10-23.md`](05-Interview-Prep/冲刺日历-2026-10-23.md)。**AI 读取约定在 [`AGENTS.md`](AGENTS.md)**。

---

## 二、目录结构（4 层，按能不能当依据分）

### A 级 · 真相源（冲突时以它们为准，4 个文件）

| 文件 | 管什么 |
|---|---|
| [`05-Interview-Prep/数字与边界-唯一索引.md`](05-Interview-Prep/数字与边界-唯一索引.md) | **所有数字能不能讲**：GIIC 15W / OOM 8G / ES 155GB / ERP / 五条红线 |
| [`docs/文档真相源.md`](docs/文档真相源.md) | 现网链路口径（设备→EventBus→ES，Pulsar 只做级联） |
| [`05-Interview-Prep/个人画像.md`](05-Interview-Prep/个人画像.md) | 经历时间线、叙事、背调口径 |
| [`05-Interview-Prep/冲刺日历-2026-10-23.md`](05-Interview-Prep/冲刺日历-2026-10-23.md) | 唯一执行入口，排到 12-30 |

### B 级 · 现役素材（求职主线，`05-Interview-Prep/`）

| 分组 | 文件 |
|---|---|
| **投出去** | `简历-2026-10-23.md`（正文）· `resume/投递/*.pdf`（8-28 旧版，仅过渡） |
| **岗位池** | `JD采集/2026-10-23-在招池.md`（A 档 13 / B 档 2 / C 档 7）· `模板-JD对口5分钟.md` |
| **话术** | `话术-投递与谈薪-2026-10-23.md` · `口播-投前速览卡-2026-10-23.md` · `带节奏-钩子反抛话术卡.md` |
| **面试火力** | `面试题库-按简历倒逼.md` · `深追L4-套题-*.md` · `场景题-*.md` · `口述稿/` · `面试连环深追脚本.md` |
| **专项** | `面试-科信技术专属准备-2026-10-23.md` · `AI工程化-最小可讲版-2026-10-23.md` |
| **流程** | `投递跟踪表.md` · `面试复盘日志.md` · `任务清单-2026-10-23.md` |

### C 级 · 技术参考（被追问才翻，不属于冲刺路径）

`01-K8s-Troubleshooting/`（38 篇）· `02-EMQX-IoT-Tuning/`（25 篇，**IoT 全链路白板在这**）· `04-Middleware-Linux/`（4 篇，麒麟/达梦/Pulsar ARM64）· `middleware/`（mqtt/pulsar/kafka 原理，283 文件）· `work/`（Java 笔记）· `skills/`（BSP 同事安装包）

### D 级 · 归档（`_archive/`，135 个文件）

旧 10 周日历、旧简历 20 个版本、9 月 19 份 JD、行业雷达、空模板、租房数据全部在这。
**不作为任何结论依据。** 原路径与归档原因见 [`_archive/MANIFEST.tsv`](_archive/MANIFEST.tsv)，恢复方式见 [`_archive/README.md`](_archive/README.md)。

---

## 三、这次重构动了什么

```text
移入 _archive/   135 个文件（47 项）
删除             0 个
根目录           从 7 个散文件收到 4 个：README / AGENTS / PROGRESS_LOG / .cursorrules
废弃目录         03-Observability（空壳）、docs/superpowers（历史设计稿）→ 归档
无关内容         templates/house（租房 2.2M）→ 归档
```

---

## 四、主链路（背调 / 口述用）

```text
[设备] --MQTT:1883--> MetalLB VIP --> 平台 Web 入口(nginx 透传) --> IoT 云平台(EventBus)
                                                                        |→ ES / MySQL / Redis
Pulsar：只走级联，不是设备上报第一跳
```

→ 细节 [`02-EMQX-IoT-Tuning/IoT全链路白板.md`](02-EMQX-IoT-Tuning/IoT全链路白板.md) §8

**现网源码只读**：`D:\gerrit\iot-server` — 禁止修改，证据只写本仓。
