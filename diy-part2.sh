#!/bin/bash

# IP 网段及服务地址配置
CFG_FILE="./package/base-files/files/bin/config_generate"
sed -i 's/192.168.1.1/192.168.1.2/g' $CFG_FILE
# sed -i 's/192.168.\$((addr_offset++))/10.0.\$((addr_offset++))/g' $CFG_FILE

# WIFI配置 修改地区 SSID 加密 密码
WIFI_FILE="./package/kernel/mac80211/files/lib/wifi/mac80211.sh"
sed -i 's/country="US"/country="CN"/' $WIFI_FILE
sed -i 's/ssid="LEDE"/ssid="Pdx_Network"/' $WIFI_FILE
sed -i 's/encryption="none"/encryption="sae-mixed"/' $WIFI_FILE
sed -i '/country="CN"/a\\t[ -n "$key" ] || key="cw010203"' $WIFI_FILE

# 红米 AX6000 硬件设备树补丁 (512MB 闪存 / 1GB 内存)
DTS_FILE=$(find target/linux/mediatek/ -name "mt7986a-xiaomi-redmi-router-ax6000.dts")
sed -i 's/reg = <0x600000 0x6e00000>/reg = <0x600000 0x1ea00000>/' $DTS_FILE
sed -i 's/reg = <0 0x40000000 0 0x20000000>/reg = <0 0x40000000 0 0x40000000>/' $DTS_FILE

# 内核网络内核参数追加
SYSCTL_FILE="package/base-files/files/etc/sysctl.conf"
sed -i '$a net.netfilter.nf_conntrack_max=163840' $SYSCTL_FILE
sed -i '$a net.netfilter.nf_conntrack_buckets=40960' $SYSCTL_FILE

# 精准替换 zzz-default-settings 里的 Lean 默认密码密文为 cw010203
TARGET_DEFAULT_SETTINGS="package/lean/default-settings/files/zzz-default-settings"
cp -f $GITHUB_WORKSPACE/diy/zzz-default-settings $TARGET_DEFAULT_SETTINGS
if [ $? -eq 0 ]; then
    echo "成功：zzz-default-settings 替换成功。"
else
    echo "失败：zzz-default-settings 替换失败！"
fi

# 自动化替换 LuCI 原生信道分析前端文件
#TARGET_CHANNEL_JS="feeds/luci/modules/luci-mod-status/htdocs/luci-static/resources/view/status/channel_analysis.js"
#cp -f $GITHUB_WORKSPACE/diy/channel_analysis.js $TARGET_CHANNEL_JS
#if [ $? -eq 0 ]; then
#    echo "成功：channel_analysis.js 替换成功。"
#else
#    echo "失败：channel_analysis.js 替换失败！"
#fi

# 删除预置包
rm -rf package/zte/zmesh-agent

# Git稀疏克隆，只克隆指定目录到本地
function git_sparse_clone() {
  branch="$1" repourl="$2" && shift 2
  git clone --depth=1 -b $branch --single-branch --filter=blob:none --sparse $repourl
  repodir=$(echo $repourl | awk -F '/' '{print $(NF)}')
  cd $repodir && git sparse-checkout set $@
  mv -f $@ ../package
  cd .. && rm -rf $repodir
}

# 下载软件包
git_sparse_clone main https://github.com/anothaDev/luci-theme-vantage luci-app-vantage luci-theme-vantage
git_sparse_clone master https://github.com/vhu231/ZWRT-Mod package/fxfall/zmesh-agent/zmesh-agent
git_sparse_clone master https://github.com/Tokisaki-Galaxy/luci-app-tailscale-community luci-app-tailscale-community

# 更改菜单名字 定义一个快捷函数：参数1是文件路径，参数2是原始文字，参数3是目标文字
change_name() {
    local file=$1
    local id=$2
    local str=$3
    if [ -f "$file" ]; then
        # 匹配 msgid 后的下一行 msgstr 并进行替换
        sed -i "/msgid \"$id\"/{n;s/msgstr \".*\"/msgstr \"$str\"/}" "$file"
        echo "已修改 $id 为 $str"
    else
        echo "跳过：未找到文件 $file"
    fi
}

change_name "feeds/luci/modules/luci-base/po/zh_Hans/base.po" "Processes" "系统进程"
change_name "feeds/luci/applications/luci-app-upnp/po/zh_Hans/upnp.po" "UPnP IGD & PCP" "端口映射"
change_name "feeds/luci/applications/luci-app-usteer/po/zh_Hans/usteer.po" "Usteer" "漫游引导"
change_name "feeds/luci/applications/luci-app-dockerman/po/zh_Hans/dockerman.po" "Dockerman JS" "主机容器"
change_name "package/luci-app-tailscale-community/po/zh_Hans/community.po" "Tailscale" "虚拟组网"

# 移动 Cloudflare 菜单从 VPN 到 Services
CF_MENU="feeds/luci/applications/luci-app-cloudflared/root/usr/share/luci/menu.d/luci-app-cloudflared.json"
if [ -f "$CF_MENU" ]; then
    sed -i 's/admin\/vpn\/cloudflared/admin\/services\/cloudflared/g' "$CF_MENU"
    echo "已将 Cloudflared 菜单移动至服务菜单下"
fi
# 移动 Tailscale 菜单从 VPN 到 Services
TS_MENU="package/luci-app-tailscale-community/root/usr/share/luci/menu.d/luci-app-tailscale-community.json"
if [ -f "$TS_MENU" ]; then
    sed -i 's/admin\/vpn\/tailscale/admin\/services\/tailscale/g' "$TS_MENU"
    echo "已将 Tailscale 菜单移动至服务菜单下"
fi

# LED RGB灯效
sed -i 's/\r$//' ./files/etc/config/my_led.lua
chmod +x ./files/etc/config/my_led.lua
mkdir -p ./files/etc/
if [ -f "package/base-files/files/etc/rc.local" ]; then
    cp package/base-files/files/etc/rc.local ./files/etc/rc.local
else
    echo -e "#!/bin/sh -e\n\nexit 0" > ./files/etc/rc.local
fi

sed -i '/exit 0/i \/etc/config/my_led.lua > /tmp/my_led.log 2>&1 &' ./files/etc/rc.local
chmod +x ./files/etc/rc.local

# 集成软件 预置编译选项 (写入 .config)
cat >> .config <<EOF
CONFIG_PACKAGE_luci-app-vantage=y
CONFIG_PACKAGE_luci-theme-vantage=y
CONFIG_PACKAGE_zmesh-agent=y
CONFIG_PACKAGE_luci-app-dockerman=y
CONFIG_PACKAGE_luci-app-tailscale-community=y
EOF
