# D · 网络内核事项族

> 连接数上不去，九成人第一反应是「加机器、调 JVM」。真正的天花板往往在**四个队列、一类端口、一张表**里。
> 这一族只回答一个问题：**十万到十五万条长连接，内核这一层到底在管什么。**

---

## 1. 五个约束取最小（容量不只看 worker_connections）

| # | 约束 | 关键参数 | 满了会怎样 |
|---|---|---|---|
| 1 | **SYN 队列**（半连接） | `tcp_max_syn_backlog` | 丢弃 SYN，客户端重试 |
| 2 | **accept 队列**（已完成握手） | `min(backlog, somaxconn)` | 已完成握手被丢，客户端以为连上、随后断 |
| 3 | **网卡/协议栈缓冲** | `netdev_max_backlog`、`rmem/wmem` | 丢包、重传 |
| 4 | **出站端口**（分桶） | `ip_local_port_range` | `Cannot assign requested address` |
| 5 | **文件描述符** | `nofile` | `Too many open files` |
| 6 | **conntrack**（有 NAT 时） | `nf_conntrack_max` | 丢包，**应用侧完全正常** |

**实际的到顶顺序**（我们压到 15 万才看清）：**出站端口（分桶后）和 conntrack 通常先到**，而不是大家默认的 `somaxconn`。

---

## 2. 三个反直觉点

**① 端口是按「目的 IP」分桶的。**
TCP 四元组唯一 → 目的 IP 不同时同一源端口可复用。所以 4 个后端 IP 就是 4 个 6.45 万，不是一个总池。这是「15 万能不能过单入口」的关键。

**② accept 队列满，客户端视角是「连上了」。**
三次握手由内核完成，应用没 `accept` 时连接已进队列。队列满且 `tcp_abort_on_overflow=0`（默认）时，内核**丢弃**这个已完成连接——客户端认为自己连上了，随后发数据没人理。**这是最难查的一类「连上了但没反应」。**

**③ conntrack 满了，应用侧一切正常。**
只要经过 NAT（Docker bridge、K8s Service、云 NAT），每条连接就占一条 conntrack。满了之后内核丢包、打一行 `nf_conntrack: table full, dropping packet`，而**应用监控全绿**。容器化之后这个假设（不走 NAT）不成立了，但很多调优文档还停在物理机时代。

---

## 3. 容器里的 netns 边界（最容易白干的地方）

宿主机 `sysctl -w` 改的参数，**不一定会进容器**：

| 参数 | 是否随 netns | 怎么改 |
|---|---|---|
| `net.core.somaxconn` | **是**（per-netns） | 容器内改，或 Pod securityContext |
| `net.ipv4.ip_local_port_range` | **是** | 容器内改，**改完要 recreate**（不是 restart） |
| `net.netfilter.nf_conntrack_max` | **是**（若 netns 有独立 conntrack） | 容器内改 |
| `net.core.rmem_max` | **是** | 容器内改 |
| `fs.file-max` | **否**（全局） | 宿主机改 |
| `kernel.pid_max` | **否**（全局） | 宿主机改 |

**「改完要 recreate」这个细节坑过我们**：`docker restart` 复用原 netns，端口范围不生效；必须删了重建。

---

## 4. 业内怎么做 vs 我们怎么做

| 维度 | 业内主流 | 我们 | 差异 |
|---|---|---|---|
| **连接容量** | 调 `somaxconn` + `worker_connections` | **六约束取最小**，并知道实际到顶顺序 | 端口与 conntrack 常先到 |
| **端口** | 扩大 `ip_local_port_range` | **按目的 IP 分桶**算总量 | 后端越多，单入口能承载越多 |
| **accept 队列满** | 以为客户端会收到 RST | 知道默认是**静默丢弃**，客户端以为连上 | 这是「连上但没反应」的根源 |
| **conntrack** | 调优文档少提 | **列为容量第五/第六约束**，容器环境必查 | 只在 NAT 环境暴露，应用侧无感 |
| **容器参数** | 宿主机改了以为生效 | **按 netns 归属分组**，改完 recreate 并用 `/proc/sys` 验证 | 「配了但没生效」是常见事故 |

---

## 5. 族内文档

| 文档 | 挖的是什么 |
|---|---|
| [D1-Linux内核网络栈.md](D1-Linux内核网络栈.md) | 四队列、三端口、conntrack、netns 边界；15 万连接的完整内核视角 |
