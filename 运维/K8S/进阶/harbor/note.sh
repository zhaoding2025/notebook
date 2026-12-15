# 登录harbor仓库
[root@node2 ~]# docker login 172.16.96.100:8080 -u admin -p Harbor12345

# 查询pod信息
[root@node2 ~]# docker ps |grep 5b2dm
919d5287864d   2bd2f120cd5a                                                    "/docker-entrypoint.…"   2 minutes ago   Up 2 minutes             k8s_nginx_nginx-deployment-595ccdb98f-5b2dm_default_fcf027f2-8aee-4bf5-b48e-d8408f0418e7_0
bf93bc71f9db   registry.cn-hangzhou.aliyuncs.com/google_containers/pause:3.6   "/pause"                 2 minutes ago   Up 2 minutes             k8s_POD_nginx-deployment-595ccdb98f-5b2dm_default_fcf027f2-8aee-4bf5-b48e-d8408f0418e7_0

# 查询镜像信息
[root@node2 ~]# docker images|grep 2bd2f120cd5a
WARNING: This output is designed for human readability. For machine-readable output, please use --format.
172.16.96.100:8080/wolfcode/nginx:1211                                   2bd2f120cd5a        191MB             0B        

# # 1. 把容器提交成新镜像
[root@node2 ~]# docker commit 919d5287864d nginx-modified:v1
sha256:f12145babc2bf1fa602e7f0e494650e524d152721122bb9297690007c1ca1dd4

# 查询保存后的镜像
[root@node2 ~]# docker images|grep nginx-mod
WARNING: This output is designed for human readability. For machine-readable output, please use --format.
nginx-modified:v1                                                        f12145babc2b        191MB             0B        

# 2. 登录 harbor
[root@node2 ~]# docker login 172.16.96.100:8080 -u admin -p Harbor12345
WARNING! Using --password via the CLI is insecure. Use --password-stdin.

WARNING! Your credentials are stored unencrypted in '/root/.docker/config.json'.
Configure a credential helper to remove this warning. See
https://docs.docker.com/go/credential-store/

Login Succeeded
# 3. 打标签
[root@node2 ~]# docker tag nginx-modified:v1 172.16.96.100:8080/wolfcode/nginx-modified:v1

# 4. 推送
[root@node2 ~]# docker push 172.16.96.100:8080/wolfcode/nginx-modified:v1





跨机器迁移完整流程：原机器导出 → 传到目标机器 → 目标机器 load 加载 → 打 harbor 标签 → 推送到 harbor
① 在【源机器 node2】导出 tar
# 导出镜像（镜像ID 2bd2f120cd5a）
docker save -o nginx.tar 2bd2f120cd5a

② 把 tar 包传到目标机器
# scp 示例
scp nginx.tar root@目标机器IP:/root/

③ 在【目标机器】加载镜像
# 加载
docker load -i nginx.tar

# 加载完成后验证，能看到这个镜像
docker images

④ 目标机器登录 Harbor + 打 tag + push
# 登录你的harbor
docker login 你的harbor地址

# 打标签（格式：harbor地址/项目名/镜像名:版本）
docker tag 2bd2f120cd5a 你的harbor地址/library/nginx:v1

# 推送
docker push 你的harbor地址/library/nginx:v1


http://172.16.96.201:8080/   #jenkins
http://172.16.96.100:8080/   #harbor
