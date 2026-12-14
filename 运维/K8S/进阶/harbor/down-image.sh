v=v2.10.1
s="harbor-exporter redis-photon trivy-adapter-photon harbor-registryctl registry-photon nginx-photon harbor-log harbor-jobservice harbor-core harbor-portal harbor-db prepare"
for i in $s; do
nerdctl -n k8s.io pull  --platform=linux/arm64  ghcr.io/octohelm/harbor/$i:$v
nerdctl -n k8s.io save --platform=linux/arm64 ghcr.io/octohelm/harbor/$i:$v  -o     harbor-$i-$v.save
done

tar czfv ../harbor-images-arm64-$v.tgz harbor-*-${v}.save
ls -alh ../harbor-images-arm64-$v.tgz

wget -c https://github.com/goharbor/harbor/releases/download/$v/harbor-online-installer-${v}.tgz

--------------------
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-exporter:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/redis-photon:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/trivy-adapter-photon:v2.9.0    
#nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/notary-server-photon:v2.9.0    
#nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/notary-signer-photon:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-registryctl:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/registry-photon:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/nginx-photon:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-log:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-jobservice:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-core:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-portal:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/harbor-db:v2.9.0    
nerdctl -n k8s.io pull --platform=linux/amd64,linux/arm64  ghcr.io/octohelm/harbor/prepare:v2.9.0    


nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-core:v2.9.0             -o     harbor-harbor-core-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-db:v2.9.0               -o     harbor-harbor-db-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-exporter:v2.9.0         -o     harbor-harbor-exporter-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-jobservice:v2.9.0       -o     harbor-harbor-jobservice-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-log:v2.9.0              -o     harbor-harbor-log-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-portal:v2.9.0           -o     harbor-harbor-portal-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/harbor-registryctl:v2.9.0      -o     harbor-harbor-registryctl-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/nginx-photon:v2.9.0            -o     harbor-nginx-photon-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/prepare:v2.9.0                 -o     harbor-prepare-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/redis-photon:v2.9.0            -o     harbor-redis-photon-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/registry-photon:v2.9.0         -o     harbor-registry-photo-v2.9.0.save
nerdctl -n k8s.io save --platform=linux/amd64,linux/arm64 ghcr.io/octohelm/harbor/trivy-adapter-photon:v2.9.0    -o     harbor-trivy-adapter-photon-v2.9.0.save

tar czfv ../harbor-images-save-amd64-arm64.tgz harbor-*
ls -alh ../harbor-images-save-amd64-arm64.tgz 
-rw-r--r-- 1 root root 1.6G Sep 27 11:17 ../harbor-images-save-amd64-arm64.tgz

wget -c https://github.com/goharbor/harbor/releases/download/v2.9.0/harbor-online-installer-v2.9.0.tgz


