#!/bin/bash
# 用硬链接复制出 x86_64 的独立构建树，避免污染 aarch64 的 workdir/instdir。
#   CORE_SRC  源树，默认 /home/huang/core
#   CORE_X64  目标树，默认 /home/huang/core-x64
set -e
CORE_SRC=${CORE_SRC:-/home/huang/core}
CORE_X64=${CORE_X64:-/home/huang/core-x64}
if [ -d "$CORE_X64" ]; then
  echo "$CORE_X64 already exists"
else
  cp -al "$CORE_SRC" "$CORE_X64"
fi
cd "$CORE_X64"
# 只删除副本里的生成物/构建目录；硬链接计数减一，原树内容不受影响。
# 注意 config_host.mk.in 是仓库里的模板文件（带 @SRC_ROOT@），不能删。
rm -rf workdir workdir_for_build instdir instdir_for_build
rm -f config_host.mk config.log config.status autogen.lastrun
rm -f aclocal.m4 configure Makefile
echo SETUP_OK
du -sh "$CORE_X64"
