#!/bin/bash
set -euo pipefail

git clone http://github.com/tiandic/plana-themes

# grub 主题
cd plana-themes
sudo cp -r grub/plana /boot/grub/themes/
sudo sed -i 's|^#GRUB_THEME=.*|GRUB_THEME="/boot/grub/themes/plana/theme.txt"|' /etc/default/grub

# plymouth 主题
yay -S --noconfirm plymouth-git
sed -i '/^GRUB_CMDLINE_LINUX=/ s/\(.*\)"/\1 splash"/' /etc/default/grub
sudo python3 -c '
with open("/etc/mkinitcpio.conf") as f:
    lines=f.readlines()

out_lines=[]

for line in lines:
    if not line.startswith("HOOKS="):
        out_lines.append(line)
    elif "sd-encrypt" in line:
        out_lines.append(line.replace("sd-encrypt","plymouth sd-encrypt"))
    elif "encrypt" in line:
        out_lines.append(line.replace("encrypt","plymouth encrypt"))
    else:
        out_lines.append(line.replace(")"," plymouth)"))

with open("/etc/mkinitcpio.conf","w") as f:
    for line in out_lines:
        f.write(line)
'
sudo cp -r plymouth/plana /usr/share/plymouth/themes/
sudo plymouth-set-default-theme -R plana

# 添加LUKS解密成功与失败的提示
sudo mkdir -p /etc/systemd/system/systemd-cryptsetup@.service.d
sudo tee > /dev/null /etc/systemd/system/plymouth-luks-unlock-fail-hint.sh << 'EOF'
#!/bin/sh
# /etc/systemd/system/plymouth-luks-unlock-fail-hint.sh

is_delete=1
while true ; do
    for FILE in /run/systemd/ask-password/ask.* ; do
        # If it appears again after deletion, it means the unlock has failed.
        if [ -f "$FILE" ] && [ $is_delete -eq 0 ] && grep -q "Please enter passphrase for disk" "$FILE" ; then
            echo "unlock FAILED"
            plymouth display-message --text="cryptsetup: unlock FAILED"
            is_delete=1
        fi
        # Wait for its ask file to appear until it is deleted
        if [ -f "$FILE" ] && grep -q "Please enter passphrase for disk" "$FILE" ; then
            echo "found ask file!"
            echo "$FILE"
            while [ -f "$FILE" ] ; do
                sleep 0.1
            done
            echo "ask file delete!"
            is_delete=0
        fi
    done
    sleep 0.1
done
EOF
sudo chmod +x /etc/systemd/system/plymouth-luks-unlock-fail-hint.sh

sudo tee > /dev/null /etc/systemd/system/plymouth-luks-unlock-fail-hint.service << 'EOF'
# /etc/systemd/system/plymouth-luks-unlock-fail-hint.service

[Unit]
DefaultDependencies=no
Before=initrd.target
[Service]
ExecStart=/etc/systemd/system/plymouth-luks-unlock-fail-hint.sh
[Install]
WantedBy=initrd.target
```
```
# /etc/systemd/system/systemd-cryptsetup@.service.d/plymouth-luks-unlock-success-hint.conf
[Service]
ExecStartPost=/bin/sh -c 'plymouth display-message --text="cryptsetup: %I set up successfully"'
[Unit]
Wants=plymouth-luks-unlock-fail-hint.service
After=plymouth-luks-unlock-fail-hint.service
EOF

sudo tee > /dev/null /etc/systemd/system/systemd-cryptsetup@.service.d/plymouth-luks-unlock-success-hint.conf << 'EOF'
# /etc/systemd/system/systemd-cryptsetup@.service.d/plymouth-luks-unlock-success-hint.conf

[Service]
ExecStartPost=/bin/sh -c 'plymouth display-message --text="cryptsetup: %I set up successfully"'
[Unit]
Wants=plymouth-luks-unlock-fail-hint.service
After=plymouth-luks-unlock-fail-hint.service
EOF
sudo sed -i '/^FILES=/ s#\(.*\))#\1 /etc/systemd/system/systemd-cryptsetup@.service.d/plymouth-luks-unlock-success-hint.conf)#' /etc/mkinitcpio.conf
sudo sed -i '/^FILES=/ s#\(.*\))#\1 /etc/systemd/system/plymouth-luks-unlock-fail-hint.service)#' /etc/mkinitcpio.conf
sudo sed -i '/^FILES=/ s#\(.*\))#\1 /etc/systemd/system/plymouth-luks-unlock-fail-hint.sh )#' /etc/mkinitcpio.conf
sudo mkinitcpio -P

echo "[Unit]
Description=Wait for the Plymouth boot animation to finish
Before=plymouth-quit.service display-manager.service

[Service]
Type=oneshot
ExecStart=/usr/bin/sleep 12

[Install]
WantedBy=plymouth-start.service" | sudo tee /etc/systemd/system/plymouth-wait-for-boot-animation.service
sudo systemctl enable plymouth-wait-for-boot-animation.service

echo "[Unit]
Description=Wait for the Plymouth shutdown animation to finish
DefaultDependencies=no
Before=systemd-poweroff.service systemd-reboot.service systemd-halt.service

[Service]
Type=oneshot
ExecStart=/usr/bin/sleep 11

[Install]
WantedBy=plymouth-poweroff.service plymouth-reboot.service plymouth-halt.service" | sudo tee /etc/systemd/system/plymouth-wait-for-shutdown-animation.service
sudo systemctl enable plymouth-wait-for-shutdown-animation.service

sudo sed -i '/^FILES=/ s#\(.*\))#\1/etc/systemd/system/plymouth-wait-for-boot-animation.service)#' /etc/mkinitcpio.conf
sudo sed -i '/^FILES=/ s#\(.*\))#\1 /etc/systemd/system/plymouth-wait-for-shutdown-animation.service )#' /etc/mkinitcpio.conf
sudo mkinitcpio -P

# sddm 主题
sudo pacman -S --needed --noconfirm sddm qt6-svg qt6-virtualkeyboard qt6-multimedia-ffmpeg 7zip
7z x sddm/plana/Backgrounds/plana.7z.001 -osddm/plana/Backgrounds/
sudo cp sddm/plana/Fonts/NotoSansMono-VariableFont_wdth,wght.ttf /usr/share/fonts/ # 安装字体
sudo cp -r sddm/plana /usr/share/sddm/themes
echo "[Theme]
Current=plana" | sudo tee /etc/sddm.conf
[ -d /etc/sddm.conf.d ] || sudo mkdir /etc/sddm.conf.d
echo "[General]
InputMethod=qtvirtualkeyboard" | sudo tee /etc/sddm.conf.d/virtualkbd.conf

# 壁纸
mkdir -p $HOME/Wallpapers/
fname=plana-wallpaper.png
[ -f "$HOME/Wallpapers/$fname" ] && fname=plana-wallpaper.$(uuidgen).png
cp wallpaper.png "$HOME/Wallpapers/$fname"
waypaper --wallpaper "$HOME/Wallpapers/$fname"

# fcitx5 主题
cp -r fcitx5/OriDark "$HOME/.local/share/fcitx5/themes/"
echo "Please manually choose a theme."
fcitx5-configtool

# hyprlock 主题
cp hyprlock/* ~/.config/hypr/

cd ..
rm -rf plana-themes

# dotfiles
git clone --recursive https://github.com/tiandic/dotfiles.git ~/dotfiles
cd ~/dotfiles

back_config() {
  local name="$1"
  [ -e "$HOME/.config/${name}" ] && mv "$HOME/.config/${name}" "$HOME/.config/.${name}.$(date +'%Y-%m-%d_%H:%M.%S').bak"
}

yay -S --needed --noconfirm td-fcitx5-rime-git
sudo pacman -S --needed --noconfirm stow zsh nvim

for n in "niri" "rofi" "waybar" "kitty" "nvim"; do
  back_config "$n"
  stow "$n"
done

[ -e ~/.zshrc ] && mv ~/.zshrc "$HOME/.zshrc.$(date +"%Y-%m-%d_%H:%M.%S").bak"
chsh -s /bin/zsh
stow zsh
stow fctix5-rime

# firefox
sudo pacman -S --needed --noconfirm firefox firefox-i18n-zh-cn wget

firefox &
pid=$!
sleep 5
kill $pid
base="$HOME/.config/mozilla/firefox"
d=$(awk -F= '/^\[Install/{f=1} f&&/^Default=/{print $2; exit}' "$base/profiles.ini")
cd "$base/$d"
wget https://raw.githubusercontent.com/yokoffing/Betterfox/main/user.js
curl -fsSL https://raw.githubusercontent.com/tiandic/my-archlinux/main/data/firefox/chrome.7z -o chrome.7z
7z x chrome.7z
rm chrome.7z

# 配置 Win键 打开 rofi
yay -S --noconfirm --needed keyd
echo "# /etc/keyd/default.conf

[ids]
*

[global]
overload_tap_timeout = 300

[main]
leftmeta = overload(meta, macro(leftmeta+0))" | sudo tee /etc/keyd/default.conf
sudo systemctl enable --now keyd.service

# 全局中文
echo "LANG=zh_CN.UTF-8" | sudo tee /etc/locale.conf

# LUKS 尝试解密次数 无限制
sudo python3 -c '
with open("/etc/default/grub") as f:
    lines=f.readlines()

out_lines=[]

for line in lines:
    if not line.startswith("GRUB_CMDLINE_LINUX="):
        out_lines.append(line)
    else:
        if line.count("\"")!=2:
            print("Please manually add \"rd.luks.options=tries=0\" to GRUB_CMDLINE_LINUX in \"/etc/default/grub\".")
            exit(1)
        else:
            idx=line.rfind("\"")
            out_lines.append(line[:idx]+" rd.luks.options=tries=0"+line[idx:])

with open("/etc/default/grub","w") as f:
    for line in out_lines:
        f.write(line)
'

# 临时文件目录 (占用磁盘空间, 重启清空)
echo "D /home/${USER}/tmp 1777 root root -" | sudo tee /etc/tmpfiles.d/mytmp.conf
sudo systemd-tmpfiles --create

# 主机名
sudo hostnamectl set-hostname archlinux

# 关闭 BootNext
echo 'GRUB_DISABLE_BOOTNEXT=true' | sudo tee -a /etc/default/grub
sudo grub-mkconfig -o /boot/grub/grub.cfg
