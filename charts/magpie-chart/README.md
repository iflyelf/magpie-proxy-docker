# Magpie Helm Chart

`magpie + CLIProxyAPI` 统一 AI Agent 模型网关 Helm Chart，采用 Helmfile + 本地固定版本 Chart 管理。

- Chart 源码：`templates/magpie/`
- 固定版本 Chart 包：`charts/magpie-1.0.0.tgz`
- 镜像：`swr.cn-east-3.myhuaweicloud.com/iflyelf/magpie:latest`（同一镜像同时包含 `magpie` 与 `CLIProxyAPI` 二进制）
- 持久化：CephFS 静态 PV / PVC

## 特性

- ✅ **两个 Deployment**：`magpie` 与 `magpie-cliproxyapi` 独立部署、独立扩缩容，共用同一镜像
- ✅ **Helmfile + 本地固定版本 Chart**：`values/_base.yaml.gotmpl` + `values/magpie.yaml.gotmpl`
- ✅ **镜像接入**：默认华为云 SWR 镜像，支持 `MAGPIE_IMAGE_PULL_SECRET` 注入私有库拉取密钥
- ✅ **滚动更新**：两个 Deployment 均使用 `RollingUpdate`（`maxUnavailable: 0`、`maxSurge: 1`）
- ✅ **调度策略**：硬性节点亲和性（Linux + 可配置标签）+ 多副本 Pod 硬反亲和性
- ✅ **安装不等待镜像下载**：Helmfile release 设置 `wait: false`
- ✅ **自动清理**：`helmfile destroy/delete` 强制清理 PVC / PV / VolumeAttachment / 命名空间
- ✅ **生命周期 Hook**：`prepare` 修正旧资源 Helm 归属；`presync` 等待 Terminating 命名空间（最多 300 秒）
- ✅ **AppArmor 兼容**：所有 Pod / 容器设置 `appArmorProfile.type: Unconfined`，保留 `seccompProfile.type: RuntimeDefault`
- ✅ **CephFS 持久化**：静态 PV/PVC，默认根路径 `/k8s/prod/magpie`，magpie 与 cliproxyapi 分别使用子目录
- ✅ **敏感信息脱敏**：密码等敏感配置不写入仓库，通过环境变量或 Kubernetes Secret 注入

## 前置条件

- Kubernetes 1.24+、Helm 3.x、Helmfile 0.150+
- 集群已安装 CephFS CSI（`cephfs.csi.ceph.com`）
- CephFS 中已创建 `csi` 子卷组：

  ```bash
  ceph fs subvolumegroup ls cephfs
  # 不存在时创建
  ceph fs subvolumegroup create cephfs csi
  ```

- 在 CephFS 上提前创建持久化目录（默认根路径 `/k8s/prod/magpie`）：

  ```bash
  mkdir -p /mnt/cephfs/k8s/prod/magpie/magpie
  mkdir -p /mnt/cephfs/k8s/prod/magpie/cliproxyapi
  ```

- 目标节点已打上硬性亲和标签（默认 `application/magpie=true`）：

  ```bash
  kubectl label node <node-name> application/magpie=true
  ```

## 快速部署

```bash
cd /xiaonuo/workspace/docker/magpie-proxy-docker/charts/magpie-chart

# 必填敏感配置（不要写入仓库）
export CLIPROXY_MANAGEMENT_PASSWORD='<强密码>'
export CLIPROXY_PGSTORE_DSN='postgresql://<user>:<url-encoded-password>@10.0.51.88:6000/cliproxyapi'
# 可选：私有镜像拉取密钥
export MAGPIE_IMAGE_PULL_SECRET='swr-secret'

helmfile -f helmfile.yaml.gotmpl -e prod template
helmfile -f helmfile.yaml.gotmpl -e prod diff
helmfile -f helmfile.yaml.gotmpl -e prod sync
```

## CephFS 配置

`values/_base.yaml.gotmpl` 中配置（均支持环境变量覆盖）：

```yaml
cephClusterID: '{{ env "CEPH_CLUSTER_ID" | default "060bc41a-948d-11f1-bac1-0da08ea37022" }}'
cephFSName: '{{ env "CEPH_FS_NAME" | default "cephfs" }}'
cephCSIDriver: '{{ env "CEPH_CSI_DRIVER" | default "cephfs.csi.ceph.com" }}'
cephSecretName: '{{ env "CEPH_SECRET_NAME" | default "csi-cephfs-secret" }}'
cephUserID: '{{ env "CEPH_USER_ID" | default "admin" }}'
cephUserKey: '{{ env "CEPH_USER_KEY" | default "AQCIfXlqHaabIBAA96h9RQ/iG+v7L5Pyi2p8PA==" }}'
cephRootPath: '{{ env "MAGPIE_CEPH_ROOT_PATH" | default "/k8s/prod/magpie" }}'
```

Chart 会创建：

- Secret `csi-cephfs-secret`（可用 `CEPH_SECRET_NAME` 修改名称）
- 静态 PV `pv-magpie-cephfs` 与 PVC `magpie-cephfs`（`ReadWriteMany`）
- magpie 挂载 PVC 子路径 `magpie` 到 `/config`
- cliproxyapi 挂载 PVC 子路径 `cliproxyapi` 到 `/data/cliproxyapi`
  - 配置中的 `oauth.auth-dir` 使用 `/data/cliproxyapi/auths`
  - `WRITABLE_PATH=/data/cliproxyapi`，日志写入 `/data/cliproxyapi/logs`
  - `PGSTORE_LOCAL_PATH=/data/cliproxyapi/pgstore`

## 配置说明

### 环境变量（常用）

| 环境变量 | 说明 | 默认值 |
|---|---|---|
| `MAGPIE_NAMESPACE` | 命名空间 | `magpie` |
| `MAGPIE_RELEASE_NAME` | Release 名称 | `magpie` |
| `MAGPIE_IMAGE_REGISTRY` | 镜像仓库 | `swr.cn-east-3.myhuaweicloud.com/iflyelf` |
| `MAGPIE_IMAGE_REPOSITORY` | 镜像名称 | `magpie` |
| `MAGPIE_IMAGE_TAG` | 镜像标签 | `latest` |
| `MAGPIE_IMAGE_PULL_POLICY` | 拉取策略 | `Always` |
| `MAGPIE_IMAGE_PULL_SECRET` | 私有镜像拉取 Secret | 空 |
| `MAGPIE_REPLICAS` | magpie 副本数 | `1` |
| `CLIPROXY_REPLICAS` | cliproxyapi 副本数 | `1` |
| `MAGPIE_NODE_LABEL_KEY` / `MAGPIE_NODE_LABEL_VALUE` | 硬性节点亲和标签 | `application/magpie` / `true` |
| `MAGPIE_WEB_KEY` | magpie Web UI 固定密钥 | `change-me`（生产必须覆盖） |
| `CLIPROXY_MANAGEMENT_PASSWORD` | CLIProxyAPI 管理密码 | `change-me`（生产必须覆盖） |
| `CLIPROXY_PGSTORE_DSN` | CLIProxyAPI PostgreSQL 完整 DSN（优先） | 空（与密码字段均未设置时使用本地文件存储） |
| `CLIPROXY_PG_HOST` / `CLIPROXY_PG_PORT` | PostgreSQL 主机/端口 | `10.0.51.88` / `6000` |
| `CLIPROXY_PG_DATABASE` / `CLIPROXY_PG_USER` | PostgreSQL 库名/用户 | `cliproxyapi` / `iflyelf` |
| `CLIPROXY_PG_PASSWORD` | PostgreSQL 密码（原始密码，禁止入库；Chart 自动 URL 编码） | 空 |
| `CLIPROXY_PGSTORE_SCHEMA` | PostgreSQL schema | `public` |
| `CEPH_CLUSTER_ID` | Ceph clusterID | 生产默认 |
| `CEPH_FS_NAME` | CephFS 名称 | `cephfs` |
| `CEPH_CSI_DRIVER` | CSI 驱动名 | `cephfs.csi.ceph.com` |
| `CEPH_SECRET_NAME` | CephFS Secret 名称 | `csi-cephfs-secret` |
| `CEPH_USER_ID` / `CEPH_USER_KEY` | Ceph 认证用户与密钥 | 默认值 |
| `MAGPIE_CEPH_ROOT_PATH` | CephFS 根路径 | `/k8s/prod/magpie` |
| `MAGPIE_CEPH_STORAGE` | PVC 容量 | `20Gi` |
| `MAGPIE_CEPH_RECLAIM_POLICY` | PV 回收策略 | `Retain` |

> ⚠️ 请勿把真实密码提交到仓库；部署前通过 `CLIPROXY_MANAGEMENT_PASSWORD`、`CLIPROXY_PGSTORE_DSN` 等环境变量注入，或使用外部 Secret。

### CLIProxyAPI 数据库连接配置

CLIProxyAPI 的 PostgreSQL 存储连接由环境变量 **`PGSTORE_DSN`** 控制（不是 `config.yaml` 字段），
`PGSTORE_SCHEMA` 默认 `public`，`PGSTORE_LOCAL_PATH` 用于本地缓存。

两种配置方式：

1. 直接提供完整 DSN（优先级最高；如密码含特殊字符，DSN 中需自行 URL 编码）：

```bash
export CLIPROXY_PGSTORE_DSN='postgresql://iflyelf:<url-encoded-password>@10.0.51.88:6000/cliproxyapi'
```

2. 推荐：只提供原始密码和连接信息，由 Chart 自动进行 URL 编码并拼装 `PGSTORE_DSN`，无需手动编码：

```bash
export CLIPROXY_PG_HOST=10.0.51.88
export CLIPROXY_PG_PORT=6000
export CLIPROXY_PG_DATABASE=cliproxyapi
export CLIPROXY_PG_USER=iflyelf
export CLIPROXY_PG_PASSWORD='<原始数据库密码>'
export CLIPROXY_PGSTORE_SCHEMA=public
```

> 未设置 `CLIPROXY_PGSTORE_DSN` 且未设置 `CLIPROXY_PG_PASSWORD` 时，CLIProxyAPI 使用本地文件存储（CephFS PVC）。
> 密码不会出现在 ConfigMap / values 默认值中，仅写入 Kubernetes Secret `magpie-cliproxyapi-secret`。

### CLIProxyAPI 默认配置

Chart 默认渲染最小 `config.yaml`（ConfigMap `magpie-cliproxyapi-config`）：

```yaml
config-version: 8
server:
  host: "0.0.0.0"
  port: 8317
management:
  allow-remote: true
oauth:
  auth-dir: "/data/cliproxyapi/auths"
plugins:
  dir: "/data/cliproxyapi/plugins"
observability:
  logs:
    debug: false
    logging-to-file: false
```

## 生命周期与清理

```bash
# 销毁并自动清理 PVC / PV / VolumeAttachment / 命名空间
helmfile -f helmfile.yaml.gotmpl -e prod destroy
```

- `prepare` Hook：修正旧资源 Helm 归属（Deployment / Service / Secret / ConfigMap / PVC / PV）
- `presync` Hook：等待 Terminating 命名空间删除，最多 300 秒
- 当前 Chart 不包含 CronJob 和备份脚本；后续如新增：
  - CronJob 设置 `ttlSecondsAfterFinished: 3600`
  - 备份脚本使用 `EXIT trap` 清理过期备份文件

## Chart 打包与版本更新

```bash
# 本地重新打包（默认，不联网）
bash update-charts.sh

# 指定 Chart 版本并同步 values/_base.yaml.gotmpl
bash update-charts.sh --version 1.0.1

# 从指定 URL 下载 Chart 包（通用下载代理，失败回退直连）
bash update-charts.sh --from-url https://example.com/magpie-1.0.1.tgz

# 仅预览
bash update-charts.sh --dry-run
bash update-charts.sh --local --dry-run
```

## 验证

```bash
helm lint templates/magpie
for env in default dev staging prod; do
  helmfile -f helmfile.yaml.gotmpl -e "$env" template >/dev/null
done
```
