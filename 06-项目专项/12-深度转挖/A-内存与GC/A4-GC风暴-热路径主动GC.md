# A4 · GC 风暴：系统自己在热路径上调 `System.gc()`

> **形态**：重启后 MQTT 连接被拒、Vert.x 事件线程阻塞 77–91 秒、Redis 命令超时、SIP 心跳超时——看起来像「所有依赖同时挂了」。
> **真相**：依赖没挂，是**进程自己在连接处理线程里同步调 `System.gc()`**，触发连环 Full GC。
> **判据**：jstack 栈帧。这是唯一能一锤定音的证据——GC 日志只能告诉你「在 GC」，栈才能告诉你「谁让它 GC」。

---

## 1. 现场：一次「全依赖故障」的假象

重启后，日志里同时出现：

- MQTT 连接拒绝（`CONNECTION_REFUSED_SERVER_UNAVAILABLE`）
- Vert.x 事件循环阻塞告警（15:22:44 阻塞 **77–91 秒**）
- Redis 命令 60 秒超时
- SIP `await time out`
- CoAP-TCP PSK 未协商

**五个方向，五个团队。** 如果按「依赖故障」排查，会同时开出五张工单，而且全都查不出问题——因为 Redis、SIP、Pulsar 服务端都正常。

现场硬指标：

| 项 | 数值 |
|---|---|
| 主机 | 4 核 / 32GB，可用 5.8GB，已用 swap 1.46GB |
| JVM | Java 11.0.16，`-Xms8G -Xmx8G -XX:+UseG1GC` |
| 容器 | CPU 391%，内存 9.68GiB，**OOMKilled=false** |
| 热点线程 | `GC Thread#0`–`#3`，单条占 75%–94% CPU |
| 老年代 | 连续采样 93.92% → 99.97% |
| Full GC | **141 次，耗时 641.808 秒**（全部 GC 约 671.8 秒） |

**注意两件事**：容器内存 9.68GiB > `-Xmx8G`，这**不代表堆超了**——进程内存还包括元空间、直接内存、线程栈。以及 `OOMKilled=false`，所以这不是 A1 那种「容器杀的」。

---

## 2. L2 · 机制层：栈帧是唯一的铁证

```
"vert.x-eventloop-thread-7"
  at java.lang.Runtime.gc(Native Method)
  at java.lang.System.gc(System.java:1774)
  at org.jetlinks.pro.utils.SystemUtils.memoryIsOutOfWatermark(SystemUtils.java:55)
  at ...MqttServerDeviceGateway.handleConnection(MqttServerDeviceGateway.java:248)
  at reactor.core.publisher.SinkManySerialized.tryEmitNext(...)
  at reactor.core.publisher.InternalManySink.emitNext(...)
  at ...VertxMqttServer.emitNext(VertxMqttServer.java:87)
  at ...VertxMqttServer.handleConnection(VertxMqttServer.java:103)
```

这条栈要**从下往上读**：

1. `VertxMqttServer.handleConnection` 收到新连接；
2. 通过 Sink `emitNext` 分发给设备网关（**Sink 不保证切线程，下游可能仍跑在 Vert.x 事件线程上**）；
3. `MqttServerDeviceGateway.handleConnection` 做内存保护检查；
4. `SystemUtils.memoryIsOutOfWatermark()` 判断「剩余堆低于阈值且持续超时」；
5. **然后它调了 `System.gc()`** —— 在事件线程上，同步。

**这是最致命的一行**：`System.gc()` 是同步的，会让**当前线程**等待一次 Full GC 完成。而这个线程是 Vert.x 事件线程，它负责着成千上万条连接的 IO 事件。

原始逻辑：

```java
// 修复前
if (System.currentTimeMillis() - outTimes > memoryWatermarkDuration) {
    System.gc();       // ← 没有任何冷却、没有限频
    return true;       // 返回 true 后，网关拒绝本次连接
}
```

默认参数：剩余堆阈值 **10%**，持续时间 **5 秒**。

**高水位持续时，第 4 步没有冷却或限频**——每一批新连接进来都会再触发一次 `System.gc()`。这就是「风暴」的来源：不是 GC 自己变频繁，是**有人在不停地叫它**。

---

## 3. L3 · 放大链：一个 `System.gc()` 如何变成全站雪崩

```
堆高水位
  → MQTT 连接线程主动 GC、Full GC 长暂停（本次 141 次共 641.8 秒，平均单次约 4.5 秒）
  → 连接分发不能及时完成
  → 其他事件线程并发重试（FAIL_NON_SERIALIZED）
  → 网络处理延迟、连接拒绝、请求积压、设备重试
  → 更多对象分配与日志
  → 进一步加重内存压力
  → 回到第一步（正反馈）
```

**第二级放大器在 Reactor 的重试策略里**：

```java
Reactors.emitFailureHandler()   // 对 FAIL_NON_SERIALIZED 没有重试次数或时限
```

`FAIL_NON_SERIALIZED` 是 Reactor Sink 在并发发射时抛的错。默认处理器会**无限重试**——一个线程在 GC 时，其他并发发送线程就一直重试，**CPU 被重试吃掉，GC 线程抢不到 CPU，GC 更慢**。

这就是「GC 风暴」的完整结构：**主动 GC 制造停顿 → 停顿制造重试 → 重试抢 CPU → GC 更慢**。

---

## 4. 修复：只删一行，但要说清「为什么不加别的」

```java
// 修复后
if (System.currentTimeMillis() - outTimes > memoryWatermarkDuration) {
    // 仅返回内存保护状态，避免在连接等调用线程中主动触发 GC。
    return true;
}
```

**保留的行为**（兼容性）：方法签名、阈值配置（含旧键 `memory.waterline`）、持续时间默认 5 秒、高水位未达时长返回 `false`、达到时长返回 `true` 并拒绝连接——**全部不变**。

**改变的只有一件事**：不再在调用线程里同步触发 GC。GC 交回 JVM 管理。

### 为什么不是「加冷却 / 改成异步 GC / 加线程池」？

现场选择的是**兼容性优先的最小修复**，理由是：

| 备选方案 | 为什么没选 |
|---|---|
| 加冷却时间（如 60s 内只 GC 一次） | 仍然是「应用主动决定何时 GC」，违背 JVM 的职责边界；且冷却窗口内内存保护形同虚设 |
| 改成异步 `System.gc()`（提交到线程池） | 异步 GC 一样会 STW，只是不阻塞当前线程——**停顿还在，问题还在**，反而更难定位 |
| 加线程池/队列 | 引入新组件、新配置、新故障面，而问题根因是「不该调 GC」 |
| 调 JVM 参数 | 治不了「有人在叫 GC」这件事 |

**方法论点**：`System.gc()` 在生产代码里的唯一合理场景是「离线工具/测试」，运行时热路径上调用它，等于把 JVM 的 GC 决策权抢过来，而且是在最不该停的地方停。

---

## 5. 诚实边界：这次修复解释了什么、没解释什么

这一节很重要——**专家会追问「你确定是它吗」**。

**能确定的**：严重卡顿期间确实发生了 Full GC 风暴，且确实抓到了事件线程在同步调 `System.gc()`。这条路径是「连接处理阻塞、故障扩大」的明确原因。

**不能确定的**：

- **重启后最初是哪个任务/对象把堆推到高水位**——本次没抓到；
- **不能认定是内存泄漏**——`GC.class_histogram` 只有对象数量和浅大小，包含未回收对象，看不出持有关系；
- **不能断言全部 141 次 Full GC 都由 `System.gc()` 触发**——JVM 自己也会因晋升失败/元空间等触发。

**另一个必须说清的细节**：排查结束时修复**还没部署**。15:32 容器 CPU 已回落到 51%，15:33 FGC 仍是 141 次、老年代降到 52.85%——**这说明当轮风暴是自己缓解的，不是修复的效果**。把「事后指标回落」当成「修复生效」是最常见的自欺。

---

## 6. 业内怎么做 vs 我们怎么做

| 维度 | 业内主流 | 我们 | 差异 |
|---|---|---|---|
| **GC 频繁的归因** | 看 GC 日志、调收集器参数、加堆 | **先 jstack 看有没有人主动调 GC** | 日志只说「在 GC」，栈才说「谁让它 GC」 |
| **`System.gc()`** | 认为「加了 `-XX:+DisableExplicitGC` 就安全」 | 直接**删掉热路径调用**，不依赖 JVM 参数兜底 | `DisableExplicitGC` 会让显式 GC 请求被忽略（通常不再触发 Full GC），但代码缺陷被掩盖，更难定位 |
| **内存保护** | 在业务线程里做「检查+处理」 | **检查可以，动作要交出去**：只返回状态，不执行重操作 | 保护逻辑不能自己成为故障源 |
| **重试策略** | 默认无限重试 | 识别 `FAIL_NON_SERIALIZED` 无限重试是放大器，列入待改 | 无限重试在 GC/停顿场景会形成正反馈 |
| **修复验证** | 改完看指标回落 | **区分「修复生效」与「自行缓解」**：本次明确标注未部署 | 事后指标回落常被误当修复效果 |
| **根因边界** | 一个现象一个结论 | 明确区分「已确认 / 未确认 / 不能断言」 | 对外材料最容易被抓的就是「把推断写成结论」 |

---

## 7. 可复算的证据

| 项 | 数值 | 来源 |
|---|---|---|
| Full GC 次数 / 耗时 | 141 次 / 641.808 s | GC 日志汇总 |
| 全部 GC 耗时 | ≈671.8 s | 同上 |
| 老年代 | 93.92% → 99.97% | 连续采样 |
| 事件线程阻塞 | 77–91 s | Vert.x 阻塞告警 |
| 容器 CPU | 391%，热点为 GC Thread#0–#3（75%–94%） | 现场采样 |
| 触发阈值 | 剩余堆 10%，持续 5 秒 | 配置默认值 |
| 修复动作 | 删除 1 行 `System.gc()` | 代码 diff |

---

## 8. 三句话收口

> 那次故障看起来像「Redis、SIP、MQTT 全挂了」，其实依赖都正常——是进程自己在 **Vert.x 事件线程**里同步调了 `System.gc()`。jstack 的栈帧是唯一铁证：`Runtime.gc → SystemUtils.memoryIsOutOfWatermark → MqttServerDeviceGateway.handleConnection`。
> 放大链是：主动 GC → Full GC 长暂停（平均单次约 4.5 秒）→ 事件线程阻塞 → `FAIL_NON_SERIALIZED` 无限重试抢 CPU → GC 更慢。141 次 Full GC、641 秒，老年代从 93.9% 爬到 99.97%。
> 修复只删一行：内存保护仍然返回 `true`、仍然拒绝连接，但不再主动 GC。**我们没有把它包装成「解决了内存问题」——最初谁把堆推上去，那次没查清，我们如实标了边界。**
