1:下载官方 manifest
# 已下载好 dashboard.yaml
mv dashboard.yaml /tmp/

2.一键部署安装
chmod 777 install-dashboard.sh
bash install-dashboard.sh

3.脚本会输出的提示
浏览器访问: https://<masterIP>:<NodePort端口>
登录:选 Token,粘贴输出的 token
清理: kubectl delete ns kubernetes-dashboard; kubectl delete clusterrolebinding admin-user

4.Dashboard 的 Pod 状态正不正常
kubectl get pod -n kubernetes-dashboard -o wide

5.正确的访问方式
# 1. 打开编辑器,把 type 改为 NodePort 并保存
kubectl -n kubernetes-dashboard edit svc kubernetes-dashboard
#    （把 spec.type 从 ClusterIP 改成 NodePort）

# 2. 确认新端口（3xxxx）
kubectl -n kubernetes-dashboard get svc kubernetes-dashboard
# 看到 443:32768/TCP 之类

# 3. 浏览器访问(用任意节点 IP)
#    https://<任意节点IP>:<上面看到的NodePort端口>

6.创建管理员用户 + 登录 token(Dashboard 要认证)
kubectl apply -f admin-sa.yaml

# 获取 token
kubectl -n kubernetes-dashboard create token admin-user
# 或旧版(如果上面不行):
kubectl -n kubernetes-dashboard get secret \
  $(kubectl -n kubernetes-dashboard get sa admin-user -o jsonpath='{.secrets[0].name}') \
  -o jsonpath='{.data.token}' | base64 -d; echo
浏览器打开 Dashboard 登录页,选 "Token",粘贴 token 即可进入 admin 页面。

[root@master helm]# k describe secrets admin-user-token-xqnzq -n kubernetes-dashboard  # 也可以获取token

7.确认可以访问
kubectl get svc -n kubernetes-dashboard
# master 或 node 的 IP + NodePort 端口
curl -k https://<masterIP>:32517   # 期望是 dashboard 欢迎页(即使证书警告)





删除dashboard
bash uninstall-dashboard.sh /tmp/dashboard.yaml
kubectl delete ns kubernetes-dashboard        # 删所有 dashboard 组件
kubectl delete clusterrolebinding admin-user   # 删我新建的 admin 绑定
