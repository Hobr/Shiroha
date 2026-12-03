# 抽象传输保证

- **下层依赖**：[05-routing.md](05-routing.md)
- **非目标范围**：不绑定消息中间件（允许进程内直连、点对点连接或消息总线等任意拓扑），亦不规定具体网络协议、接口形态、序列化格式或身份认证机制；具体传输方案由下游自行实现。

## 跨边界消息流

```mermaid
flowchart LR
    A["Authority"] <-->|"Dispatch 与 DispatchReply"| T["下游传输层 [协议与接口自定]"]
    T -->|"Announcement"| A
    T <-->|"Dispatch 与 DispatchReply"| W["Worker"]
    W -->|"Announcement"| T
```

## 下游传输必须满足的保证

1. **无协调状态边界**：传输层仅承载 `Authority` 与 `Worker` 之间的跨角色消息（可以维护底层物理连接或端点寻址映射），**不得**持有 `Operation` 或 `Worker` 租约状态，**不得**代做 `Target` 选路，亦**不得**在失败或超时后自动重发 `Dispatch`。
2. **定向单次投递与响应关联**：按 `Dispatch` 锁定的目标 `Worker` 精确投递一次，允许在途派发并发执行与乱序回复，每次派发至多关联一份响应；任何未达、拒收、失败通知、超时、断线或关联失配，均不得伪造 `Report` 或自动重试。
3. **控制隔离、断线防护与排空保留**：`Announcement` 传播不得被业务处理背压阻塞；若下游采用面向连接的传输后端，断线重连后**不得**向 `Authority` 投递重连前积压在本地缓冲中的陈旧 `Announcement`；`Worker` 停止接入新派发时，传输层须允许已接收的在途 `Dispatch` 继续完成执行与回复。`RoleSession` 仅作路由关联核对，多租户隔离、身份认证与访问控制由下游传输基础设施保障。
