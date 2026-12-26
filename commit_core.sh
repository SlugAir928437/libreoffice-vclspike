#!/bin/bash
# 提交并推送 LO 源码仓里本轮的 Android/GTK4 适配改动
set -e
cd /home/huang/core
git add -A
git commit -F /home/huang/commitmsg.txt
git log --oneline -1
