#!/usr/bin/env bash
# ============================================================
# install-harbor-arm64.sh
# 在 arm64(aarch64)Linux 上部署 Harbor(纯 HTTP,学习/内网用)
#
# 背景:官方 arm64 离线包不存在、Docker Hub 常被墙,
#       因此使用 ghcr.io/octohelm/harbor 的 arm64 重建镜像。
#
# 前置:镜像已导入并 retag 成 goharbor/*:<版本>
#       (脚本会检查,缺失时尝试自动从 /opt 下的 tgz 导入)
#
# 用法:
#   sudo bash install-harbor-arm64.sh                 # 默认 v2.10.1
#   sudo bash install-harbor-arm64.sh v2.10.1
#   sudo HARBOR_HOST=192.168.1.10 HARBOR_HTTP_PORT=8080 \
#        HARBOR_ADMIN_PASSWORD=Harbor12345 bash install-harbor-arm64.sh
#
# 已存在可用安装时默认拒绝执行,使用 FORCE=1 强制重装(会清数据)。
# ============================================================
set -euo pipefail

V="${1:-v2.10.1}"
HARBOR_DIR="${HARBOR_DIR:-/opt/harbor}"
DATA_DIR="$HARBOR_DIR/data"
CONF_DIR="$HARBOR_DIR/common/config"
HOST_IP="${HARBOR_HOST:-$(hostname -I 2>/dev/null | awk '{print $1}')}"
HTTP_PORT="${HARBOR_HTTP_PORT:-8080}"
ADMIN_PW="${HARBOR_ADMIN_PASSWORD:-Harbor12345}"

# Harbor 各容器实际运行 uid(arm64 重建镜像与官方 x86 不同!)
UID_DB=999        # postgres / redis
UID_HARBOR=10000  # core / jobservice / registry / registryctl

IMG_LIST="prepare harbor-core harbor-db harbor-log harbor-jobservice harbor-portal harbor-registryctl nginx-photon registry-photon redis-photon"

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  ✔ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31m  ✘ %s\033[0m\n' "$*"; exit 1; }

# ---------------------------------------------------------------- 0. 预检
log "0/8 环境预检"
[ "$(id -u)" = "0" ] || fail "请用 root / sudo 运行"
command -v docker >/dev/null || fail "未安装 docker"
docker compose version >/dev/null 2>&1 || fail "未安装 docker compose v2"
ARCH=$(uname -m)
case "$ARCH" in
  aarch64|arm64) ok "架构 $ARCH" ;;
  *) warn "当前架构是 $ARCH,本脚本针对 arm64;镜像可能是 arm64,继续可能有风险" ;;
esac
[ -n "$HOST_IP" ] || fail "无法自动获取本机 IP,请用 HARBOR_HOST=x.x.x.x 指定"
ok "docker $(docker version --format '{{.Server.Version}}'), compose OK, host=$HOST_IP:$HTTP_PORT"

if [ -z "${FORCE:-}" ] && docker ps --format '{{.Names}}' 2>/dev/null | grep -q '^harbor-core$'; then
  fail "检测到已在运行 Harbor。重装请加 FORCE=1(会清空数据),或先执行卸载"
fi

# ---------------------------------------------------------------- 1. 镜像检查
log "1/8 检查本地镜像(goharbor/*:$V)"
MISSING=""
for i in $IMG_LIST; do
  docker image inspect "goharbor/$i:$V" >/dev/null 2>&1 || MISSING="$MISSING $i"
done

if [ -n "$MISSING" ]; then
  warn "缺少镜像:$MISSING"
  TGZ=$(ls -1 /opt/harbor-arm64-*.tgz /opt/harbor-images-*.tgz 2>/dev/null | head -1 || true)
  if [ -n "$TGZ" ]; then
    log "发现镜像包 $TGZ,导入中(octohelm 命名 → retag 为 goharbor)"
    TMPD=$(mktemp -d); tar xzf "$TGZ" -C "$TMPD"
    for f in "$TMPD"/*.save "$TMPD"/*.tar; do
      [ -f "$f" ] || continue
      docker load -i "$f" >/dev/null
    done
    rm -rf "$TMPD"
    for i in $IMG_LIST; do
      docker tag "ghcr.io/octohelm/harbor/$i:$V" "goharbor/$i:$V" 2>/dev/null || true
    done
    MISSING=""
    for i in $IMG_LIST; do
      docker image inspect "goharbor/$i:$V" >/dev/null 2>&1 || MISSING="$MISSING $i"
    done
  fi
  [ -n "$MISSING" ] && fail "仍缺少镜像:$MISSING
  请先在有网机器上:
    nerdctl -n k8s.io pull --platform=linux/arm64 ghcr.io/octohelm/harbor/<name>:$V
    nerdctl -n k8s.io save --platform=linux/arm64 ghcr.io/octohelm/harbor/<name>:$V -o harbor-<name>-$V.save
    tar czf /opt/harbor-arm64-$V.tgz harbor-*.save ; scp 到本机 /opt/"
  ok "镜像齐全"
else
  ok "镜像齐全"
fi
# 架构校验,防止再出现 amd64 exec format error
BAD=$(docker image inspect "goharbor/prepare:$V" --format '{{.Architecture}}')
[ "$BAD" = "arm64" ] && ok "prepare 镜像架构 arm64" \
  || fail "prepare 镜像是 $BAD,不是 arm64,请重新导入 arm64 版本"

# ---------------------------------------------------------------- 2. 仓库信任
log "2/8 配置 insecure-registries(HTTP 仓库必需)"
python3 - "$HOST_IP:$HTTP_PORT" <<'PY'
import json,os,sys
reg=sys.argv[1]; p='/etc/docker/daemon.json'
d={}
if os.path.exists(p) and os.path.getsize(p)>0:
    try: d=json.load(open(p))
    except Exception: d={}
lst=d.setdefault('insecure-registries',[])
if reg not in lst: lst.append(reg)
json.dump(d,open(p,'w'),indent=2)
print(json.dumps(d,indent=2))
PY
systemctl restart docker
sleep 3
docker info 2>/dev/null | grep -q "$HOST_IP:$HTTP_PORT" && ok "insecure-registries 已生效" \
  || warn "未在 docker info 中看到该仓库,请检查 /etc/docker/daemon.json"

# ---------------------------------------------------------------- 3. 目录
log "3/8 准备目录"
mkdir -p "$HARBOR_DIR"/{input,data} "$CONF_DIR"
ok "$HARBOR_DIR 就绪"

# ---------------------------------------------------------------- 4. harbor.yml
log "4/8 生成 harbor.yml(纯 HTTP,端口 $HTTP_PORT)"
YML="$HARBOR_DIR/harbor.yml"
TMPL=""
for c in /opt/harbor-src/make/harbor.yml.tmpl "$HARBOR_DIR/harbor.yml.tmpl"; do
  [ -f "$c" ] && { TMPL="$c"; break; }
done

if [ -n "$TMPL" ]; then
  cp -f "$TMPL" "$YML"
  # ① 注释掉整个 https 段(否则 http/https 端口冲突)
  awk '
    /^https:/ {inb=1; print "#" $0; next}
    inb && /^[^ #]/ {inb=0}
    inb {print "#" $0; next}
    {print}
  ' "$YML" > "$YML.t" && mv "$YML.t" "$YML"
  # ② 只改 http 段端口
  awk -v p="$HTTP_PORT" '
    /^http:/ {inh=1; print; next}
    inh && /^[^ #]/ {inh=0}
    inh && /^  port:/ {sub(/port:.*/, "port: " p); inh=0}
    {print}
  ' "$YML" > "$YML.t" && mv "$YML.t" "$YML"
  sed -i "s/^hostname: .*/hostname: $HOST_IP/" "$YML"
  sed -i "s|^data_volume: .*|data_volume: $DATA_DIR|" "$YML"
  sed -i "s|^# *external_url:.*|external_url: http://$HOST_IP:$HTTP_PORT|" "$YML"
  ok "基于模板生成:$TMPL"
else
  warn "未找到 harbor.yml.tmpl,写入精简配置(若 prepare 校验失败请提供 tmpl)"
  cat > "$YML" <<YAML
hostname: $HOST_IP
http:
  port: $HTTP_PORT
harbor_admin_password: $ADMIN_PW
data_volume: $DATA_DIR
log:
  level: info
  local:
    rotate_count: 50
    rotate_size: 200M
YAML
fi

grep -q '^harbor_admin_password:' "$YML" \
  || echo "harbor_admin_password: $ADMIN_PW" >> "$YML"
grep -nE '^hostname:|^  port:|^#https:|^data_volume:|^harbor_admin_password' "$YML"

# ---------------------------------------------------------------- 5. prepare
log "5/8 运行 prepare 镜像生成 docker-compose.yml 与配置"
cp -f "$YML" "$HARBOR_DIR/input/harbor.yml"
docker run --rm \
  -v "$HARBOR_DIR/input:/input" \
  -v "$DATA_DIR:$DATA_DIR" \
  -v "$HARBOR_DIR:/compose_location" \
  -v "$CONF_DIR:/config" \
  -v /:/hostfs --privileged \
  "goharbor/prepare:$V" prepare

[ -f "$HARBOR_DIR/docker-compose.yml" ] || fail "未生成 docker-compose.yml"
sed -i '/^version:/d' "$HARBOR_DIR/docker-compose.yml"   # 去掉 obsolete 警告
ok "compose 已生成"
grep -m3 'image:' "$HARBOR_DIR/docker-compose.yml"

# ---------------------------------------------------------------- 6. 关键修复
log "6/8 修复密钥文件(本脚本最核心的一步)"
PK="$DATA_DIR/secret/core/private_key.pem"
SK="$DATA_DIR/secret/keys/secretkey"
mkdir -p "$DATA_DIR/secret/core" "$DATA_DIR/secret/keys"

# 6.1 private_key.pem:不能是目录;不能是 PKCS#8
if [ -d "$PK" ]; then rm -rf "$PK"; warn "删除被 Docker 建成目录的 private_key.pem"; fi
if [ ! -f "$PK" ]; then
  if [ -f "$DATA_DIR/secret/keys/private_key.pem" ]; then
    cp -f "$DATA_DIR/secret/keys/private_key.pem" "$PK"; ok "从 secret/keys 复制私钥"
  else
    openssl genrsa -traditional -out "$PK" 4096 2>/dev/null || openssl genrsa -out "$PK" 4096
    ok "openssl 生成私钥"
  fi
fi
if ! head -1 "$PK" | grep -q 'BEGIN RSA PRIVATE KEY'; then
  openssl rsa -in "$PK" -traditional -out "$PK.pkcs1" 2>/dev/null \
    || openssl rsa -in "$PK" -out "$PK.pkcs1"
  mv -f "$PK.pkcs1" "$PK"
  ok "私钥已由 PKCS#8 转为 PKCS#1"
fi
head -1 "$PK" | grep -q 'BEGIN RSA PRIVATE KEY' \
  || fail "私钥格式仍不是 BEGIN RSA PRIVATE KEY,请检查 openssl 版本"
ok "private_key.pem: $(head -1 "$PK")"

# 6.2 secretkey:不能是目录
if [ -d "$SK" ]; then chmod 755 "$SK" 2>/dev/null || true; rm -rf "$SK"; warn "删除被建成目录的 secretkey"; fi
if [ ! -f "$SK" ]; then
  head -c 16 /dev/urandom | base64 > "$SK"; ok "生成 secretkey"
fi
ok "secretkey: $(wc -c < "$SK") 字节"

# 6.3 属主/权限(arm64 镜像以 999 / 10000 运行)
for d in database redis; do [ -d "$DATA_DIR/$d" ] && chown -R "$UID_DB:$UID_DB" "$DATA_DIR/$d"; done
for d in registry job_logs ca_download secret; do [ -d "$DATA_DIR/$d" ] && chown -R "$UID_HARBOR:$UID_HARBOR" "$DATA_DIR/$d"; done
chmod -R 775 "$DATA_DIR"
chmod 644 "$PK" "$SK"
ok "属主已按 uid 修正"

# ---------------------------------------------------------------- 7. 启动
log "7/8 启动 Harbor"
cd "$HARBOR_DIR"
docker compose up -d --force-recreate

printf '  等待 core 健康'
for i in $(seq 1 60); do
  st=$(docker inspect -f '{{.State.Health.Status}}' harbor-core 2>/dev/null || echo none)
  [ "$st" = "healthy" ] && { echo; ok "harbor-core healthy"; break; }
  printf '.'; sleep 5
  [ "$i" = "60" ] && { echo; docker compose ps -a; docker compose logs --tail=30 core; fail "core 未在 5 分钟内 healthy"; }
done

# ---------------------------------------------------------------- 8. 验收
log "8/8 验收"
TOKEN_URL="http://$HOST_IP:$HTTP_PORT/service/token?service=harbor-registry&scope=repository:library/probe:pull,push"
CODE=""
for i in $(seq 1 20); do
  CODE=$(curl -s -o /dev/null -w '%{http_code}' -u "admin:$ADMIN_PW" "$TOKEN_URL" || true)
  [ "$CODE" = "200" ] && break
  sleep 5
done
[ "$CODE" = "200" ] && ok "token 端点 200(登录链路正常)" \
  || { docker compose logs --tail=30 core; fail "token 端点返回 $CODE,请查看上方 core 日志"; }

# 建默认公开项目(409 = 已存在,忽略)
curl -s -u "admin:$ADMIN_PW" -X POST "http://$HOST_IP:$HTTP_PORT/api/v2.0/projects" \
  -H "Content-Type: application/json" \
  -d '{"project_name":"library","public":true}' -o /dev/null || true

cat <<DONE

============================================================
 ✅ Harbor 部署完成(HTTP,$V,arm64)
------------------------------------------------------------
 控制台 : http://$HOST_IP:$HTTP_PORT
 账号   : admin
 密码   : $ADMIN_PW
 数据   : $DATA_DIR
 配置   : $HARBOR_DIR/harbor.yml
 状态   : cd $HARBOR_DIR && docker compose ps
 日志   : cd $HARBOR_DIR && docker compose logs -f --tail=50 core

 推送示例
   docker login $HOST_IP:$HTTP_PORT -u admin
   docker tag myimg:1.0 $HOST_IP:$HTTP_PORT/library/myimg:1.0
   docker push  $HOST_IP:$HTTP_PORT/library/myimg:1.0

 其他客户端要推拉,需在各自 /etc/docker/daemon.json 加
   "insecure-registries": ["$HOST_IP:$HTTP_PORT"]
 然后 systemctl restart docker

 ⚠ 注意
   * 不要再单独跑 prepare:它会重新挂载,可能把
     $DATA_DIR/secret/core/private_key.pem 再次变成目录
   * 重启只需 cd $HARBOR_DIR && docker compose up -d
   * 改 admin 密码只有在数据库首次初始化时生效
   * 卸载:sudo bash uninstall-harbor.sh
============================================================
DONE
