#!/bin/bash
# 为 x86_64 配置 LO（autogen），日志写到 /home/huang/lo-configure-x64.log
exec > /home/huang/lo-configure-x64.log 2>&1
exec bash /home/huang/lo_configure_x64.sh
