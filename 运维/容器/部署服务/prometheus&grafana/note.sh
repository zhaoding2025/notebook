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
