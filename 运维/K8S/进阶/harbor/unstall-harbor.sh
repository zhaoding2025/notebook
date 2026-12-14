#!/usr/bin/env bash
# ============================================================
# uninstall-harbor.sh
# 卸载 Harbor(arm64 / 通用)
#
# 用法:
#   sudo bash uninstall-harbor.sh                # 停服务 + 删数据(不可恢复)
#   sudo bash uninstall-harbor.sh --keep-data    # 只停服务,保留 data 目录
#   sudo bash uninstall-harbor.sh --rm-images    # 额外删除 goharbor/* 镜像
#   sudo bash uninstall-harbor.sh --rm-docker    # 额外卸载 docker-ce
#
# 环境变量:HARBOR_DIR(默认 /opt/harbor)
# ============================================================
set -uo pipefail

HARBOR_DIR="${HARBOR_DIR:-/opt/harbor}"
DATA_DIR="$HARBOR_DIR/data"

KEEP_DATA=0; RM_IMAGES=0; RM_DOCKER=0
for a in "$@"; do
  case "$a" in
    --keep-data) KEEP_DATA=1 ;;
    --rm-images) RM_IMAGES=1 ;;
    --rm-docker) RM_DOCKER=1 ;;
    -h|--help) sed -n '3,14p' "$0"; exit 0 ;;
  esac
done

log()  { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  ✔ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }

[ "$(id -u)" = "0" ] || { echo "请用 root / sudo 运行"; exit 1; }

log "卸载 Harbor($HARBOR_DIR)  keep_data=$KEEP_DATA"
if [ "$KEEP_DATA" = "0" ]; then
  warn "将删除全部 Harbor 数据:$DATA_DIR  (不可恢复)"
  printf "确认请输入 yes: "; read -r ans
  [ "$ans" = "yes" ] || { echo "已取消"; exit 0; }
fi

log "1/4 停止并移除容器"
if [ -f "$HARBOR_DIR/docker-compose.yml" ]; then
  cd "$HARBOR_DIR"
  if [ "$KEEP_DATA" = "1" ]; then
    docker compose down              # 移除容器/网络,保留 volume 与 data 目录
  else
    docker compose down -v           # 连 volume 一起删
  fi
else
  warn "未找到 docker-compose.yml,直接清理同名容器"
  docker ps -a --filter name=harbor --format '{{.Names}}' | xargs -r docker rm -f
  [ -z "$(docker ps -aq --filter name=harbor)" ] && ok "无残留容器"
fi

log "2/4 清理网络 / 卷"
docker network rm harbor_harbor 2>/dev/null && ok "删除网络 harbor_harbor" || true
for v in harbor_harbor-db harbor_harbor_registry harbor_harbor_redis harbor_harbor_trivy-adapter; do
  docker volume rm "$v" 2>/dev/null && ok "删除卷 $v" || true
done

log "3/4 清理数据与生成物"
if [ "$KEEP_DATA" = "0" ]; then
  rm -rf "$DATA_DIR" "$HARBOR_DIR/common/config" "$HARBOR_DIR/input" "$HARBOR_DIR/docker-compose.yml"
  ok "已删除 $DATA_DIR 及生成配置"
else
  warn "保留 $DATA_DIR 与 $HARBOR_DIR/harbor.yml"
fi
rm -f /etc/profile.d/harbor-env.sh

log "4/4 可选清理"
if [ "$RM_IMAGES" = "1" ]; then
  docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^(goharbor|ghcr\.io/octohelm/harbor)/' \
    | xargs -r docker rmi -f >/dev/null 2>&1 && ok "已删除 Harbor 镜像" || warn "部分镜像仍被占用"
fi

if [ "$RM_DOCKER" = "1" ]; then
  warn "卸载 docker-ce(容器与镜像将全部消失)"
  dnf -y remove docker-ce docker-ce-cli containerd.io docker-compose-plugin docker-buildx-plugin >/dev/null 2>&1 || true
  rm -rf /var/lib/docker /var/lib/containerd /etc/docker
  ok "docker 已卸载"
fi

echo
docker ps -a --format '{{.Names}}' | grep -q harbor && warn "仍有 harbor 容器残留" || ok "无 harbor 容器残留"
echo "Harbor 卸载完成。"
