#!/bin/bash

user_name="$(whoami)"
sudo_no_passwd=false

# 判断是为整个用户还是单独程序
while IFS= read -r -p "为当前用户($user_name)设置sudo免密?(y/N): " sudo_no_passwd_str ; do
  sudo_no_passwd_str="${sudo_no_passwd_str,,}"
  if [[ "$sudo_no_passwd_str" == "y" ]] ; then
    sudo_no_passwd=true
    break
  elif [[ "$sudo_no_passwd_str" == "n" || "$sudo_no_passwd_str" == "" ]] ; then
    sudo_no_passwd=false
    break
  fi
done

# 整个用户
if $sudo_no_passwd ; then
  echo "${user_name} ALL=(ALL) NOPASSWD: ALL" | sudo tee -a "/etc/sudoers.d/${user_name}_nopasswd" >/dev/null
  exit 0
fi

# 单独程序
while IFS= read -e -r -p "为当前用户($user_name)的指定程序设置sudo免密(输入绝对路径, 有空格则使用\\转义): " exec_path ; do
  [ -f "$exec_path" ] && break
  [[ "$exec_path" == /* ]] && break
  echo "路径无效!"
done

echo "${user_name} ALL=(ALL) NOPASSWD: ${exec_path}" | sudo tee -a "/etc/sudoers.d/${user_name}_nopasswd" >/dev/null
sudo chmod 440 "/etc/sudoers.d/${user_name}_nopasswd" 
