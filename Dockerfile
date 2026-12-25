# devpi-mirror: 环境变量驱动的 devpi PyPI 镜像缓存
#
# 底子：维护中的 jonasal/devpi-server（devpi-server 6.22.0，官方活跃发版）
# 壳：启动时按环境变量自动配置上游镜像源，单容器、纯 compose 体验
#
# 中国大陆网络可用构建加速：
#   docker build --build-arg PYPI_INDEX=https://mirrors.bfsu.edu.cn/pypi/web/simple \
#                --build-arg BASE_IMAGE_PREFIX=docker.1ms.run/ .

ARG BASE_IMAGE_PREFIX=""
FROM ${BASE_IMAGE_PREFIX}jonasal/devpi-server:6.22.0

# devpi-client 不在底子镜像里，启动时需要它来按环境变量配置 mirror_url
ARG PYPI_INDEX=https://pypi.org/simple
RUN pip install --no-cache-dir -i ${PYPI_INDEX} devpi-client

# 环境变量定义（均可在 compose / docker run 里覆盖）
#   DEVPISERVER_HOST          监听地址
#   DEVPISERVER_PORT          监听端口
#   DEVPISERVER_MIRROR_URL    上游镜像源（未命中缓存时从这里拉取）
#   DEVPISERVER_OFFLINE       true 时上游指向本机黑洞，彻底切断外联（内网部署用）
#   DEVPISERVER_ROOT_PASSWORD root 密码（必填，管理/上传用；下载匿名）
#   DEVPISERVER_SERVERDIR     数据目录（镜像默认 /devpi/server）
ENV DEVPISERVER_HOST=0.0.0.0 \
    DEVPISERVER_PORT=3141 \
    DEVPISERVER_MIRROR_URL=https://pypi.org/simple \
    DEVPISERVER_OFFLINE=false \
    DEVPISERVER_REQUEST_TIMEOUT=60

COPY entrypoint-env.sh /entrypoint-env.sh
RUN chmod +x /entrypoint-env.sh

ENTRYPOINT ["/entrypoint-env.sh"]
