#!/usr/bin/env bash
# 预下载 .deb 内捆绑的第三方资产（goreleaser nfpm 打包前执行）：
#   packaging/deps/<arch>/mihomo            mihomo 内核（GPL-3.0，随包附 LICENSE）
#   packaging/deps/rules/geosite.dat        域名规则（MetaCubeX/meta-rules-dat，GPL-3.0）
#   packaging/deps/rules/country.mmdb       IP 库（DB-IP Country Lite，CC BY 4.0，可再分发）
#   packaging/deps/LICENSE.mihomo           mihomo 上游许可证
#
# 刻意不捆绑 geoip.metadb（GeoLite2 衍生物，MaxMind EULA 含 30 天新鲜度义务，
# 不适合冻结进安装包；运行时由用户在线更新则不受影响）。
set -euo pipefail

ARCHES=(${DEB_ARCHES:-amd64 arm64 armv7})
DEPS=packaging/deps
mkdir -p "${DEPS}/rules"

fetch() { curl -fsSL --retry 3 --retry-delay 2 -o "$2" "$1"; }

# 测试和发布使用同一稳定版。升级时一并更新 GitHub release 公布的 .gz SHA-256。
TAG=v1.19.35
declare -A sha256=(
  [amd64]=1230ba33f77f9da3a79583a4ebaacf12c4fb61884a4e9f178e96ced3f685f72a
  [arm64]=c905e5b269be631c0b0335ea23e26693d168f01ffc6bedcd818f6e7fa86fcf94
  [armv7]=d25c93042cbb908e84b48a02eb048fd134954d275b79fbe60d1da726614c8a68
)

for arch in "${ARCHES[@]}"; do
  asset_arch="${arch}"
  if [[ "${arch}" == "arm" ]]; then
    asset_arch="armv7"
  fi
  dir="${DEPS}/${arch}"
  mkdir -p "${dir}"
  asset="mihomo-linux-${asset_arch}-${TAG}.gz"
  archive="${dir}/${asset}"
  checksum="${sha256[${asset_arch}]}  ${archive}"
  # 只复用摘要匹配的压缩包，每次都从中提取，避免旧可执行文件混入新版本。
  if ! sha256sum --check --status <<<"${checksum}" 2>/dev/null; then
    echo "==> 下载 mihomo ${TAG} (${arch})"
    fetch "https://github.com/MetaCubeX/mihomo/releases/download/${TAG}/${asset}" "${archive}"
    sha256sum --check <<<"${checksum}"
  fi
  gunzip -c "${archive}" > "${dir}/mihomo.new"
  chmod 0755 "${dir}/mihomo.new"
  mv -f "${dir}/mihomo.new" "${dir}/mihomo"
done

if [[ ! -s "${DEPS}/rules/geosite.dat" ]]; then
  echo "==> 下载 geosite.dat"
  fetch "https://github.com/MetaCubeX/meta-rules-dat/releases/download/latest/geosite.dat" \
    "${DEPS}/rules/geosite.dat"
fi

if [[ ! -s "${DEPS}/rules/country.mmdb" ]]; then
  echo "==> 下载 DB-IP Country Lite（CC BY 4.0）"
  ok=""
  for offset in 0 1 2; do
    ym="$(date -u -d "-${offset} month" +%Y-%m)"
    url="https://download.db-ip.com/free/dbip-country-lite-${ym}.mmdb.gz"
    if fetch "${url}" "${DEPS}/rules/country.mmdb.gz" 2>/dev/null; then
      gunzip -f "${DEPS}/rules/country.mmdb.gz"
      echo "    使用 ${ym} 版本"
      ok=1
      break
    fi
  done
  [[ -n "${ok}" ]] || { echo "DB-IP Country Lite 下载失败"; exit 1; }
fi

echo "==> 下载 mihomo ${TAG} LICENSE"
fetch "https://raw.githubusercontent.com/MetaCubeX/mihomo/${TAG}/LICENSE" "${DEPS}/LICENSE.mihomo"

echo "==> 完成"
ls -lh "${DEPS}"/*/mihomo "${DEPS}/rules/" | sed 's/^/    /'
