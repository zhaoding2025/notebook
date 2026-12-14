
安装
# 用官方推荐阿里云北京 registry 重新安装 v4.2.0（chart 1.2.3）
helm upgrade --install -n kubesphere-system --create-namespace ks-core \
oci://hub.kubesphere.com.cn/kse/ks-core \
--version 1.2.3 \
--set global.imageRegistry=registry.cn-beijing.aliyuncs.com \
--set extension.imageRegistry=registry.cn-beijing.aliyuncs.com \
--wait --debug


helm upgrade --uninstall -n kubesphere-system --create-namespace ks-core \
oci://hub.kubesphere.com.cn/kse/ks-core \
--version 1.2.3 \
--set global.imageRegistry=registry.cn-beijing.aliyuncs.com \
--set extension.imageRegistry=registry.cn-beijing.aliyuncs.com \
--wait --debug

