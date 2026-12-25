#!/usr/bin/env bash
# CLIProxyAPI 入口脚本：
# - 提供 CLIPROXY_PG_PASSWORD 时，自动对密码进行 URL 编码并拼装 PostgreSQL DSN；
# - 然后执行镜像内 CLIProxyAPI。
set -euo pipefail

if [ -n "${CLIPROXY_PG_PASSWORD:-}" ]; then
  encoded_pw="$(jq -rn --arg v "${CLIPROXY_PG_PASSWORD}" '$v | @uri')"
  export PGSTORE_DSN="postgresql://${CLIPROXY_PG_USER:-iflyelf}:${encoded_pw}@${CLIPROXY_PG_HOST:-10.0.51.88}:${CLIPROXY_PG_PORT:-6000}/${CLIPROXY_PG_DATABASE:-cliproxyapi}"
fi

exec "${CLI_PROXY_BIN:-/CLIProxyAPI/CLIProxyAPI}" "$@"
