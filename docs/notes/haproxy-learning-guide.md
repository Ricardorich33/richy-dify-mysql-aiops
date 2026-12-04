# HAProxy 学习笔记：从四层代理到生产可用

HAProxy 是一款成熟的高性能负载均衡和反向代理软件，既能代理 HTTP，也能代理 MySQL、Redis、TCP 等非 HTTP 流量。它常被放在应用入口或服务之间，用于分发请求、健康检查、故障摘除、TLS 终止和流量治理。

本文以 HAProxy 2.6 及以上版本的通用写法为基础，重点建立一套可以用于实验环境、生产排查和面试表达的完整知识框架。配置示例中的 IP、端口、证书路径和健康检查地址都需要按实际环境替换。

## 1. 先建立整体认识

HAProxy 最核心的工作可以概括为：

```text
接收连接 -> 匹配流量 -> 选择后端 -> 选择服务器 -> 转发请求 -> 记录结果
```

它适合解决的问题：

- 多台 Web 服务器之间的流量分发。
- 后端节点故障后的自动摘除和恢复。
- 按域名、路径、Header 等条件路由。
- HTTP/HTTPS 入口、TLS 终止和重定向。
- MySQL 主从实例之间的 TCP 流量转发。
- 连接数限制、超时控制、统计和可观测性。

它不负责解决的问题：

- 不负责创建虚拟机、容器或应用实例。
- 不负责管理 MySQL 主从复制，也不自动判断哪个节点真正可写。
- 不替代应用层的一致性、幂等、重试和分布式事务设计。
- 不能仅凭健康检查保证所有请求都没有副作用。

一句话理解：**HAProxy 是流量调度器和故障摘除器，但不是业务编排器，也不是数据库复制管理器。**

## 2. 核心对象模型

HAProxy 的配置主要由 `frontend`、`backend` 和 `server` 组成。

```mermaid
flowchart LR
    C[客户端] --> F[frontend<br/>监听地址 / 匹配规则]
    F -->|默认或 ACL 路由| B[backend<br/>负载均衡策略]
    B --> S1[server 1]
    B --> S2[server 2]
    B --> S3[server 3]
```

| 对象 | 作用 | 常见配置 |
| --- | --- | --- |
| `global` | 进程级参数，不属于单个代理 | 日志、最大连接数、线程、运行时 Socket |
| `defaults` | 为后续代理段提供默认值 | `mode`、超时、日志格式 |
| `frontend` | 定义监听端口和入站流量，负责匹配与路由 | `bind`、ACL、`default_backend` |
| `backend` | 定义一组后端服务器和负载策略 | `balance`、健康检查、Server |
| `server` | 一台真实后端实例 | `地址:端口`、`check`、权重、备份标记 |
| `listen` | 同时充当 `frontend` 和 `backend` | 简单 TCP 代理、小型实验 |

配置的书写顺序很重要：

- `defaults` 只影响它后面定义的代理段。
- `frontend` 必须能找到一个后端。
- 后端 Server 地址不可达时，HAProxy 本身仍可能正常启动。
- 配置语法正确，不代表业务流量一定可用。

## 3. 七层与四层模式

### 3.1 HTTP 七层模式

在 `mode http` 下，HAProxy 能解析 HTTP 请求，可以基于 Host、Path、Header、Cookie 等字段做路由和健康检查。

```haproxy
defaults
    mode http
```

适用场景：

- Web API 和多域名统一入口。
- 根据 `/api`、`/static` 等路径分发。
- 插入或读取会话 Cookie。
- HTTP 状态码级别的健康检查。
- TLS 终止和 HTTP 到 HTTPS 重定向。

### 3.2 TCP 四层模式

在 `mode tcp` 下，HAProxy 只看到字节流，不解析应用协议。

```haproxy
defaults
    mode tcp
```

适用场景：

- MySQL、Redis、PostgreSQL 等 TCP 服务。
- 不希望解密流量的 TLS 透传。
- 只需要连接级负载均衡和端口健康检查。

四层模式的恢复能力通常弱于七层模式，因为 HAProxy 更容易判断“端口开了”，但难以判断“业务真的正常”。

> `mode` 可以写在 `defaults`、`frontend`、`backend` 或 `listen` 中。一个 HTTP 前端不能连接一个未正确配置的 TCP 后端，排查时先确认两端模式一致。

## 4. 第一条可用配置

假设有三台应用服务器：

| 节点 | 地址 | 健康检查 |
| --- | --- | --- |
| `web-01` | `10.0.0.21:8080` | `GET /health` |
| `web-02` | `10.0.0.22:8080` | `GET /health` |
| `web-03` | `10.0.0.23:8080` | `GET /health`，作为备用节点 |

HAProxy 安装在 `10.0.0.20`，监听 `80` 端口。

```haproxy
global
    daemon
    maxconn 20000
    log /dev/log local0

defaults
    log global
    mode http
    option httplog
    option dontlognull
    timeout connect 3s
    timeout client 30s
    timeout server 30s
    timeout http-request 10s
    retries 2
    default-server inter 2s fall 3 rise 2

frontend web_front
    bind *:80
    default_backend web_servers

backend web_servers
    balance roundrobin
    option httpchk GET /health
    http-check expect status 200
    server web-01 10.0.0.21:8080 check
    server web-02 10.0.0.22:8080 check
    server web-03 10.0.0.23:8080 check backup
```

这段配置表达了五件事：

1. 所有发往 `80` 端口的请求进入 `web_front`。
2. 请求默认转发到 `web_servers`。
3. 正常节点按轮询方式分发。
4. `/health` 返回 `200` 的节点才算健康。
5. 两个主节点都不可用时，才使用 `web-03`。

实际生产配置还应根据操作系统调整日志 Socket。可先检查语法：

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
```

上线或重载：

```bash
sudo systemctl reload haproxy
sudo systemctl status haproxy --no-pager
curl -I http://10.0.0.20/
```

## 5. 超时参数怎么理解

超时是 HAProxy 配置里最常见、也最容易配错的部分。

| 参数 | 含义 | 配置过小的结果 |
| --- | --- | --- |
| `timeout connect` | HAProxy 与后端建立连接的最长时间 | 偶发 `503`，后端尚未完成握手就被放弃 |
| `timeout client` | 客户端连接上允许的最长空闲时间 | 慢客户端或长轮询连接被提前断开 |
| `timeout server` | HAProxy 等待后端响应/数据的最长空闲时间 | 慢接口、导出任务出现 `504` |
| `timeout http-request` | 接收完整 HTTP 请求头的期限 | 慢速请求攻击更容易被拦截 |
| `timeout queue` | 后端达到连接上限后的排队时间 | 高峰期请求快速失败或排队过久 |
| `timeout tunnel` | 隧道模式下的空闲超时 | WebSocket 或长连接被误断开 |

判断时要注意，这些参数约束的是“等待”，不一定等于接口的完整业务处理时间。例如一个持续发送进度的接口不会一直触发 `timeout server`，但长时间完全不发送数据时可能触发。

推荐先使用明确、可解释的基线：

```haproxy
timeout connect 3s
timeout client 60s
timeout server 60s
timeout http-request 10s
```

随后根据应用 P95/P99 响应时间、长连接类型和压测结果调整，而不是直接复制一组看似“高性能”的数值。

## 6. 负载均衡算法

HAProxy 默认使用 `roundrobin`，也可以按场景选择其他算法。

| 算法 | 核心逻辑 | 适用场景 | 主要注意点 |
| --- | --- | --- | --- |
| `roundrobin` | 在健康节点间轮流分配 | 节点性能一致的无状态服务 | 长连接可能让分配短暂不均 |
| `leastconn` | 优先选择当前连接数最少的节点 | 数据库连接池、长连接服务 | 连接数相同不代表负载一定相同 |
| `source` | 按客户端源地址哈希 | 简单会话保持 | NAT 后大量用户可能集中到同一节点 |
| `uri` | 按 URI 哈希 | 缓存命中率优化 | 后端节点变化会重映射部分 URL |
| `hdr(...)` | 按指定请求头哈希 | 多租户分流 | 请求头缺失或变化会导致漂移 |
| `random` | 随机选择健康节点 | 大规模无状态服务 | 不适合需要固定映射的场景 |

配置示例：

```haproxy
backend api_servers
    balance leastconn
    server api-01 10.0.0.31:8080 check
    server api-02 10.0.0.32:8080 check
```

如果节点配置不同，可以设置权重：

```haproxy
server api-01 10.0.0.31:8080 weight 3 check
server api-02 10.0.0.32:8080 weight 1 check
```

权重不是容量保证，只是相对调度比例。真正上线前应结合连接数、请求耗时和资源使用率观察效果。

## 7. 健康检查

### 7.1 主动检查

`check` 开启主动健康检查，常用的 Server 参数包括：

```haproxy
server web-01 10.0.0.21:8080 check inter 2s fall 3 rise 2
```

| 参数 | 含义 | 上面的配置 |
| --- | --- | --- |
| `inter` | 检查间隔 | 每 2 秒检查一次 |
| `fall` | 连续失败多少次判定不可用 | 连续失败 3 次后摘除 |
| `rise` | 连续成功多少次恢复 | 连续成功 2 次后加入 |

这样可以减少网络抖动造成的频繁摘除，但也会带来故障发现和恢复延迟。实际值要在“快速摘除”和“避免误摘”之间权衡。

### 7.2 HTTP 健康检查

```haproxy
option httpchk
http-check send meth GET uri /health ver HTTP/1.1 hdr Host example.internal
http-check expect status 200
```

更完整的接口还可以检查响应体：

```haproxy
http-check expect string ok
```

健康接口应尽量做到：

- 检查应用真正依赖的关键能力。
- 轻量、快速、无副作用。
- 不输出敏感信息。
- 有稳定的超时时间。
- 与“存活”和“就绪”概念区分。

如果 `/health` 只返回静态 `ok`，即使数据库已经不可用，HAProxy 仍会继续发送流量。反过来，如果健康接口依赖过多外部系统，短暂抖动也可能让所有节点一起被摘除，造成全局故障。

### 7.3 被动检查

主动探活之外，还可以观察真实请求失败情况。例如连接失败或部分 HTTP 错误会参与后端状态判断。具体行为需要结合 HAProxy 版本和配置确认，不能默认认为所有 `500` 都会自动摘除节点。

## 8. ACL 与流量路由

ACL 用来描述匹配条件，`use_backend` 根据条件选择后端。

```haproxy
frontend http_front
    bind *:80

    acl is_api path_beg /api/
    acl is_admin hdr(host) -i admin.example.com

    use_backend api_servers if is_api
    use_backend admin_servers if is_admin
    default_backend web_servers
```

常见匹配写法：

```haproxy
acl is_api path_beg /api/
acl is_health path /health
acl is_post method POST
acl is_internal src 10.0.0.0/8
acl is_admin_domain hdr(host) -i admin.example.com
```

ACL 可以组合：

```haproxy
use_backend admin_servers if is_admin_domain is_internal
```

上面的 `if` 表示多个条件同时成立。需要“任意一个成立”时可使用 `or`，需要“其中一个成立但另一个不成立”时也要显式写出条件关系。

路由排查顺序建议：

1. 确认请求命中了哪个 `frontend`。
2. 检查 ACL 是否按预期匹配。
3. 确认实际选择了哪个 `backend`。
4. 查看该后端中 Server 的健康状态。
5. 再检查后端应用和网络。

## 9. 会话保持

有状态应用如果不能共享 Session，可以借助 HAProxy 的 Cookie 做会话保持。

```haproxy
backend web_servers
    balance roundrobin
    cookie APP_SESSION insert indirect nocache httponly secure
    server web-01 10.0.0.21:8080 cookie web01 check
    server web-02 10.0.0.22:8080 cookie web02 check
```

| 选项 | 作用 |
| --- | --- |
| `insert` | 由 HAProxy 插入后端选择 Cookie |
| `indirect` | 后端自己设置同名 Cookie 时隐藏 HAProxy 的 Cookie |
| `nocache` | 禁止中间缓存保存该响应 |
| `httponly` | 禁止前端 JavaScript 读取 |
| `secure` | 仅通过 HTTPS 发送 |

会话保持的代价是流量可能不均。节点故障后，固定在故障节点上的用户仍可能需要重新登录。能将会话放到 Redis 等共享存储时，通常优先保持应用无状态。

## 10. TLS 终止与 HTTPS 入口

在 HAProxy 上终止 TLS，后端继续使用 HTTP：

```haproxy
frontend http_front
    bind *:80
    redirect scheme https code 301 if !{ ssl_fc }

frontend https_front
    bind *:443 ssl crt /etc/haproxy/certs/example.com.pem
    default_backend web_servers
```

证书文件通常需要将私钥、站点证书和中间证书按顺序放在同一个 PEM 文件中：

```text
-----BEGIN PRIVATE KEY-----
...
-----END PRIVATE KEY-----
-----BEGIN CERTIFICATE-----
站点证书
-----END CERTIFICATE-----
-----BEGIN CERTIFICATE-----
中间证书
-----END CERTIFICATE-----
```

注意事项：

- 私钥文件权限应尽量收紧，仅允许 HAProxy 运行用户读取。
- 证书到期应纳入监控，并提前演练替换和重载。
- `ssl` 终止后，发往后端的流量是明文；跨不可信网络时应重新使用 TLS。
- 如果需要端到端加密，可以考虑四层透传，或配置后端 TLS。
- HTTP/2 是否启用要同时核对浏览器、HAProxy 配置和后端协议支持。

## 11. 统计页与运行时管理

启用只在内网可见的统计页：

```haproxy
backend stats_backend
    mode http
    stats enable
    stats uri /haproxy?stats
    stats refresh 5s
    stats auth ops:change-this-password
    bind 127.0.0.1:8404
```

更常见的安全做法是绑定管理地址或仅允许内网访问，不要把统计页直接暴露到公网。`stats auth` 只是基础的账号口令保护，不能代替网络边界和 HTTPS。

运行时 Socket 可以用于查询状态和执行受控操作：

```haproxy
global
    stats socket /var/run/haproxy.sock mode 660 level admin
```

常用查询：

```bash
echo "show info" | sudo socat stdio /var/run/haproxy.sock
echo "show stat" | sudo socat stdio /var/run/haproxy.sock
echo "show servers state" | sudo socat stdio /var/run/haproxy.sock
```

需要维护某个节点时，可以先停止接收新会话：

```bash
echo "set server web_servers/web-01 state maint" \
  | sudo socat stdio /var/run/haproxy.sock
```

操作完成后恢复：

```bash
echo "set server web_servers/web-01 state ready" \
  | sudo socat stdio /var/run/haproxy.sock
```

运行时修改通常只作用于当前进程。若执行普通重载而没有持久化配置，手工调整的状态可能丢失。

## 12. 日志与可观测性

`option httplog` 会输出较完整的 HTTP 访问日志，常见排查信息包括：

- 客户端地址和端口。
- 命中的 `frontend`、`backend` 和 Server。
- 请求方法和 URL。
- HTTP 状态码。
- 请求、排队、连接、响应和总耗时。
- 后端连接状态和会话结束原因。

需要重点关注：

| 现象 | 可能原因 |
| --- | --- |
| `SC--` 等会话终止标记频繁出现 | 后端连接失败或超时 |
| 后端状态码中大量 `502` | 后端返回无效响应、连接被重置 |
| 后端状态码中大量 `503` | 没有可用 Server、队列限制或主动拒绝 |
| 后端状态码中大量 `504` | 后端处理超过 `timeout server` |
| `srv` 状态频繁变化 | 健康检查不稳定、后端抖动或网络丢包 |

日志上线前应确认：

1. 日志 Socket 或远端 Syslog 可用。
2. 日志会被轮转，不会无限占用磁盘。
3. 不记录 Authorization、Cookie、查询参数中的敏感值。
4. 有对应的告警策略，而不是只保存日志无人查看。

## 13. 平滑重载与配置发布

HAProxy 支持在不中断已有连接的情况下加载新配置。标准流程：

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
sudo systemctl reload haproxy
```

建议顺序：

1. 在版本库中修改配置。
2. 在目标机器执行语法检查。
3. 检查新后端健康状态和证书。
4. 执行平滑重载。
5. 查看进程、日志、统计页和关键接口。
6. 保留上一版本配置，出现问题时快速回滚。

`reload` 比 `restart` 更适合日常发布，因为重启会结束监听并影响连接；但它仍需注意：

- 新配置本身有逻辑错误时，语法检查发现不了业务问题。
- 长时间下载或 WebSocket 连接可能跨越多轮重载，需要设置合适的 `hard-stop-after`。
- 运行时 Socket 状态、动态 Server 调整和部分会话状态不一定会自动延续。
- 如果有独立的配置管理系统，要确保本机配置不会被下一次渲染覆盖。

基础保护示例：

```haproxy
global
    hard-stop-after 5m
```

这表示旧进程在重载后最多再保留一段时间用于排空长连接。具体值要结合业务最长连接时间设置。

## 14. HAProxy 自身的高可用

单台 HAProxy 自身也是潜在故障点。常见方案是两台 HAProxy 加一个虚拟 IP，由 Keepalived 负责 VIP 漂移。

```text
Client -> VIP
          |
          +-- HAProxy A（MASTER）
          +-- HAProxy B（BACKUP）
                 |
                 +-- 同一组后端服务器
```

关键要求：

- 两台 HAProxy 的配置、证书和后端列表保持一致。
- 健康检查与 Keepalived 检测要区分“HAProxy 进程存活”和“入口链路可用”。
- 避免两个节点同时认为自己持有 VIP，造成地址冲突和流量异常。
- 建议两台主机访问后端时保持一致，不要让单台代理成为隐性容量瓶颈。
- 分别对两台代理进行故障切换、回切和配置回滚演练。

对于云环境，也可以使用云负载均衡承载入口，再由多台 HAProxy 做应用侧分流。方案选择取决于预算、网络能力和团队运维边界。

## 15. 用 HAProxy 代理 MySQL

HAProxy 可以为 MySQL 提供 TCP 入口和实例故障摘除，但它不会执行主从切换。

### 15.1 基础 TCP 转发

```haproxy
frontend mysql_entry
    bind *:13306
    mode tcp
    default_backend mysql_servers

backend mysql_servers
    mode tcp
    balance first
    option tcp-check
    tcp-check connect
    server mysql-main 10.0.0.103:3306 check inter 2s fall 3 rise 2
```

该配置只证明到 MySQL 端口的 TCP 连接能够建立，不能证明 SQL 可以正常执行。

HAProxy 还提供 MySQL 专用健康检查能力：

```haproxy
option mysql-check user haproxy_check
```

使用前必须确认 HAProxy 版本、MySQL 认证插件和健康账号兼容，并验证检查不会产生过多认证错误。健康账号应使用最小权限，不要复用业务账号。对于认证策略复杂的环境，专用健康接口或外部探针往往更清晰。

### 15.2 主写节点与只读节点

更稳妥的设计是按职责拆分入口：

```text
应用写流量 -> HAProxy:3306  -> 当前主库
应用读流量 -> HAProxy:3307  -> 只读副本池
```

需要明确的边界：

- TCP 检查通过，不代表副本复制延迟可接受。
- 当前主库切换后，必须由集群管理组件或人工流程更新可写实例。
- 不要把自动提升副本的职责误交给 HAProxy。
- 读副本不健康时可以被摘除，但副本延迟超过阈值时，普通 TCP 检查发现不了。
- 连接池会掩盖节点状态变化，节点摘除后旧连接仍可能占用一段时间。

### 15.3 为什么不建议只做“主从都健康就负载”的写入口

如果主库和从库都在同一个“健康”后端池中，HAProxy 可能把写请求发送给只读副本，导致业务报错，甚至出现过期的读取结果。对于数据库入口，应按角色使用独立 Backend、独立端口或由能识别复制角色的外部健康系统进行编排。

## 16. 常见故障排查

### 后端返回 503

优先检查：

```bash
echo "show stat" | sudo socat stdio /var/run/haproxy.sock
curl -v http://后端IP:端口/health
ss -lntp | grep ':端口'
```

可能原因：

- 所有 Server 都不健康。
- 健康检查 URL 或状态码配置错误。
- DNS 解析失败。
- 后端达到连接上限。
- 防火墙或安全组拦截 HAProxy 到后端的流量。

### 后端返回 504

通常表示 HAProxy 与后端已有连接，但等待响应超时：

- 后端处理时间超过 `timeout server`。
- 数据库慢查询、线程池耗尽或下游依赖超时。
- 后端连接建立成功，却没有按 HTTP 协议返回完整响应。
- 长轮询接口没有正确设置更长的相关超时。

### 后端返回 502

常见原因：

- 后端返回了 HAProxy 无法解析的 HTTP 响应。
- 应用在响应中途关闭连接。
- HTTP/HTTPS 配置不匹配。
- 上游返回了非法状态行或错误的分块传输格式。

### 节点频繁上下线

检查：

- 健康接口本身是否偶发超时。
- `inter`、`fall`、`rise` 是否过于激进。
- 是否存在网络丢包、DNS 抖动或负载过高。
- 后端是否对健康检查做了限流。
- 是否有多个健康检查源同时压测应用。

### 负载明显不均

检查：

- 是否启用了 `source` 或 Cookie 会话保持。
- 是否存在长连接。
- 是否设置过权重或 `maxconn`。
- 某些节点是否频繁健康检查失败。
- 后端连接池是否限制了实际可承接的连接数。

### 修改配置后没有日志

先确认：

- `defaults` 中是否有 `log global`。
- `global` 日志地址是否真实存在且可写。
- Syslog 是否在监听，系统服务是否有权限访问日志 Socket。
- 是否因为平滑重载只更新了新配置，却未正确加载进程。

## 17. 生产上线检查清单

上线前至少逐项确认：

- [ ] `haproxy -c` 语法检查通过。
- [ ] 后端节点、端口、DNS 或服务发现结果正确。
- [ ] 健康检查能反映关键依赖状态，且不会造成雪崩。
- [ ] `timeout` 与应用 P95/P99、长连接和文件传输场景匹配。
- [ ] 已在预发布环境验证故障摘除、恢复和主备切换。
- [ ] TLS 证书链完整，私钥权限正确，到期告警已配置。
- [ ] 统计页和运行时 Socket 仅允许受控网络访问。
- [ ] 日志有轮转、有检索方式，并明确敏感字段处理策略。
- [ ] 配置、证书和后端列表纳入版本管理与审批流程。
- [ ] 保留上一版本配置，定期演练回滚和代理节点故障。
- [ ] 容量压测覆盖连接数、QPS、带宽和 TLS 握手。

## 18. 建议的练习顺序

1. 启动两台返回不同内容的本地 HTTP 服务，用 `roundrobin` 观察轮流分发。
2. 停掉一个后端，观察 `fall` 和 `rise` 对摘除、恢复时间的影响。
3. 增加 `/api` ACL，将 API 流量路由到独立 Backend。
4. 打开统计页，在压测时观察连接数、状态码和后端健康情况。
5. 为 HTTP 入口配置 TLS，验证 HTTP 到 HTTPS 重定向。
6. 用 `haproxy -c` 修改一份错误配置，熟悉报错定位。
7. 执行 `reload`，同时保持长连接，观察平滑重载行为。
8. 用 `mode tcp` 代理一个 MySQL 实例，再比较 TCP 检查与业务可写性之间的差别。

## 19. 面试速记

**HAProxy 主要解决什么问题？**

它提供 L4/L7 负载均衡、健康检查、故障摘除、ACL 路由、TLS 终止和访问统计，是流量入口和流量治理组件。

**frontend 和 backend 有什么区别？**

`frontend` 负责监听与匹配入站流量，`backend` 负责定义服务器池和负载策略。一次请求通常从 `frontend` 经 ACL 路由到某个 `backend`。

**HAProxy 如何判断后端故障？**

通过主动健康检查、超时和被动观察等方式判断。HTTP 场景可以检查状态码或响应内容，TCP 场景通常只能证明连接层是否可用。

**平滑重载为什么不等于无风险？**

它可以让新连接进入新进程并让旧连接排空，但错误配置仍可能立即影响新流量，动态状态和长连接也需要额外设计。

**为什么健康检查通过仍然可能出故障？**

健康检查范围有限。端口可连不代表 SQL 可执行，`/health` 返回 `200` 也不代表所有业务依赖和权限都正常。

**HAProxy 能替代 MySQL MHA、Orchestrator 或其他集群管理工具吗？**

不能。HAProxy 负责流量转发和实例级摘除，但主从选举、复制状态判断、提升副本和写入口切换需要独立的集群管理能力。

**如何排查 503 和 504？**

`503` 首先检查是否有可用 Server、队列和连接限制；`504` 首先检查后端处理时间、下游依赖和 `timeout server`。

**为什么负载会不均匀？**

可能启用了源地址 Hash、会话保持、长连接，也可能权重、连接数、后端容量或健康状态不同。必须结合算法和真实连接分布分析。

## 20. 参考资料

- [HAProxy Configuration Manual](https://docs.haproxy.org/configuration.html)
- [HAProxy Documentation](https://docs.haproxy.org/)
- [HAProxy Runtime API](https://docs.haproxy.org/configuration/management.html)
- [MySQL 官方文档](https://dev.mysql.com/doc/)
