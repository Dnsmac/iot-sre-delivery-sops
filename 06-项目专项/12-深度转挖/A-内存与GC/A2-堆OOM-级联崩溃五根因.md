# A2 · 真堆 OOM：两次崩溃，第一现场不一样

> **形态**：`java.lang.OutOfMemoryError: Java heap space`，服务在压测中崩了两次。
> **别人会怎么做**：去查报 OOM 的那一行代码。**而这恰恰是错的**——两次崩溃的第一现场完全不同。
> **真相**：堆满之后，**任何一次普通对象分配都可能成为最后一根稻草**。第一现场是随机的，查它等于查随机数。要找的是「谁把堆推上去」。

---

## 1. 现场：两次崩溃，两个完全不同的「第一现场」

| | 第一次（19:24:02） | 第二次（20:15:38） |
|---|---|---|
| 第一现场 | `RedisClusterManager.lambda$null$2` → `Flux.fromIterable(大集合)` | `org.apache.pulsar.common.util.Runnables`（Pulsar 完成回调） |
| 表层解读 | 「Redis 集群管理器有 bug」 | 「Pulsar 客户端有 bug」 |
| 实际含义 | 堆已满，迭代一个大集合时分配失败 | 堆已满，为已完成的 Future 创建回调 Runnable 时分配失败 |

**两次现场不同，本质相同：堆已经满了，谁先伸手谁先死。**

这就是判断的第一个要点：**堆满之后，栈顶不能替代供给链分析**。它能告诉你的只有「当时正在分配什么」，不能告诉你「为什么堆会满」。

崩溃前的 90 秒才是有信息量的：

```
19:22:09  sendMessage future 130ms          ← GC 开始有压力
19:22:46  级联上行 15s 超时                  ← 卡在等 Redis 授权查询
19:22:58  Redis 更新 10s 超时                ← GC STW 暂停
19:23:03  DB 更新 15s 超时                   ← 同上
19:24:02  OOM: Java heap space
19:24:06  MySQL TLS failure / Broken pipe   ← OOM 后连接全断
19:25:22  OOM 蔓延至全部线程，服务崩溃
```

**注意 19:22–19:24 那三行「超时」**：它们看起来是三个独立故障（Redis 慢、DB 慢），其实是**同一个原因的不同表现**——GC 停顿。这就是为什么「先查超时」会同时开出三张错误工单。

---

## 2. L2 · 机制层：OOM 是结果，供给链才是原因

压测场景：**100 台无授权设备高频上报属性**。这个场景把一条平时被掩盖的路径放大了。

完整崩溃链（逆着读，才看懂）：

```
堆接近满 → 某次普通分配触发 OOM
    ↑
PersistenceBuffer dead 队列积压 + MVStore 写缓冲占堆
    ↑
6560 个并发 slot 全被「等 Redis + 等超时」的操作占满
    ↑
每条消息都同步查一次 Redis（无负向缓存，永远 miss）
    ↑
无授权设备的每一次上报，都发起一次注定返回空的授权查询
```

### 根因 1（触发源）：`filter(isNotEmpty)` 把「没有授权」这个结果丢了

```java
// 崩溃前
return queryEnablePriorityRedis2(deviceId)
    .filter(CollectionUtils::isNotEmpty)   // ← 空列表在这里被丢弃
    .flatMap(...)
    .doOnNext(list -> cache.put(deviceId, list));  // 只有非空才写缓存
```

设备没有授权时：Redis 返回空 → `filter` 丢弃 → `Mono.empty()` → `doOnNext` 不执行 → **负向结果永远不进缓存** → 下次同一设备来：cache miss → 再查 Redis → 无限循环。

**这是一个教科书级的缓存缺陷：缓存只记住了「有」，没记住「没有」。** 而「没有」在这个系统里是常态（大量设备不参与级联），于是最热的路径恰好是最不可能命中缓存的路径。

修复要改的是**语义**，不是参数：

```java
return queryEnablePriorityRedis2(deviceId)
    .defaultIfEmpty(Collections.emptyList())     // ← 让「空」也流下去
    .doOnNext(list -> {
        if (list.isEmpty()) cache.put(deviceId, Collections.emptyList());  // 负向缓存
    })
    .filter(CollectionUtils::isNotEmpty)
    .flatMap(...);
```

配套一个语义清晰的方法：

```java
public boolean isKnownNoAuth(String deviceId) {
    List<String> cached = cache.getIfPresent(deviceId);
    // null = 没查过（不确定）；非空 = 有授权；空列表 = 确认无授权
    return cached != null && cached.isEmpty();
}
```

**`null` 与「空」的区分是这套设计的关键**：`null` 表示「未知」，必须查；空列表表示「已确认没有」，可以直接短路。很多缓存实现把这两者混成一个「无值」，负缓存就做不成。

> 顺带一个细节：为什么用 `defaultIfEmpty` 而不是 `switchIfEmpty`？因为前者是把「上游给空」补成默认值继续流，后者是「上游给空就换一条流」——我们要的是前者的语义（同一个值继续走后续 filter），后者会引入一条新链、新对象。

### 根因 2（放大器）：`parallelism × concurrency` 算出来是 6560

```java
// 崩溃前
.parallelism(Math.max(80, CPU * 2));                      // 8 核 → 80
int concurrency = Math.max(32, CPU);                      // 8 核 → 32
// 每个 send 链 prefetch = 50
// 并发上限 = 80 × (32 + 50) = 6560
```

**6560 个 slot 同时驻留堆内，每个 slot 持有**：设备上报 payload + Pulsar pending future + CompletableFuture + 整条 Reactor 链的对象。再叠加 Pulsar producer 侧 pendingMessages（每 producer 默认 1000 条 × 多个级联关系）。

根因 1 让每个 slot 的停留时间从「毫秒」变成「秒级（等 Redis + 等 15s 超时）」——**并发数没变，驻留时间涨了三个数量级，等于内存占用量涨了三个数量级。**

修复：

```java
.parallelism(props.getCascadeMessageSendParallelism())    // 默认 4
int concurrency = props.getCascadeMessageSendConcurrency(); // 默认 8
// 4 × (8 + 50) = 232，理论并发驻留量降低约 28 倍
```

**为什么改配置而不是「加个信号量」？** 因为这个并发数本来就该由「内存预算 ÷ 单 slot 成本」推出来，而不是由 CPU 核数拍出来。CPU 核数决定「算力」，不决定「内存能装多少在途请求」——这是两个维度，用一个维度拍另一个维度的参数，迟早出事。

### 根因 3（直接触发点）：订阅表只增不减

设备上下线会往 `/device/{productId}/topic/{deviceId}/online` 这类**设备级 topic** 发事件，`RedisClusterManager` 维护的订阅表随之增长，而设备级别的 topic **没有对应的移除逻辑**。

它的周期性任务会 `Flux.fromIterable(subscribedTopics)` 遍历整张表——堆压力大时，创建这个大 Flux 就成了压垮骆驼的那根稻草（第一次 OOM 的现场）。

**这条的意义不在于「RedisClusterManager 有 bug」，而在于它揭示了 OOM 的第四种来源：不是缓存，是「注册表」**——凡是「注册/订阅/监听」结构，都要问一句「谁负责注销」。

### 根因 4（独立问题）：DB 批量更新常态超时

```
PersistenceBuffer：最多 300 条 / 35ms 窗口
  → updateHeartbeatDatabaseBatch：300/50 = 6 个子批次，串行
  → 每批超时 2s → 最坏 6×2s = 12s + 排队等连接
  → 超过外层 15s 超时
```

重启后依然出现，说明这是**独立于 OOM 的常态性能问题**（索引缺失或慢查询），不是 OOM 的后果。**这类「搭便车的问题」要单独摘出来**，否则会被 OOM 掩盖，下次换个场景又爆。

### 根因 5（设计缺陷）：双重超时 + 日志说谎

```java
Mono<Void> mqSend = sendMq().timeout(15s).onErrorResume(...).then();  // 内层 15s
return Mono.when(mqSend, zmqSend).timeout(15s);                       // 外层又 15s
```

内层 15s 触发 → `onErrorResume` → empty → 外层 15s 同时也触发 → **一次失败产生两条 ERROR、两条异常链**，日志噪音翻倍。

更糟的是**归因错误**：`getDeviceAuthPlatformId` 自己没有超时，Redis 慢时它会一直挂着直到外层兜底触发，日志打的是「上行 MQ 发送超时」——**运维会去查 Pulsar，实际是 Redis**。

修复后各阶段独立超时：

| 阶段 | 超时 | 日志 |
|------|------|------|
| Redis 授权查询 | 3s | `Redis授权查询超时(3秒)` |
| Redis 消息组配置 | 5s | `Redis查询消息组配置超时(5秒)` |
| Pulsar 发送 | 15s | 单条总耗时 |
| 外层兜底 | 5s | `级联上行处理兜底超时(5秒，含Redis+Pulsar全链路)` |

**这一条的方法论价值**：超时要「就近」——谁慢就标谁，不要让外层兜底承担归因职责。外层兜底的日志只能说明「整体超了」，不能说明「谁慢」。

---

## 3. L3 · 修复为什么不只改一处：四层掐供给

| 层 | 动作 | 作用 |
|---|---|---|
| **入口层** | `CascadeMessageSendConnector` 里用 `isKnownNoAuth()` 快速判断，命中直接 `Mono.empty()` | 无授权消息**不进 Buffer、不序列化、不占 slot** |
| **语义层** | `defaultIfEmpty` + 负向缓存 | 让「没有授权」只查一次 Redis |
| **并发层** | `parallelism 4 × concurrency 8` | 在途请求量降 28 倍 |
| **超时层** | 各阶段独立超时 + 外层去重 | slot 释放时间从 15s 降到 3–5s |

**四层是串联的，缺一层都不够**：只做负缓存，入口仍会为每条无授权消息创建 Buffer 项；只做并发收敛，Redis 压力还在；只做超时，slot 释放快了但供给还在。

这就是「**掐供给链，而不是加池子**」的具体含义：不是让系统能装更多在途请求，是让不应该存在的请求根本不产生。

---

## 4. 业内怎么做 vs 我们怎么做

| 维度 | 业内主流 | 我们 | 差异 |
|---|---|---|---|
| **OOM 归因** | 查第一现场 / dump 找最大对象 | **不被第一现场带偏**，查「供给链」：谁在往堆里塞、谁让它停留 | 第一现场在堆满后是随机的，只能说明「当时在分配什么」 |
| **缓存设计** | 缓存「有」 | **负缓存**：把「没有」也缓存，并区分 `null`（未知）与空（已确认） | 无授权/无配置这类「高频空结果」是压垮内存的常见来源 |
| **并发参数** | 按 CPU 核数拍 | **按内存预算 ÷ 单 slot 成本推**，CPU 只决定算力 | 用一个维度拍另一个维度的参数，迟早出事 |
| **超时** | 一个全局超时兜底 | **分阶段独立超时** + 就近归因日志 | 全局兜底只能说明「超了」，不能说明「谁慢」 |
| **扩容思路** | OOM 就堆/机器 | **先掐供给**，再看容量 | 供给不变，扩容只是推迟崩溃 |
| **注册表结构** | 只关注「注册」 | 同时问「**谁注销**」：订阅表、监听器、topic 注册 | 只增不减的注册表是隐性 OOM 源 |

---

## 5. 可复算的证据

| 项 | 数值 | 怎么算 |
|---|---|---|
| 崩溃前并发上限 | 6,560 | `max(80, CPU×2)` × (`max(32, CPU)` + 50)，8 核 |
| 修复后并发上限 | 232 | `4 × (8 + 50)` |
| 驻留量降幅 | ≈28 倍 | 6560 ÷ 232 |
| slot 驻留时间 | 15s → 3–5s | 超时配置 |
| 第一次 OOM 现场 | `RedisClusterManager` → `Flux.fromIterable` | 崩溃日志栈顶 |
| 第二次 OOM 现场 | `pulsar...Runnables` | 崩溃日志栈顶 |
| 负缓存有效期 | 20 秒 | Caffeine 配置（负向结果短期缓存，避免长期错误） |

---

## 6. 三句话收口

> 压测时崩了两次，两次 OOM 的第一现场完全不同——一次在 Redis 集群管理器迭代大集合，一次在 Pulsar 创建回调。**这说明第一现场只能当线索、不能当结论：堆满了，谁先伸手谁先死。**
> 真正的根因是供给链：`filter(isNotEmpty)` 把「设备没有授权」这个高频结果丢掉了，负向结果永远不进缓存，于是每条消息都打一次 Redis；再叠加 6560 个并发 slot 和 15 秒超时，在途请求驻留量被放大三个数量级。
> 修法是四层掐供给：入口 `isKnownNoAuth` 短路 → `defaultIfEmpty` 负缓存 → 并发 6560 降到 232（约 28 倍）→ 分阶段独立超时。**不是让系统能装更多，是让不该产生的请求根本不产生。**
