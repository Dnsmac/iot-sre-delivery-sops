# A3 · native thread OOM：堆没满，进程却起不来

> **形态**：Spring 启动失败，异常链最里层是 `java.lang.OutOfMemoryError: unable to create native thread`。
> **坑**：名字里带 OutOfMemoryError，所有人第一反应是「堆不够」→ 调大 `-Xmx`。
> **真相**：正因为堆占了太多，native 侧（线程栈 / pid 数）才没有余量。**调大堆会让它更起不来。**

---

## 1. 现场：异常链把真凶埋了四层

```
UnsatisfiedDependencyException: deviceHistoryLogRecordController
  └─ BeanCreationException: historyMessageManagerImpl
       └─ Invocation of init method failed          ← @PostConstruct 失败
            └─ OutOfMemoryError: unable to create native thread
                 at HistoryMessageManagerImpl.initWorker(HistoryMessageManagerImpl.java:105)
```

`initWorker()` 第 105 行是**第一次 `workerPool.submit(...)`**。线程池在这里尝试 `addWorker()` → `Thread.start()`，JVM 无法分配新线程，Bean 创建失败，异常沿依赖链向上传播。

**表层结论会是「历史消息管理器有 bug」**。但这份文档的结论恰好相反：

> 它往往是**压垮骆驼的最后一根稻草**，不一定是唯一来源。

因为一个 Spring 应用启动到这一步时，进程里已经有大量线程了。

---

## 2. L2 · 机制层：`unable to create native thread` 到底缺什么

这个名字里的 `OutOfMemoryError` 指的是 **native 内存 / 系统资源**，与 Java 堆无关。四种可能：

| 可能 | 判断方法 | 典型值 |
|------|---------|--------|
| **① 进程线程总数到上限** | `cat /proc/<pid>/limits \| grep processes`；`ulimit -u`；cgroup `pids.max` | 容器常被设成几百到几千 |
| **② native 内存不足（线程栈）** | 线程数 × `-Xss` 估算；看 RSS 是否接近 limit | 默认 1MB/线程（Linux x64 常见值，以 `-XX:+PrintFlagsFinal` 为准）；1000 线程 ≈ 1GB |
| **③ `-Xmx` 吃掉容器额度** | `-Xmx` vs 容器 limit | `-Xmx4g` + 4G 容器 = 堆外几乎为零 |
| **④ 堆外/元空间泄漏** | Metaspace、DirectBuffer、JNI | 类加载多、Netty 大缓冲 |

**第 ② 和第 ③ 是同一个坑的两面**：容器内存 = 堆 + 栈 + 元空间 + 直接内存 + page cache。堆顶到 limit，栈就没地方长。

这也解释了为什么「调大 `-Xmx`」是反向操作——**堆越大，能给线程栈的空间越少**。

---

## 3. L3 · 源码层：三个叠加的缺陷

### 缺陷 1：配置写了，但代码根本没读（最典型的一类）

`application.yml` 配了：

```yaml
history:
  queue:
    capacity: 10000
    worker-threads: 10     # 历史消息补报工作线程池核心线程数
```

`QueueConfig` 也有 `workerThreads` 字段。但实现类**完全没用它**，而是硬编码：

```java
int workerThreads = Math.max(2, Runtime.getRuntime().availableProcessors() * 2);
```

32 核机器 → 线程池 core = **64**（配置的 10 被彻底忽略）。而下面的循环又硬编码 `for (int i = 0; i < 10; i++)` 提交 10 个消费者——**池大小和消费者数量还不一致**，多出来的 54 个线程纯粹白占栈空间。

**这是「配置存在 ≠ 配置生效」的经典案例。** 排查时如果只看 yml，会得出「我明明配了 10」的错误结论。

### 缺陷 2：线程池类型选错

```java
workerPool = Executors.newScheduledThreadPool(workerThreads);
```

`ScheduledThreadPoolExecutor` 是为**定时/延迟任务**设计的，却被用来跑**长期阻塞的消费循环**（`queue.poll(1, SECONDS)` + `.block()`）。这类任务应该用 `FixedThreadPool` 或专用 `ExecutorService`。

类型选错的直接后果：调度语义用不上，却继承了 Scheduled 池的队列结构（`DelayedWorkQueue`），并且**线程一旦卡住不会回收**。

### 缺陷 3：消费者里 `.block()`

```java
writeDeviceMessageToTs(message)
    .doOnError(e -> log.error("Write failed", e))
    .block();     // ← 在 worker 线程里阻塞等待 Reactor 链
```

单看这一行不会直接导致 OOM，但它让每个 worker 线程长期被占用——**线程压力被放大，且无法用「弹性扩容」缓解**。

### 缺陷 4：去重缓存默认 200 万条

```java
if (dedupeLocalMaxSize <= 0) dedupeLocalMaxSize = 2_000_000L;  // Caffeine
```

启动时不会立刻占满，但小内存环境下 200 万条 Caffeine 条目会同时加剧**堆 + native** 双重压力。这类「默认值极大」的配置，是 A7（缓存边界）的典型素材。

---

## 4. L3 · 线程全景：谁在偷线程

这类故障必须看「全进程线程账」，不能只看报错的那个组件：

| 组件 | 线程池 | 规模 |
|---|---|---|
| 业务调度（reactor parallel） | 共享池 | CPU 核数量级 |
| 级联上行派发 | `boundedElastic(min(64, CPU×4))` | 上限 64 |
| `MultiPulsarClient` | `ScheduledThreadPool(2)` | 2 |
| `ProducerPool` | `ScheduledThreadPool(1)` | 1 |
| `ZmqServiceImpl` | `newCachedThreadPool()` | **理论上无上限** |
| 历史消息 worker | `ScheduledThreadPool(CPU×2)` | 32 核 → 64 |
| Netty / Reactor / WebFlux | 框架默认 | 数十 |
| GC 线程 | JVM | 与核数相关 |

**`newCachedThreadPool()` 是最危险的一个**——它可以无限创建线程。一个组件用 cached pool，另一个组件用 CPU×2，再叠加框架默认，几百个线程很轻松。

---

## 5. L4 · 修复：让配置生效 + 压缩线程成本

| 层 | 动作 | 效果 |
|---|---|---|
| **代码** | 读 `queueConfig.getWorkerThreads()`，缺省 10；`FixedThreadPool` + daemon 线程 | 线程数可控，符合语义 |
| **启动容错** | `initWorker` 捕获 `OutOfMemoryError` / `RejectedExecutionException`，打 ERROR 并禁用该队列 | **不让一个非核心功能拖垮整个应用启动** |
| **JVM** | `-Xss512k` 降低单线程栈；`-XX:ActiveProcessorCount=N` 避免按宿主机核数膨胀 | 32 核宿主机上跑 4 核配额时尤其重要 |
| **内存配比** | `-Xmx` 不要顶满容器 limit，留 20% 给栈/元空间/直接内存 | 从根上给 native 留空间 |
| **长期** | 历史上报消费改为纯 Reactor（`Flux + flatMap` + 背压），去掉常驻阻塞线程 | 线程数从几十降到个位数 |
| **小内存环境** | `dedupe-local-max-size: 100000` | 避免 200 万默认值加剧压力 |

**「启动容错」这一条值得单独说**：一个历史数据补报功能（非核心）把一个核心 IoT 平台的启动搞挂，这是**可用性设计问题**，不是内存问题。非核心功能必须有「降级启动」能力——起不来就禁用自己，而不是让整个进程起不来。

---

## 6. 业内怎么做 vs 我们怎么做

| 维度 | 业内主流 | 我们 | 差异 |
|---|---|---|---|
| **看到 native thread OOM** | 加 `-Xmx` / 加内存 | **反向**：堆要留余量，先算线程栈账 | 堆越大，栈越没地方，越起不来 |
| **线程数配置** | 相信 yml/配置中心 | 排查时**必须验证配置是否被代码读取** | 「配了 10、实际 64」是最常见的一类 |
| **线程池选型** | 随手 `Executors.newXxx` | 按语义选：阻塞消费用 Fixed，定时用 Scheduled，绝不 cached | cached pool 无上限，是隐性线程炸弹 |
| **非核心功能** | 与核心功能同生命周期 | **降级启动**：非核心起不来就禁用自己 | 一个补报功能不该拖垮平台启动 |
| **JVM 参数** | 只配 `-Xmx` | `-Xmx` + `-Xss` + `ActiveProcessorCount` 一起配 | 容器 CPU 配额 ≠ 宿主机核数 |
| **核数感知** | 直接用 `availableProcessors()` | 容器里它可能返回宿主机核数 → 线程池膨胀 | 必须用 `ActiveProcessorCount` 约束 |

---

## 7. 可复算的证据

| 项 | 数值 | 说明 |
|---|---|---|
| 失败位置 | `HistoryMessageManagerImpl.java:105` | 首次 `submit` |
| 配置值 vs 实际值 | 10 vs 64 | 硬编码 `CPU×2`，32 核 |
| 白占线程 | 54 | 池 core 64 − 实际消费者 10 |
| 单线程栈 | 默认 1MB 量级（平台相关，以 JVM 实际打印为准） | `-Xss` 可降到 512KB |
| 去重缓存默认值 | 2,000,000 条 | `dedupeLocalMaxSize <= 0` 时 |
| 容器典型 pids 限制 | 数百–数千 | 取决于编排配置 |

---

## 8. 三句话收口

> 这个 OOM 不是堆满了，是**创建不了原生线程**——线程数到顶、或者堆把容器内存吃光导致线程栈没地方放。所以调大 `-Xmx` 是反向操作，会让它更起不来。
> 排查看三样：`/proc/<pid>/status` 的 Threads、`/proc/<pid>/limits` 的 processes、以及 jstack 数一下线程总数。我们那次是「配了 10、实际 64」——代码硬编码 `CPU×2`，yml 里的配置根本没被读取。
> 修法是让配置生效 + 换正确的线程池类型 + `-Xss512k` + `ActiveProcessorCount`，再加一条**非核心功能降级启动**：一个历史补报功能不该让整个平台起不来。
