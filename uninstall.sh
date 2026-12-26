#!/bin/sh
# 多订阅管家卸载脚本：默认只卸载插件本体，不改动 OpenClash 当前 YAML 与订阅数据
# 选项：--purge 额外删除 UCI 中所有 ocsub 订阅段（仍不重启 OpenClash）
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DESTDIR="${DESTDIR:-}"
IS_STAGE=0
[ -n "$DESTDIR" ] && IS_STAGE=1
PURGE=0
for arg in "$@"; do
	case "$arg" in
		--purge) PURGE=1 ;;
		-h|--help) echo "用法: sh uninstall.sh [--purge]"; exit 0 ;;
		*) echo "未知参数: $arg" >&2; exit 2 ;;
	esac
done

if [ "$(id -u)" != "0" ]; then
	echo "请以 root 身份运行 uninstall.sh" >&2
	exit 1
fi

if [ "$IS_STAGE" -eq 0 ] && [ -x /etc/init.d/sub-manager ]; then
	/etc/init.d/sub-manager stop >/dev/null 2>&1 || true
	/etc/init.d/sub-manager disable >/dev/null 2>&1 || true
fi

rm -f "$DESTDIR/usr/libexec/rpcd/ocsubs"
rm -f "$DESTDIR/usr/sbin/sub-manager"
rm -f "$DESTDIR/www/cgi-bin/sub-manager"
rm -f "$DESTDIR/www/sub-manager.html"
rm -f "$DESTDIR/www/luci-static/resources/view/sub-manager/status.js"
rmdir "$DESTDIR/www/luci-static/resources/view/sub-manager" 2>/dev/null || true
rm -f "$DESTDIR/usr/share/luci/menu.d/luci-app-sub-manager.json"
rm -f "$DESTDIR/usr/share/rpcd/acl.d/luci-app-ocsubs.json"
rm -f "$DESTDIR/etc/init.d/sub-manager"

for d in "$DESTDIR/usr/libexec/rpcd/__pycache__" "$DESTDIR/www/cgi-bin/__pycache__" "$DESTDIR/usr/sbin/__pycache__"; do
	[ -d "$d" ] || continue
	find "$d" -maxdepth 1 -type f \( -name 'ocsubs*.pyc' -o -name 'sub-manager*.pyc' \) -exec rm -f {} + 2>/dev/null || true
done

for n in sub-manager sub-manager-history; do
	f="$DESTDIR/www/$n.json"
	if [ -L "$f" ] && [ "$(readlink "$f" 2>/dev/null || true)" = "/tmp/$n.json" ]; then
		rm -f "$f"
	fi
done
rm -f "$DESTDIR/tmp/sub-manager-cmd.json" 2>/dev/null || true

if [ "$PURGE" -eq 1 ] && [ "$IS_STAGE" -eq 0 ]; then
	# 按索引倒序删除匿名 ocsub 段，避免索引位移
	uci -q show openclash 2>/dev/null | sed -n 's/^openclash\.@ocsub\[\([0-9]*\)\]=ocsub$/\1/p' | sort -rn | while IFS= read -r idx; do
		uci -q delete "openclash.@ocsub[$idx]" || true
	done
	uci -q commit openclash || true
fi

if [ "$IS_STAGE" -eq 0 ]; then
	/etc/init.d/rpcd reload >/dev/null 2>&1 || true
	rm -f /tmp/luci-indexcache* 2>/dev/null || true
	/etc/init.d/uhttpd reload >/dev/null 2>&1 || true
fi

echo "订阅管家已卸载。OpenClash 当前 YAML 与备份（/root/ocsubs-backup、/root/mu300-f50-sub-manager-backup）未删除。"
[ "$PURGE" -eq 1 ] || echo "UCI 中的 ocsub 订阅段已保留；如需一并清除请加 --purge。"
echo "提示：若需把 OpenClash 恢复为单一订阅原生模式，请重启 OpenClash 或在原订阅配置页应用一次原配置。"
