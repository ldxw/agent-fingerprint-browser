#!/usr/bin/env bash
# 把各架构按 digest 推进来的镜像合成为多架构清单，覆盖 latest 与版本号标签。
# 环境变量：
#   REPOS        逗号分隔的目标仓库地址（每个仓库都已收到 amd64/arm64 两层的 digest）
#   VERSION      上游版本号（合并出的版本标签会自动加 v 前缀）
#   DIGEST_ROOT  各架构 digest 文件根目录（<root>/<arch>/digest）
set -euo pipefail

: "${REPOS:?REPOS 未设置}"
: "${VERSION:?VERSION 未设置}"
: "${DIGEST_ROOT:=/tmp/digests}"

ARCHES=(amd64 arm64)

# 版本标签统一带 v 前缀（v0.5.1），传进来已带 v 则不重复添加
VERSION_TAG="$VERSION"
case "$VERSION_TAG" in
  v*) ;;
  *) VERSION_TAG="v$VERSION_TAG" ;;
esac

for repo in ${REPOS//,/ }; do
  sources=()
  for arch in "${ARCHES[@]}"; do
    file="$DIGEST_ROOT/$arch/digest"
    if [ ! -s "$file" ]; then
      echo "error: 缺少 $arch 的 digest（$file）" >&2
      exit 1
    fi
    digest=$(tr -d '[:space:]' < "$file")
    sources+=("${repo}@${digest}")
    echo "$arch -> ${repo}@${digest}"
  done

  for tag in latest "$VERSION_TAG"; do
    echo "==> ${repo}:${tag}"
    docker buildx imagetools create --tag "${repo}:${tag}" "${sources[@]}"

    docker buildx imagetools inspect "${repo}:${tag}" \
      --format '{{json .Manifest}}' \
      | python3 -c '
import json, sys
manifest = json.load(sys.stdin)
plats = sorted(
    entry.get("platform", {}).get("architecture", "?")
    for entry in manifest.get("manifests", [])
)
print("    platforms:", ",".join(plats))
'
  done
done

echo "done"
