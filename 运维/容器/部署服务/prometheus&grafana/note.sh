0.确认环境
uname -m                      # 应为 aarch64 (或 arm64)
docker version
docker compose version        # 没有的话装 docker-compose-plugin
free -h; df -h /var/lib/docker


1.获取arm64镜像
docker pull --platform linux/arm64 prom/prometheus:v2.53.0
docker pull --platform linux/arm64 grafana/grafana:11.1.0
docker pull --platform linux/arm64 prom/node-exporter:v1.8.1   # 可选，采集主机指标


2.把镜像推入Harbor
    docker image inspect prom/prometheus:v2.53.0 --format '{{.Architecture}}'
    docker image inspect prom/node-exporter:v1.8.1  --format '{{.Architecture}}'
    docker image inspect grafana/grafana:11.1.0  --format '{{.Architecture}}'
    docker login 172.16.96.100:8080 -u admin -p Harbor12345

    docker tag ff3ce1812de1 172.16.96.100:8080/wolfcode/prometheus:v2.53.0
    docker push 172.16.96.100:8080/wolfcode/prometheus:v2.53.0
    docker tag 75954a939881 172.16.96.100:8080/wolfcode/node-exporter:v1.8.1
    docker push 172.16.96.100:8080/wolfcode/node-exporter:v1.8.1
    docker tag 50ddbc423778 172.16.96.100:8080/wolfcode/grafana:11.1.0
    docker push 172.16.96.100:8080/wolfcode/grafana:11.1.0

# 参考： Docker 信任 Harbor 仓库。
sudo cp harbor-ca.crt /usr/local/share/ca-certificates/harbor.crt
sudo update-ca-certificates
sudo systemctl restart docker
docker login harbor.example.com


3.准备目录与配置
sudo mkdir -p /opt/monitoring/prometheus
# /opt/monitoring/prometheus/prometheus.yml：
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['prometheus:9090']        # 同一 compose 网络内用服务名

  - job_name: node
    static_configs:
      - targets: ['node-exporter:9100']     # 若部署了 node-exporter

4.编写 docker-compose 并启动
# /opt/monitoring/docker-compose.yml（把 harbor.example.com 换成你的 Harbor 域名）：

services:
  prometheus:
    image: harbor.example.com/monitoring/prometheus:v2.53.0
    container_name: prometheus
    restart: unless-stopped
    command:
      - --config.file=/etc/prometheus/prometheus.yml
      - --storage.tsdb.path=/prometheus
      - --storage.tsdb.retention.time=15d
      - --web.enable-lifecycle
    volumes:
      - ./prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prom-data:/prometheus
    ports:
      - "9090:9090"
    networks: [monitoring]

  grafana:
    image: harbor.example.com/monitoring/grafana:11.1.0
    container_name: grafana
    restart: unless-stopped
    environment:
      GF_SECURITY_ADMIN_USER: admin
      GF_SECURITY_ADMIN_PASSWORD: "ChangeMe_123"
      GF_USERS_ALLOW_SIGN_UP: "false"
    volumes:
      - grafana-data:/var/lib/grafana
    ports:
      - "3000:3000"
    depends_on: [prometheus]
    networks: [monitoring]

  node-exporter:
    image: harbor.example.com/monitoring/node-exporter:v1.8.1
    container_name: node-exporter
    restart: unless-stopped
    command:
      - --path.procfs=/host/proc
      - --path.sysfs=/host/sys
      - --path.rootfs=/rootfs
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    networks: [monitoring]

volumes:
  prom-data:
  grafana-data:

networks:
  monitoring:
    driver: bridge

# 注意：数据目录使用命名卷，可以避免官方镜像中 UID 65534（Prometheus）和 UID 472（Grafana）的权限问题；如果你坚持使用 bind mount，就需要分别执行 chown
cd /opt/monitoring
docker compose up -d
docker compose ps


5.验证
curl -s http://127.0.0.1:9090/-/ready          # Prometheus is Ready.
curl -s http://127.0.0.1:3000/api/health        # {"database":"ok",...}
docker logs --tail 50 prometheus

# 浏览器访问：
# Prometheus: http://<虚拟机IP>:9090 → Status → Targets 应全部 UP
# Grafana: http://<虚拟机IP>:3000，admin / ChangeMe_123
# Connections → Data sources → 添加 Prometheus → URL 填 http://prometheus:9090（容器网络内）→ Save & Test
# Dashboards → Import → 1860（Node Exporter Full）或 3662

6. 网络与防火墙
sudo ufw allow 9090/tcp
sudo ufw allow 3000/tcp
ip -4 addr show | grep inet





二.监控独立节点
步骤:
 在 node1、node2 上运行 node_exporter → 在 Prometheus 中添加抓取目标 → 在 Grafana 中导入看板。
1.确认连通性
# node1/node2 的 IP，假设为 192.168.1.101 / 192.168.1.102
ping -c 2 192.168.1.101
nc -zv 192.168.1.101 9100   # 此时应失败，装完 exporter 后再测

2.在 node1、node2 上部署 node_exporter
在 node1、node2 上创建 /opt/node-exporter/docker-compose.yml
[root@node2 node-exporter]# cat docker-compose.yml 
services:
  node-exporter:
    image: 172.16.96.100:8080/wolfcode/node-exporter:v1.8.1
    container_name: node-exporter
    restart: unless-stopped
    network_mode: host          # 关键：让 9100 直接暴露在节点上
    pid: host                   # 让进程指标对应宿主机的 PID 命名空间，指标更准确
    command:
      - --path.procfs=/host/proc
      - --path.sysfs=/host/sys
      - --path.rootfs=/rootfs
      - --collector.systemd
      - --collector.processes
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro,rslave
      - /run/systemd/private:/run/systemd/private:ro  # 若启用 systemd collector

3.开放防火墙
[root@node2 node-exporter]# sudo firewall-cmd --permanent --add-port=9100/tcp && sudo firewall-cmd --reload

4. 在 Prometheus 中添加抓取目标
# 编辑 /opt/monitoring/prometheus/prometheus.yml，增加一个 job（放在 scrape_configs 下，与已有的 job 同级）：
scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['prometheus:9090']

  - job_name: node
    scrape_interval: 15s
    metrics_path: /metrics
    static_configs:
      - targets: ['192.168.1.101:9100']
        labels:
          instance_name: node1
          env: prod
      - targets: ['192.168.1.102:9100']
        labels:
          instance_name: node2
          env: prod

5.重启服务
[root@node1 monitoring]# cd /opt/monitoring && docker compose restart prometheus

6.验证抓取结果
# 浏览器打开 http://<PrometheusIP>:9090：

# Status → Targets：应该出现 node (2/2 up)，两个目标的 State 都是 UP，Last scrape 在几十秒内。
# Graph 中输入 up{job="node"}，执行后应该看到两个值为 1 的时间序列。

7.在 Grafana 中导入看板
# 登录 Grafana → Dashboards → New → Import。
# 输入 Dashboard ID 1860（Node Exporter Full）→ Load。
# Data source 选择你已有的 Prometheus → Import。
# 打开看板，在顶部变量 instance 中选择 node1 或 node2 的 IP:9100（如果之前加了 instance_name 标签，可以自己改 dashboard 变量用 label_values(up{job="node"}, instance_name) 来按名字选，更直观）。



三.为这两个节点添加告警规则
# /opt/monitoring/prometheus/rules/node.yml（如果还没有 rules 目录，先创建，并在 prometheus.yml 中添加 rule_files: ['/etc/prometheus/rules/*.yml']，同时挂载目录）：
groups:
  - name: node
    rules:
      - alert: NodeDown
        expr: up{job="node"} == 0
        for: 1m
        labels: {severity: critical}
        annotations:
          summary: "节点 {{ $labels.instance_name }} ({{ $labels.instance }}) 失联"

      - alert: NodeHighCpu
        expr: 100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 85
        for: 5m
        labels: {severity: warning}
        annotations:
          summary: "{{ $labels.instance_name }} CPU 使用率 {{ $value | printf \"%.1f\" }}%"

      - alert: NodeDiskWillFill
        expr: predict_linear(node_filesystem_avail_bytes{mountpoint="/",fstype!~"tmpfs|overlay|squashfs"}[6h], 4*3600) < 0
        for: 10m
        labels: {severity: warning}
        annotations:
          summary: "{{ $labels.instance_name }} 磁盘预计 4 小时内写满"

1.确认当前容器内确实没有该目录
cd /opt/monitoring
docker inspect prometheus --format '{{json .Mounts}}' | python3 -m json.tool
docker exec prometheus ls -l /etc/prometheus/

docker run --rm -v /opt/monitoring/prometheus:/etc/prometheus \
  --entrypoint promtool \
  172.16.96.100:8080/wolfcode/prometheus:v2.53.0 \
  check rules /etc/prometheus/rules/node.yml

2.查看并修改 compose
cat -n /opt/monitoring/docker-compose.yml

只改 prometheus 这一段，在 volumes: 列表里加一行。修改后应类似：
  prometheus:
    image: 172.16.96.100:8080/wolfcode/prometheus:v2.53.0
    container_name: prometheus
    restart: unless-stopped
    command:
      - --config.file=/etc/prometheus/prometheus.yml
      - --storage.tsdb.path=/prometheus
      - --storage.tsdb.retention.time=15d
      - --web.enable-lifecycle
    volumes:
      - ./prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - ./prometheus/rules:/etc/prometheus/rules:ro      # ← 新增这一行，缩进对齐上面一行
      - prom-data:/prometheus

3.确认 prometheus.yml 里声明了 rule_files
grep -n -A3 rule_files /opt/monitoring/prometheus/prometheus.yml

# 如果没有，就在 prometheus.yml 的顶层（与 global:、scrape_configs: 同级，不要缩进到 scrape_configs 里面）加：
rule_files:
  - /etc/prometheus/rules/*.yml

4.重建容器
cd /opt/monitoring
docker compose config >/dev/null && echo "compose 语法 OK"
docker compose up -d prometheus

5.验证
# 文件到了容器里
docker exec prometheus ls -l /etc/prometheus/rules/

# 语法校验通过
docker exec prometheus promtool check rules /etc/prometheus/rules/node.yml
docker exec prometheus promtool check config /etc/prometheus/prometheus.yml

# 热加载并确认规则已注册
curl -i -X POST http://127.0.0.1:9090/-/reload
curl -s http://127.0.0.1:9090/api/v1/rules | python3 -m json.tool


# /api/v1/rules 里出现 "group": "node" 和 NodeDown / NodeHighCpu / NodeDiskWillFill 三条，才算真正生效。也可以打开 http://<IP>:9090 → Status → Rules 查看


四.监控docker容器
1.拉取镜像
bash sync-images.sh

2.容器资源层: cAdvisor
# 在 node1、node2 的 /opt/monitoring/docker-compose.yml 里各加一个服务：
  cadvisor:
    image: 172.16.96.100:8080/wolfcode/cadvisor:v0.47.2
    container_name: cadvisor
    restart: unless-stopped
    privileged: true
    devices:
      - /dev/kmsg
    command:
      - --docker_only=true              # 只看 Docker 容器，忽略系统 cgroup
      - --housekeeping_interval=15s
      - --store_container_labels=false  # 降低标签基数（重要）
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
      - /dev/disk/:/dev/disk:ro
    ports:
      - "8080:8080"
    networks: [monitoring]

cd /opt/monitoring && docker compose up -d cadvisor
curl -s http://127.0.0.1:8080/metrics | grep -c '^container_'

3.Prometheus 侧新增 job
# 在 /opt/monitoring/prometheus/prometheus.yml 的 scrape_configs 里追加：
  - job_name: cadvisor
    scrape_interval: 15s
    scrape_timeout: 10s
    static_configs:
      - targets: ['172.16.96.101:8080']
        labels: {instance_name: node1, env: prod}
      - targets: ['172.16.96.102:8080']
        labels: {instance_name: node2, env: prod}

  - job_name: myapp
    metrics_path: /metrics
    static_configs:
      - targets: ['172.16.96.101:8000']
        labels: {app: myapp, env: prod}

  - job_name: nginx-exporter
    static_configs:
      - targets: ['172.16.96.101:9113']
        labels: {app: nginx-docker, env: prod}

docker compose -f /opt/monitoring/docker-compose.yml restart prometheus   # 或 curl -X POST .../reload

4.Grafana看板
# Docker 容器资源（cAdvisor）	14282 或 193


