一.docker部署jenkins
1.拉取镜像
docker pull docker.m.daocloud.io/jenkins/jenkins:lts-jdk17

2.创建持久化目录
# 创建宿主机目录
sudo mkdir -p /opt/jenkins_home

# 修改权限（Jenkins 容器内默认使用 uid 1000）
sudo chown -R 1000:1000 /opt/jenkins_home

3.启动容器
docker run -d \
  --name jenkins \
  --restart=unless-stopped \
  -p 8080:8080 \
  -p 50000:50000 \
  -v /opt/jenkins_home:/var/jenkins_home \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v $(which docker):/usr/bin/docker \
  -e TZ="Asia/Shanghai" \
  -e JAVA_OPTS="-Xms1g -Xmx2g" \
  172.16.96.100:8080/wolfcode/jenkins:lts-jdk17

4.初始化配置
# 获取管理员密码
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword

# 浏览器访问
# 访问 http://<虚拟机IP>:8080，输入密码，选择“安装推荐的插件”。

# 配置权限
# 进入容器
docker exec -u root -it jenkins bash

# 在容器内执行：将 jenkins 用户加入 docker 组
# 注意：宿主机 docker 组的 GID 通常也是 999，但最好确认一下
groupadd -g $(stat -c '%g' /var/run/docker.sock) docker
usermod -aG docker jenkins

# 退出容器
exit

# 重启容器使权限生效
docker restart jenkins

docker exec -u root -it jenkins bash

# 检查镜像架构
[root@node2 ~]# docker image inspect gitlab/gitlab-ce:19.5.10-ce.0 --format '{{.Architecture}}'   # 应为 arm64
arm64
docker image inspect prom/prometheus:v2.53.0 --format '{{.Os}}/{{.Architecture}}'
# 期望输出 linux/arm64



问题处理
# 1.无法访问外网问题解决
# 临时测试，换成国内公共DNS
echo "nameserver 223.5.5.5" > /etc/resolv.conf

# 测试解析
nslookup www.baidu.com
ping www.baidu.com


# docker 单独配置代理 / DNS
vi /etc/docker/daemon.json
{
  "dns": ["223.5.5.5","114.114.114.114"]
}

# 重启docker
systemctl daemon-reload
systemctl restart docker


# 2.如果push 报 http 私有仓库证书问题（Harbor http），记得在 /etc/docker/daemon.json 加上 insecure-registries：
{
  "insecure-registries": ["172.16.96.100:8080"]
}
bash
systemctl daemon-reload
systemctl restart docker