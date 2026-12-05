# HAProxy 部署模板：HTTP/HTTPS、健康检查与双机高可用

这是一份独立、可复用的 HAProxy 部署模板。适用于把多台 Web/API 服务器收敛到一个统一入口，并可按需增加 TLS、访问统计和 Keepalived 双机高可用。

> 使用前请替换所有 `<大写占位符>`，例如 `<VIP>`、`<DOMAIN>`、`<WEB_01_IP>`。禁止把真实密码、私钥或生产地址提交到 Git。

## 1. 适用范围

默认模板覆盖：

- HTTP 自动跳转 HTTPS。
- HTTPS 在 HAProxy 终止 TLS。
- 多台健康 Web 服务器之间的轮询负载。
- `/health` HTTP 主动健康检查。
- 本机统计页和运行时管理 Socket。
- Keepalived 双机 VIP 入口。
- 可选 MySQL TCP 代理示例。

默认模板不覆盖：

- MySQL 主从切换和只读副本延迟判断。
- 应用 Session 共享或业务数据一致性。
- WAF、身份认证和完整 DDoS 防护。
- Kubernetes Ingress 控制器的替代。

## 2. 部署参数

先把下列参数整理清楚，再修改配置：

| 参数 | 示例 | 说明 |
| --- | --- | --- |
| `<VIP>` | `10.0.0.20` | 客户端访问的虚拟 IP |
| `<HAPROXY_01_IP>` | `10.0.0.21` | HAProxy 主节点地址 |
| `<HAPROXY_02_IP>` | `10.0.0.22` | HAProxy 备节点地址 |
| `<HAPROXY_NIC>` | `eth0` | VRRP 使用的网卡名 |
| `<DOMAIN>` | `app.example.com` | 业务域名 |
| `<HEALTH_PATH>` | `/health` | 后端健康检查路径 |
| `<WEB_01_IP>` | `10.0.0.31` | Web 节点 1 |
| `<WEB_02_IP>` | `10.0.0.32` | Web 节点 2 |
| `<WEB_PORT>` | `8080` | 后端 HTTP 端口 |
| `<CERT_PATH>` | `/etc/haproxy/certs/app.example.com.pem` | 证书与私钥合并文件 |

部署前确认：

- 域名已经解析到 `<VIP>`，或客户端能够正确访问 `<VIP>`。
- 所有 Web 节点已经监听 `<WEB_PORT>`。
- 从每台 HAProxy 节点都能访问每个 Web 节点的健康检查地址。
- 80、443 和必要的管理端口已经在安全组或防火墙中按最小范围放行。
- 两台 HAProxy 节点系统时间一致。
- 当前 `/etc/haproxy/haproxy.cfg` 已经备份。

## 3. 推荐拓扑

```mermaid
flowchart LR
    C[客户端] --> D[DNS / VIP]
    D --> H1[HAProxy 主节点]
    D -.故障切换.-> H2[HAProxy 备节点]
    H1 --> W1[Web 01]
    H1 --> W2[Web 02]
    H2 --> W1
    H2 --> W2
```

## 4. 安装 HAProxy

Rocky Linux、CentOS Stream 或兼容系统：

```bash
sudo dnf install -y haproxy socat
haproxy -v
```

Debian 或 Ubuntu：

```bash
sudo apt update
sudo apt install -y haproxy socat
haproxy -v
```

模板建议使用 HAProxy 2.6 及以上版本。部署前记录实际版本，因为少数健康检查、TLS 和运行时命令存在版本差异。

## 5. 准备目录和证书

```bash
sudo install -d -m 0755 /etc/haproxy/certs
```

将站点证书、中间证书和私钥合并为 HAProxy 可读取的 PEM 文件：

```bash
sudo sh -c 'cat fullchain.pem privkey.pem > <CERT_PATH>'
sudo chown root:haproxy <CERT_PATH>
sudo chmod 0640 <CERT_PATH>
```

`fullchain.pem` 应包含站点证书和中间证书。不要把未合并的单独证书文件与私钥路径直接混用于下面的模板。

如果使用 Rocky Linux，并且证书访问被 SELinux 阻止，可先检查审计日志，再对标准目录执行：

```bash
sudo restorecon -RFv /etc/haproxy
```

## 6. HAProxy 配置模板

将以下内容保存为 `/etc/haproxy/haproxy.cfg`：

```haproxy
global
    log /dev/log local0
    log /dev/log local1 notice
    chroot /var/lib/haproxy
    stats socket /var/run/haproxy.sock mode 660 level admin
    stats timeout 30s
    user haproxy
    group haproxy
    daemon
    maxconn 20000
    nbthread auto
    hard-stop-after 5m

defaults
    log global
    mode http
    option httplog
    option dontlognull
    option forwardfor
    option redispatch
    retries 2
    timeout connect 5s
    timeout client 60s
    timeout server 60s
    timeout http-request 10s
    timeout queue 15s
    default-server inter 2s fall 3 rise 2

frontend fe_http
    bind *:80
    http-request set-header X-Forwarded-Proto http
    http-request redirect scheme https code 301

frontend fe_https
    bind *:443 ssl crt <CERT_PATH> ssl-min-ver TLSv1.2
    http-request set-header X-Forwarded-Proto https
    default_backend be_web

backend be_web
    balance roundrobin
    option httpchk
    http-check send meth GET uri <HEALTH_PATH> ver HTTP/1.1 hdr Host <DOMAIN>
    http-check expect status 200
    server web-01 <WEB_01_IP>:<WEB_PORT> check
    server web-02 <WEB_02_IP>:<WEB_PORT> check

frontend fe_stats
    bind 127.0.0.1:8404
    mode http
    stats enable
    stats uri /haproxy?stats
    stats refresh 10s
    # stats auth admin:<STRONG_PASSWORD>
```

替换完成后确认没有残留占位符：

```bash
grep -nE '<[A-Z0-9_]+>' /etc/haproxy/haproxy.cfg || true
```

### 6.1 如果暂时不启用 HTTPS

删除 `fe_http` 中的重定向，改为：

```haproxy
frontend fe_http
    bind *:80
    default_backend be_web
```

同时保留后端健康检查配置，不启用 `fe_https`。

### 6.2 如果需要会话保持

仅在应用无法共享 Session 时使用：

```haproxy
backend be_web
    balance roundrobin
    cookie APP_SESSION insert indirect nocache httponly secure
    server web-01 <WEB_01_IP>:<WEB_PORT> cookie web01 check
    server web-02 <WEB_02_IP>:<WEB_PORT> cookie web02 check
```

长期方案仍建议把 Session 放入 Redis、数据库或其他共享存储，让应用保持无状态。

### 6.3 如果需要按路径路由

```haproxy
frontend fe_https
    bind *:443 ssl crt <CERT_PATH> ssl-min-ver TLSv1.2
    acl is_api path_beg /api/
    use_backend be_api if is_api
    default_backend be_web

backend be_api
    balance leastconn
    option httpchk
    http-check send meth GET uri /ready ver HTTP/1.1 hdr Host <DOMAIN>
    http-check expect status 200
    server api-01 <API_01_IP>:<API_PORT> check
    server api-02 <API_02_IP>:<API_PORT> check
```

ACL 的匹配顺序和 `use_backend` 顺序会影响结果，部署前应逐条验证。

## 7. 配置检查与启动

首次部署：

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
sudo systemctl enable haproxy
sudo systemctl restart haproxy
sudo systemctl status haproxy --no-pager
```

后续只修改配置时优先使用平滑重载：

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
sudo systemctl reload haproxy
```

如果语法检查失败，不要重载服务。保留原配置文件并回滚。

Rocky Linux 防火墙示例：

```bash
sudo firewall-cmd --permanent --add-service=http
sudo firewall-cmd --permanent --add-service=https
sudo firewall-cmd --reload
```

云主机还需要同步检查安全组，不能只修改主机防火墙。

## 8. 部署验收

### 8.1 检查进程与监听

```bash
systemctl is-active haproxy
ss -lntp | grep -E ':(80|443|8404)\b'
```

### 8.2 检查 HTTP 重定向

```bash
curl -I -H 'Host: <DOMAIN>' http://<VIP>/
```

预期返回 `301` 或 `302`，且 `Location` 指向 HTTPS。

### 8.3 检查 HTTPS 和证书

```bash
curl -vk --resolve <DOMAIN>:443:<VIP> https://<DOMAIN>/
openssl s_client -connect <VIP>:443 -servername <DOMAIN> </dev/null
```

确认证书链完整、域名匹配，并检查证书到期时间。

### 8.4 检查后端状态

```bash
echo 'show stat' | sudo socat stdio /var/run/haproxy.sock
```

重点确认：

- `be_web` 下的 Server 状态不是 `DOWN`。
- 没有持续增长的 `503` 或 `504`。
- 健康检查间隔、失败和恢复次数符合预期。

### 8.5 故障摘除验证

在发布窗口内停止一台 Web 服务工作进程，然后连续访问入口。确认：

1. 故障节点经过 `fall` 次数后被摘除。
2. 剩余节点仍能正常服务。
3. 节点恢复后经过 `rise` 次数重新加入。
4. 会话保持场景下，用户仍能重新建立可用连接。

## 9. 日志和排障

HAProxy 日志默认发送到 Syslog。若 `/var/log/haproxy` 没有日志，先使用：

```bash
journalctl -u haproxy --since '30 min ago' --no-pager
```

再检查 `/dev/log`、Syslog 服务和日志轮转配置。生产日志不应完整记录 Authorization、Cookie 或查询参数中的敏感信息。

常见状态码：

| 状态 | 首先检查 |
| --- | --- |
| `503` | 是否还有可用 Server、健康检查、连接上限、防火墙 |
| `504` | 后端处理时间、下游依赖、`timeout server` |
| `502` | 后端 HTTP 响应是否完整、协议是否匹配、连接是否被重置 |

建议同时配置：

- HAProxy 进程存活告警。
- 5xx 比例告警。
- 后端节点全部不可用告警。
- 证书到期告警。
- 系统文件描述符、连接数和内存监控。

## 10. Keepalived 双机高可用

在两台 HAProxy 节点安装 Keepalived：

```bash
sudo dnf install -y keepalived
```

主节点配置示例，保存为 `/etc/keepalived/keepalived.conf`：

```keepalived
vrrp_script chk_haproxy {
    script "/usr/bin/systemctl is-active --quiet haproxy"
    interval 2
    fall 3
    rise 2
}

vrrp_instance VI_HAPROXY {
    state MASTER
    interface <HAPROXY_NIC>
    virtual_router_id <VRRP_ROUTER_ID>
    priority 100
    advert_int 1

    authentication {
        auth_type PASS
        auth_pass <VRRP_PASSWORD>
    }

    unicast_src_ip <HAPROXY_01_IP>
    unicast_peer {
        <HAPROXY_02_IP>
    }

    virtual_ipaddress {
        <VIP>/24
    }

    track_script {
        chk_haproxy
    }
}
```

备节点需要修改：

```keepalived
state BACKUP
priority 90
unicast_src_ip <HAPROXY_02_IP>
unicast_peer {
    <HAPROXY_01_IP>
}
```

两台节点保持相同 `virtual_router_id`、认证密码、业务端口和 HAProxy 配置。限制 Keepalived 配置文件权限，并确保 VRRP 流量只允许可信网段访问。

启动和验证：

```bash
sudo systemctl enable --now keepalived
sudo systemctl status keepalived --no-pager
ip address show
```

主节点应持有 `<VIP>`。停止主节点 HAProxy 后，VIP 应漂移到备节点；恢复主节点后，根据抢占策略验证是否回切。

## 11. 可选：MySQL TCP 代理

HAProxy 可以代理 MySQL TCP 流量，但不能代替 MySQL 主从集群管理。

```haproxy
frontend fe_mysql_write
    bind *:13306
    mode tcp
    default_backend be_mysql_write

backend be_mysql_write
    mode tcp
    balance first
    option tcp-check
    tcp-check connect
    server mysql-primary <MYSQL_PRIMARY_IP>:3306 check inter 2s fall 3 rise 2
```

该健康检查只验证 TCP 端口可达，不验证：

- 账号权限是否正确。
- 当前实例是否可写。
- 主从复制是否中断。
- 只读副本延迟是否超过业务阈值。

生产环境应按读写角色拆分 Backend，并由独立集群管理组件负责主库选举和写入口切换。

## 12. 回滚模板

发布前备份：

```bash
sudo cp -a /etc/haproxy/haproxy.cfg \
  /etc/haproxy/haproxy.cfg.bak.$(date +%Y%m%d%H%M%S)
```

需要回滚时：

```bash
sudo cp -a /etc/haproxy/haproxy.cfg.bak.<TIMESTAMP> /etc/haproxy/haproxy.cfg
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
sudo systemctl reload haproxy
curl -I -H 'Host: <DOMAIN>' https://<VIP>/
```

不要在没有确认备份路径的情况下覆盖配置。

## 13. 上线验收清单

- [ ] HAProxy 版本已经记录。
- [ ] 所有 `<占位符>` 已替换，无真实密码进入 Git。
- [ ] `haproxy -c -f /etc/haproxy/haproxy.cfg` 检查通过。
- [ ] 80、443、统计端口只按预期范围开放。
- [ ] 后端健康检查能够反映真实可用性。
- [ ] HTTPS 证书链、域名和到期时间检查通过。
- [ ] 故障节点能够摘除，恢复后能够重新加入。
- [ ] 503、504、502 和证书到期告警已经配置。
- [ ] 日志有轮转，敏感字段不会完整落盘。
- [ ] `reload`、回滚和双机切换已经演练。
- [ ] MySQL TCP 健康检查不会被误认为主从切换能力。
