#!/usr/bin/env bash
set -uo pipefail   # 注意：去掉 -e，单个失败不中断整批，方便看哪些源挂了

HARBOR="172.16.96.100:8080"
PROJECT="wolfcode"
PLATFORM="linux/arm64"
MIRROR="m.daocloud.io"          # 国内中转前缀

# 源镜像（docker.io 的显式写全 docker.io/ 前缀，便于统一拼中转地址）
images=(
  "gcr.io/cadvisor/cadvisor:v0.47.2"
  "docker.io/nginx/nginx-prometheus-exporter:1.1.0"
  "registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.13.0"
)

docker login "$HARBOR" || true

for src in "${images[@]}"; do
  pulled="$MIRROR/$src"                 # 真正可拉取的地址
  base="${src##*/}"                     # 取最后一段 name:tag 作为 Harbor 里的镜像名
  dst="$HARBOR/$PROJECT/$base"

  echo ">> pull  $pulled ($PLATFORM)"
  if ! docker pull --platform "$PLATFORM" "$pulled"; then
     echo "!! FAIL pull $src  （跳过，换备用源或稍后重试）"; continue
  fi

  echo ">> tag   -> $dst"
  docker tag "$pulled" "$dst"

  echo ">> push  $dst"
  docker push "$dst" || echo "!! FAIL push $dst"
done
echo "ALL DONE"