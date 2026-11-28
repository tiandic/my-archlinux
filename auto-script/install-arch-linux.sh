#!/bin/bash
set -euo pipefail

is_UEFI="false"
DISK="$1"

if [[ ! -b "$DISK" ]] ; then
    echo "Usage: $0 <disk path>"
    exit 1
fi

[ -d /sys/firmware/efi ] && is_UEFI="true"

# 创建分区
sgdisk --zap-all "$DISK"

if [ $is_UEFI = 'true' ]; then
    sgdisk -n "1:0:+512M" -t "1:ef00" -c "1:EFI" "$DISK"
else
    sgdisk -n "1:0:+1M" -t "1:ef02" -c "1:BIOS boot" "$DISK"
fi
sgdisk -n "2:0:+2G" -t "2:8300" -c "2:boot" "$DISK"
sgdisk -n "3:0:0" -t "3:8309" -c "3:luks" "$DISK"
partprobe "$DISK"

if [[ "$DISK" == *nvme* ]] ; then
    EFI_PART="${DISK}p1"
    BOOT_PART="${DISK}p2"
    LUKS_PART="${DISK}p3"
else
    EFI_PART="${DISK}1"
    BOOT_PART="${DISK}2"
    LUKS_PART="${DISK}3"
fi

# 格式化加密分区并设置密码
cryptsetup luksErase "$LUKS_PART" # 确保清除原有数据
cryptsetup luksFormat "$LUKS_PART"
cryptsetup open "$LUKS_PART" cryptroot

# 格式化分区
[ $is_UEFI = true ] && mkfs.fat -F32 "$EFI_PART"
mkfs.ext4 "$BOOT_PART"
mkfs.btrfs /dev/mapper/cryptroot
mount /dev/mapper/cryptroot /mnt
btrfs subvolume create /mnt/@{,home,swap}
umount /mnt

# 挂载分区
mount -o subvol=@,compress=zstd,noatime,space_cache=v2,discard=async /dev/mapper/cryptroot /mnt

mkdir -p /mnt/{home,swap,boot}

mount "$BOOT_PART" /mnt/boot
[ $is_UEFI = true ] && mkdir /mnt/boot/efi
[ $is_UEFI = true ] && mount "$EFI_PART" /mnt/boot/efi

mount -o subvol=@home,compress=zstd,space_cache=v2,discard=async /dev/mapper/cryptroot /mnt/home
mount -o subvol=@swap,noatime,space_cache=v2 /dev/mapper/cryptroot /mnt/swap

# 安装系统
pacstrap -K /mnt base linux linux-firmware networkmanager vim tmux grub btrfs-progs
[ $is_UEFI = true ] && pacstrap /mnt efibootmgr 

genfstab -U /mnt >> /mnt/etc/fstab

LUKS_UUID=$(blkid -s UUID -o value "$LUKS_PART")

# root 密码
while true ; do
    read -rsp "Set root password: " PASSWORD
    echo
    read -rsp "Enter password again: " PASSWORD2
    echo

    if [[ "$PASSWORD" == "$PASSWORD2" ]] ; then
        break
    fi
    echo "The passwords entered twice do not match!"
done

echo "root:${PASSWORD}" | arch-chroot /mnt chpasswd

arch-chroot /mnt /bin/bash << EOF
# 时间
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
hwclock --systohc

# 本地化
sed -i 's/#en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf

# 网络
systemctl enable NetworkManager

# initramfs
sed -i 's/^HOOKS=(.*/HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)/'  /etc/mkinitcpio.conf
mkinitcpio -P

# grub
if [ $is_UEFI = true ]; then
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=arch
else
    grub-install ${DISK}
fi
sed -i "s/^GRUB_CMDLINE_LINUX=.*/GRUB_CMDLINE_LINUX=\"rd.luks.name=${LUKS_UUID}=cryptroot root=\/dev\/mapper\/cryptroot\"/" /etc/default/grub
grub-mkconfig -o /boot/grub/grub.cfg

EOF

