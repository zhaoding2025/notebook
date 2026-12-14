# uninstall-dashboard.sh
#!/usr/bin/env bash
set -euo pipefail
MANIFEST="${1:-/tmp/dashboard.yaml}"

echo "[1/4] 删除官方 manifest 资源"
if [ -f "$MANIFEST" ]; then
  kubectl delete -f "$MANIFEST" || true
else
  echo "跳过:未找到 $MANIFEST,将用命名空间方式删除"
fi

echo "[2/4] 确保命名空间被删除"
kubectl delete ns kubernetes-dashboard --ignore-not-found

echo "[3/4] 删除 admin-user 相关"
kubectl delete clusterrolebinding admin-user --ignore-not-found
kubectl delete serviceaccount admin-user -n kubernetes-dashboard --ignore-not-found

echo "[4/4] 验证清理结果"
kubectl get ns kubernetes-dashboard 2>&1 | grep -q NotFound && echo "✔ 已彻底删除" || { echo "⚠ 可能还有残留,检查:"; kubectl get all -n kubernetes-dashboard; }

echo "完成"
