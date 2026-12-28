# 允许构建时指定上游版本，未传时默认使用 latest
ARG NEXT_TERMINAL_TAG=latest

# ============================================================
# 阶段 1: 获取 Next Terminal 资源（兼容新版 /opt/app 与旧版目录结构）
# ============================================================
FROM dushixiang/next-terminal:${NEXT_TERMINAL_TAG} AS source

RUN mkdir -p /export/next-terminal /export/bin /export/fonts && \
    if [ -d /opt/app ]; then \
        cp -a /opt/app/. /export/next-terminal/; \
    else \
        cp -a /usr/local/next-terminal/. /export/next-terminal/; \
    fi && \
    if [ -f /usr/local/bin/agg ]; then cp -a /usr/local/bin/agg /export/bin/; fi && \
    if [ -f /usr/local/bin/guacenc ]; then cp -a /usr/local/bin/guacenc /export/bin/; fi && \
    if [ -d /usr/share/fonts/asset-recording ]; then cp -a /usr/share/fonts/asset-recording /export/fonts/; fi

# ============================================================
# 阶段 2: 最终运行镜像
# ============================================================
FROM dushixiang/guacd:latest

ARG IMAGE_VERSION=unknown

LABEL maintainer="next-terminal-premium-docker" \
      description="Next Terminal Premium - 堡垒机系统 (集成 Guacamole)" \
      version="${IMAGE_VERSION}"

# 从 source 阶段复制 Next Terminal 资源
COPY --from=source /export/next-terminal/ /usr/local/next-terminal/
COPY --from=source /export/bin/ /usr/local/bin/
COPY --from=source /export/fonts/ /usr/share/fonts/

# 设置工作目录
WORKDIR /usr/local/next-terminal

# 环境变量设置
ENV LD_LIBRARY_PATH=/opt/guacamole/lib:/usr/local/next-terminal/freerdp/lib \
    NT_IN_CONTAINER=true \
    TZ=Asia/Shanghai

# 安装 s6 控制器和基础工具，配置时区
RUN apk add --no-cache s6 tzdata logrotate && \
    mkdir -p /etc/next-terminal /usr/local/next-terminal/data && \
    cp /usr/share/zoneinfo/Asia/Shanghai /etc/localtime && \
    echo 'Asia/Shanghai' > /etc/timezone && \
    # 清理 apk 缓存
    rm -rf /var/cache/apk/*

# 复制启动脚本配置
COPY config/s6 /etc/s6
COPY config/start-run /var/run

# 设置权限
RUN chmod -R +x /etc/s6 && \
    chmod -R +x /var/run/*.sh && \
    if [ -f /usr/local/next-terminal/app-server ]; then chmod +x /usr/local/next-terminal/app-server; fi && \
    if [ -f /usr/local/next-terminal/next-terminal ]; then chmod +x /usr/local/next-terminal/next-terminal; fi && \
    chmod -R +x /usr/local/next-terminal/bin

# 健康检查 - 检测 next-terminal Web 服务是否存活
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:8088/ || exit 1

# 声明挂载点和端口
VOLUME ["/usr/local/next-terminal/data"]
EXPOSE 8088

# 设置 s6 作为入口点
ENTRYPOINT ["s6-svscan", "/etc/s6"]
