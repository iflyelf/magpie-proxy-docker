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
- ✅ **直接主机暴露**：默认 `hostNetwork: true`、`hostPID: true`、`hostIPC: true`、特权容器（`privileged: true` + `capabilities.add: [ALL]`），端口 `3425/3430/8317` 直接监听宿主机；Service 作为集群内稳定访问入口，支持 `port/targetPort/nodePort/portName/listenOnAllInterfaces` 配置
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
export CLIPROXY_PG_PASSWORD='<原始数据库密码>'   # Chart 自动 URL 编码并拼装 PGSTORE_DSN
# 可选：私有镜像拉取密钥
export MAGPIE_IMAGE_PULL_SECRET='swr-secret'

helmfile -f helmfile.yaml.gotmpl -e prod template
helmfile -f helmfile.yaml.gotmpl -e prod diff
helmfile -f helmfile.yaml.gotmpl -e prod sync
```

## 直接主机暴露端口说明

为兼容 magpie / CLIProxyAPI 的宿主机特权运行方式，Chart 默认：

```yaml
hostNetwork: true   # 直接使用宿主机网络，3425/3430/8317 端口直接监听宿主机
hostPID: true       # 共享宿主机进程命名空间
hostIPC: true       # 共享宿主机 IPC 命名空间
```

并且 Pod/容器安全上下文为：

```yaml
securityContext:
  runAsUser: 0
  runAsGroup: 0
  fsGroup: 0
  runAsNonRoot: false
containerSecurityContext:
  allowPrivilegeEscalation: true
  privileged: true
  runAsUser: 0
  capabilities:
    add: [ALL]
    drop: []
```

> ⚠️ 直接主机暴露注意事项：
> - 部署前确认目标节点 `3425`、`3430`、`8317` 端口未被占用，否则 Pod 启动会失败；
> - 多副本时请确保不同节点端口不冲突，且硬性 Pod 反亲和性要求有足够多的节点；
> - 需要放通宿主机防火墙/安全组，避免端口暴露到不可信网络；
> - 仍保留 `appArmorProfile.type: Unconfined` 与 `seccompProfile.type: RuntimeDefault`。

Service 默认 `type: ClusterIP`，可分别通过 `MAGPIE_SERVICE_TYPE`、`CLIPROXY_SERVICE_TYPE` 修改；`nodePort` 仅在 `NodePort`/`LoadBalancer` 类型下渲染生效。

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
| `MAGPIE_SERVICE_TYPE` | magpie Service 类型 | `ClusterIP` |
| `MAGPIE_SERVICE_PORT` / `MAGPIE_SERVICE_TARGET_PORT` / `MAGPIE_SERVICE_NODE_PORT` | magpie Service 端口/目标端口/NodePort | `3425` / `3425` / 空 |
| `MAGPIE_SERVICE_PORT_NAME` | magpie 主端口名称 | `gateway` |
| `MAGPIE_WEB_PORT` / `MAGPIE_WEB_TARGET_PORT` / `MAGPIE_WEB_NODE_PORT` / `MAGPIE_WEB_PORT_NAME` | magpie Web 端口配置 | `3430` / `3430` / 空 / `web` |
| `CLIPROXY_SERVICE_TYPE` | CLIProxyAPI Service 类型 | `ClusterIP` |
| `CLIPROXY_SERVICE_PORT` / `CLIPROXY_SERVICE_TARGET_PORT` / `CLIPROXY_SERVICE_NODE_PORT` / `CLIPROXY_SERVICE_PORT_NAME` | CLIProxyAPI Service 端口配置 | `8317` / `8317` / 空 / `http` |
| `MAGPIE_ADDR` | 网关监听地址（容器内需 `0.0.0.0`） | `0.0.0.0:3425` |
| `MAGPIE_PUBLIC_URL` | 其他机器访问网关使用的公开地址 | 空（自动使用请求地址） |
| `MAGPIE_WEB_KEY` | magpie Web UI 固定密钥（经 Secret 注入） | `change-me`（生产必须覆盖） |
| `MAGPIE_NAME` | magpie 实例名称（多实例/日志展示区分） | `magpie` |
| `CLIPROXY_MANAGEMENT_PASSWORD` | CLIProxyAPI 管理密码 | `change-me`（生产必须覆盖） |
| `CLIPROXY_PG_HOST` / `CLIPROXY_PG_PORT` | PostgreSQL 主机/端口 | `10.0.51.88` / `6000` |
| `CLIPROXY_PG_DATABASE` / `CLIPROXY_PG_USER` | PostgreSQL 库名/用户 | `cliproxyapi` / `iflyelf` |
| `CLIPROXY_PG_PASSWORD` | PostgreSQL 原始密码（禁止入库；Chart 自动 URL 编码并生成 `PGSTORE_DSN`） | 空 |
| `CLIPROXY_PGSTORE_SCHEMA` | PostgreSQL schema | `public` |
| `CEPH_CLUSTER_ID` | Ceph clusterID | 生产默认 |
| `CEPH_FS_NAME` | CephFS 名称 | `cephfs` |
| `CEPH_CSI_DRIVER` | CSI 驱动名 | `cephfs.csi.ceph.com` |
| `CEPH_SECRET_NAME` | CephFS Secret 名称 | `csi-cephfs-secret` |
| `CEPH_USER_ID` / `CEPH_USER_KEY` | Ceph 认证用户与密钥 | 默认值 |
| `MAGPIE_CEPH_ROOT_PATH` | CephFS 根路径 | `/k8s/prod/magpie` |
| `MAGPIE_CEPH_STORAGE` | PVC 容量 | `20Gi` |
| `MAGPIE_CEPH_RECLAIM_POLICY` | PV 回收策略 | `Retain` |

> ⚠️ 请勿把真实密码提交到仓库；部署前通过 `CLIPROXY_MANAGEMENT_PASSWORD`、`CLIPROXY_PG_PASSWORD` 等环境变量注入，或使用外部 Secret。

### CLIProxyAPI 数据库连接配置

CLIProxyAPI 的 PostgreSQL 存储连接由环境变量 **`PGSTORE_DSN`** 控制（不是 `config.yaml` 字段），
Chart 会根据以下连接信息与 `CLIPROXY_PG_PASSWORD` 自动进行 URL 编码并拼装 `PGSTORE_DSN`，
无需手动编码：

```bash
export CLIPROXY_PG_HOST=10.0.51.88
export CLIPROXY_PG_PORT=6000
export CLIPROXY_PG_DATABASE=cliproxyapi
export CLIPROXY_PG_USER=iflyelf
export CLIPROXY_PG_PASSWORD='<原始数据库密码>'
export CLIPROXY_PGSTORE_SCHEMA=public
```

- `PGSTORE_DSN` 由 Chart 自动生成并写入 Kubernetes Secret `magpie-cliproxyapi-secret`；
- `PGSTORE_SCHEMA` 默认 `public`，`PGSTORE_LOCAL_PATH` 用于本地缓存；
- 未设置 `CLIPROXY_PG_PASSWORD` 时，CLIProxyAPI 使用本地文件存储（CephFS PVC）；
- 密码不会出现在 ConfigMap / values 默认值中。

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
