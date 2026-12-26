#!/bin/sh
# 多订阅管家（OpenClash 多订阅合并 + 监控面板）一键安装脚本
# 适用：中兴 F50 / MU300 等运行 OpenClash(mihomo) 的 OpenWrt 系统
# 用法：sh install.sh [--install-deps]
# 打包测试可用：DESTDIR=/tmp/stage-root sh install.sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC_DIR="$SCRIPT_DIR/files"
DESTDIR="${DESTDIR:-}"
IS_STAGE=0
[ -n "$DESTDIR" ] && IS_STAGE=1
INSTALL_DEPS=0
for arg in "$@"; do
	case "$arg" in
		--install-deps) INSTALL_DEPS=1 ;;
		-h|--help) echo "用法: sh install.sh [--install-deps]  (支持 DESTDIR 沙箱安装)"; exit 0 ;;
		*) echo "未知参数: $arg" >&2; exit 2 ;;
	esac
done

[ -d "$SRC_DIR" ] || { echo "找不到安装目录 $SRC_DIR（请完整解压后再运行）" >&2; exit 1; }
if [ "$(id -u)" != "0" ]; then
	echo "请以 root 身份运行 install.sh" >&2
	exit 1
fi

check_deps() {
	ok=1
	for cmd in python3 ruby uci ubus curl; do
		if ! command -v "$cmd" >/dev/null 2>&1; then
			echo "缺少命令: $cmd" >&2
			ok=0
		fi
	done
	if command -v ruby >/dev/null 2>&1; then
		if ! ruby -ryaml -e 'YAML.load("a: 1", aliases: true)' >/dev/null 2>&1; then
			echo "Ruby 缺少 yaml/psych 支持（ruby-yaml）" >&2
			ok=0
		fi
	fi
	if [ ! -d /usr/share/openclash ] && [ ! -x /etc/init.d/openclash ]; then
		echo "未检测到 OpenClash（/usr/share/openclash 或 /etc/init.d/openclash）" >&2
		ok=0
	fi
	[ "$ok" -eq 1 ]
}

if ! check_deps; then
	if [ "$INSTALL_DEPS" -eq 1 ] && [ "$IS_STAGE" -eq 0 ]; then
		if command -v apk >/dev/null 2>&1; then
			apk update && apk add python3 ruby ruby-yaml curl
		elif command -v opkg >/dev/null 2>&1; then
			opkg update && opkg install python3 ruby ruby-yaml curl
		fi
		check_deps || { echo "依赖仍不完整，请手动安装后重试。" >&2; exit 1; }
	else
		echo "" >&2
		echo "依赖检查未通过。OpenWrt(apk) 可执行：apk update && apk add python3 ruby ruby-yaml curl" >&2
		echo "也可加 --install-deps 让脚本自动安装上述依赖。" >&2
		exit 1
	fi
fi

BK_DIR="$DESTDIR/root/mu300-f50-sub-manager-backup/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK_DIR"

# 1. 备份将被覆盖的已有文件
(
	cd "$SRC_DIR"
	find . -type f | while IFS= read -r f; do
		rel="${f#./}"
		dest="$DESTDIR/$rel"
		if [ -f "$dest" ]; then
			mkdir -p "$BK_DIR/$(dirname "$rel")"
			cp -p "$dest" "$BK_DIR/$rel"
		fi
	done
)

# 2. 安装文件与权限
(
	cd "$SRC_DIR"
	find . -type f | while IFS= read -r f; do
		rel="${f#./}"
		dest="$DESTDIR/$rel"
		mkdir -p "$(dirname "$dest")"
		cp "$SRC_DIR/$rel" "$dest.tmp"
		case "$rel" in
			etc/init.d/*|usr/sbin/*|usr/libexec/rpcd/*|www/cgi-bin/*) chmod 0755 "$dest.tmp" ;;
			*) chmod 0644 "$dest.tmp" ;;
		esac
		mv -f "$dest.tmp" "$dest"
	done
)
# 备份目录仅 root 可读，里面可能存有旧文件
chmod 700 "$BK_DIR" 2>/dev/null || true

# 页面读取的 /www/*.json 软链指向 /tmp 状态文件
for n in sub-manager sub-manager-history; do
	ln -sfn "/tmp/$n.json" "$DESTDIR/www/$n.json"
done

# 3. 清理对应 __pycache__（避免 Python 误用旧字节码）
for d in "$DESTDIR/usr/libexec/rpcd/__pycache__" "$DESTDIR/www/cgi-bin/__pycache__" "$DESTDIR/usr/sbin/__pycache__"; do
	[ -d "$d" ] || continue
	find "$d" -maxdepth 1 -type f \( -name 'ocsubs*.pyc' -o -name 'sub-manager*.pyc' \) -exec rm -f {} + 2>/dev/null || true
done

if [ "$IS_STAGE" -eq 0 ]; then
	# 重载 rpcd 以注册 ocsubs 插件与 ACL；若 ubus 上仍未出现则重启 rpcd
	/etc/init.d/rpcd reload >/dev/null 2>&1 || true
	sleep 1
	if ! ubus list 2>/dev/null | grep -q '^ocsubs$'; then
		/etc/init.d/rpcd restart >/dev/null 2>&1 || true
	fi
	rm -f /tmp/luci-indexcache* 2>/dev/null || true
	/etc/init.d/uhttpd reload >/dev/null 2>&1 || true

	/etc/init.d/sub-manager enable >/dev/null 2>&1 || true
	/etc/init.d/sub-manager restart >/dev/null 2>&1 || true
fi

echo ""
echo "=============================================================="
echo " 订阅管家 安装完成（未修改 OpenClash 当前 YAML，也未重启 OpenClash）"
echo "=============================================================="
echo "覆盖前的旧文件已备份至: /root/mu300-f50-sub-manager-backup/"
echo ""
echo "下一步："
echo " 1) 浏览器登录 LuCI，左侧菜单打开「VPN -> 订阅管家」（或直接访问 /sub-manager.html）"
echo " 2) 首次使用：点击「导入 OpenClash 订阅」把原生 subscribe_info 订阅转为多 provider 并存，"
echo "    或点击「添加订阅」逐条添加。"
echo " 3) 也可在页面点击「重建配置」。默认只有 YAML 真正变化时才重启 OpenClash。"
echo ""
echo "如需让订阅管家顺带补齐 wan-guard 需要的隐藏探测组和本地出口监听端口："
echo "  uci -q get openclash.ocsub >/dev/null || uci set openclash.ocsub=ocsub_settings"
echo "  uci set openclash.ocsub.ensure_probe_groups=1"
echo "  uci commit openclash"
echo ""
echo "卸载：sh uninstall.sh（默认保留 OpenClash YAML 和 UCI 订阅配置）"
