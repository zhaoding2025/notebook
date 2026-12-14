#!/usr/bin/env bash
# ============================================================
# install-dashboard.sh
# 在一键脚本:master(有污点)+ N 个 node 上部署 Kubernetes Dashboard
# 适用:K8s 1.2x(master 污点 node-role.kubernetes.io/master)
# 用法: sudo bash install-dashboard.sh [版本,默认 v2.7.0]
# ============================================================
set -euo pipefail

VERSION="${1:-v2.7.0}"
NS="kubernetes-dashboard"

echo "=============================================="
echo " 检查 kubectl 与集群连接"
echo "=============================================="
if ! kubectl cluster-info >/dev/null 2>&1; then
  echo "✗ 无法连接集群,请先配置 kubectl 访问。" >&2; exit 1
fi
kubectl version --short 2>/dev/null || kubectl version -o yaml | grep -E "serverVersion|gitVersion"
echo "✔ 集群可连接"
echo

echo "=============================================="
echo " Step 1/6 下载官方 manifest (${VERSION})"
echo "=============================================="
# URL="https://raw.githubusercontent.com/kubernetes/dashboard/${VERSION}/aio/deploy/recommended.yaml"
#if ! curl -fsSL "$URL" -o /tmp/dashboard.yaml; then
#  echo "✗ 下载失败: $URL" >&2; exit 1
#fi
#echo "✔ 已下载 $(wc -l </tmp/dashboard.yaml) 行"
#echo

echo "=============================================="
echo " Step 2/6 应用 manifest 到集群"
echo "=============================================="
kubectl apply -f /tmp/dashboard.yaml
echo

echo "=============================================="
echo " Step 3/6 让 Dashboard 能调度到 master(加容忍)"
echo "=============================================="
MASTER_TAINTS=$(kubectl get node master -o jsonpath='{.spec.taints[*].key}' 2>/dev/null || echo "")
if [ -n "$MASTER_TAINTS" ]; then
  echo "master 污点: $MASTER_TAINTS"
  kubectl -n "$NS" patch deployment kubernetes-dashboard -p '{
    "spec": {
      "template": {
        "spec": {
          "tolerations": [
            {"key": "node-role.kubernetes.io/master", "operator": "Exists", "effect": "NoSchedule"}
          ]
        }
      }
    }
  }' || true
  echo "✔ 已为 Dashboard Deployment 添加对 master 的容忍"
else
  echo "master 无污点,跳过容忍"
fi
echo

echo "=============================================="
echo " Step 4/6 等待 Pod 就绪"
echo "=============================================="
kubectl -n "$NS" wait --for=condition=available deployment/kubernetes-dashboard --timeout=180s \
  || { echo "⚠ 等待超时,查看状态:"; kubectl -n "$NS" get pod; exit 1; }
kubectl -n "$NS" get pod -o wide
echo

echo "=============================================="
echo " Step 5/6 Service 改为 NodePort,取端口"
echo "=============================================="
kubectl -n "$NS" patch svc kubernetes-dashboard -p '{"spec":{"type":"NodePort"}}'
kubectl -n "$NS" get svc
NODEPORT=$(kubectl -n "$NS" get svc kubernetes-dashboard -o jsonpath='{.spec.ports[0].nodePort}')
echo "✔ NodePort 端口: $NODEPORT"
echo

echo "=============================================="
echo " Step 6/6 创建 admin 用户并取得 token"
echo "=============================================="
cat <<'EOF' | kubectl apply -f -
apiVersion: v1
kind: ServiceAccount
metadata:
  name: admin-user
  namespace: kubernetes-dashboard
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: admin-user
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-admin
subjects:
- kind: ServiceAccount
  name: admin-user
  namespace: kubernetes-dashboard
EOF

echo
echo "--- admin token ---"
TOKEN=$(kubectl -n "$NS" create token admin-user 2>/dev/null \
  || kubectl -n "$NS" get secret \
       $(kubectl -n "$NS" get sa admin-user -o jsonpath='{.secrets[0].name}') \
       -o jsonpath='{.data.token}' | base64 -d)
echo "$TOKEN"

echo
echo "=============================================="
echo " 完成!使用方法:"
echo " 浏览器访问: https://<任意节点IP>:${NODEPORT}"
echo "   例如 master: https://<masterIP>:${NODEPORT}"
echo "   NodePort 在所有节点都能访问,所以任何节点IP都行;"
echo " 如果本机就是集群节点可直接开 https://127.0.0.1:${NODEPORT}"
echo " 登录: 选 Token,粘贴上面的 admin token(最上面的 --- admin token --- 之后那串)"
echo ""
echo " 清理下线: kubectl delete ns kubernetes-dashboard; kubectl delete clusterrolebinding admin-user"
echo " 换 Keep-token: 再执行  kubectl -n kubernetes-dashboard create token admin-user"
echo "=============================================="