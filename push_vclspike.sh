#!/bin/bash
# 把宿主工程（/home/huang/vclspike）纳入版本控制并推到 GitHub
set -e
cd /home/huang/vclspike

if [ ! -d .git ]; then
  git init -b main
fi
git add -A
echo "=== 将提交的文件数: $(git diff --cached --name-only | wc -l) ==="
git diff --cached --stat | tail -5
git -c user.name=FreshingAir -c user.email=hzy2648@outlook.com \
    commit -m "Android: host the LibreOffice desktop UI on GTK4" \
    -m "Host main (demo.cxx) that boots desktop::Desktop inside GTK's Android runtime, plus the assemble pipeline (rdb/ui-config packaging, static component maps, link + symbol stubs) and the Gradle project used to build the APK." || true
git log --oneline -1

if ! git remote get-url origin >/dev/null 2>&1; then
  git remote add origin git@github.com:SlugAir928437/libreoffice-vclspike.git
fi
git push -u origin main 2>&1 | tail -6
