# devpi-mirror

环境变量驱动的 **devpi PyPI 镜像缓存** Docker 镜像：本地包索引 + 上游缓存代理（verdaccio 式"装过即缓存"），专为**有网攒缓存 → 内网离线使用**的场景设计。

基于维护中的 [jonasal/devpi-server](https://github.com/JonasAlfredsson/docker-devpi)（devpi-server 6.22.0），加了一个约 60 行的入口脚本，把 devpi 的 mirror 配置从"需要 devpi-client 登录操作"变成**纯环境变量**，单容器、开箱即用。

## 功能特性

- ✅ 代理上游镜像源，**所有装过的包自动缓存到本地磁盘**
- ✅ 纯环境变量配置（含上游地址、离线开关、root 密码），改完重启即生效
- ✅ `DEVPISERVER_OFFLINE=true` 内网模式：上游指向本机黑洞，**物理上零外联**
- ✅ 下载匿名（部门同事无需账号），上传/管理用 root 密码
- ✅ 配置幂等：每次启动自动重新应用，改环境变量不用重建容器
- ✅ 健康检查、数据持久化、Docker Compose 支持

## 快速开始

```bash
docker compose up -d
# 查看初始化日志，出现 "正式启动 devpi-server" 即就绪
docker compose logs -f devpi
```

客户端（uv）配置 `pyproject.toml`：

```toml
[[tool.uv.index]]
url = "http://127.0.0.1:8180/root/pypi/+simple/"
default = true
allow-insecure-host = ["127.0.0.1"]
```

客户端（pip）：

```bash
pip config set global.index-url http://127.0.0.1:8180/root/pypi/+simple/
pip config set global.trusted-host 127.0.0.1
```

## 环境变量

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `DEVPISERVER_ROOT_PASSWORD` | （无） | **必填**。root 密码，用于初始化/上传/管理 |
| `DEVPISERVER_MIRROR_URL` | `https://pypi.org/simple` | 上游镜像源，缓存未命中时从这里拉取 |
| `DEVPISERVER_OFFLINE` | `false` | `true` = 内网模式，上游指向 `127.0.0.1:9`（黑洞），彻底切断外联 |
| `DEVPISERVER_HOST` | `0.0.0.0` | 监听地址 |
| `DEVPISERVER_PORT` | `3141` | 监听端口 |
| `DEVPISERVER_SERVERDIR` | `/devpi/server` | 数据目录（挂卷用） |
| `DEVPISERVER_REQUEST_TIMEOUT` | `60` | 上游请求超时秒数（devpi 默认仅 5 秒，大索引页易 502） |

## 断网（air-gapped）部署流程

```bash
# 1. 有网阶段：正常使用，攒缓存（装过的包自动落盘 ./devpi-data）
uv sync    # 或 pip install 全部需要的依赖

# 2. 导出镜像与数据
docker save devpi-mirror:6.22.0 -o devpi-mirror.tar
# 打包 devpi-data/ 目录

# 3. 内网部署：恢复镜像和数据
docker load -i devpi-mirror.tar
# 把打包的 devpi-data/ 解回 compose 同级目录
# docker-compose.yml 只需改一行：DEVPISERVER_OFFLINE=true
docker compose up -d

# 4. 验证：已缓存的包正常安装，未缓存的包 404（数秒内，不卡死）
```

## 已知限制

- `root/pypi` 是镜像索引（上游事实的缓存），**不支持从索引中移除条目**（devpi 的 mirror 设计为只读）。离线删除包文件后索引条目仍在，安装该版本会 404。需要"删文件即删包"的语义请用 pypiserver/pypiron 类文件驱动索引的服务。
- devpi-web 的搜索功能依赖上游，离线不可用（不影响包安装）。

## 构建（中国大陆网络加速）

```bash
docker build \
  --build-arg BASE_IMAGE_PREFIX=docker.1ms.run/ \
  --build-arg PYPI_INDEX=https://mirrors.bfsu.edu.cn/pypi/web/simple \
  -t devpi-mirror:6.22.0 .
```

## 项目结构

```
.
├── Dockerfile           # 镜像定义（jonasal/devpi-server:6.22.0 + devpi-client）
├── entrypoint-env.sh    # 环境变量驱动的入口脚本（初始化→配置→前台运行）
├── docker-compose.yml   # 开箱即用的编排配置
├── .dockerignore
└── .gitignore
```

## 许可证

MIT
