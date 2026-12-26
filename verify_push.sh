#!/bin/bash
echo "=== libreoffice-core main ==="
gh api repos/SlugAir928437/libreoffice-core/commits/main --jq '.sha[0:9]'
gh api repos/SlugAir928437/libreoffice-core/commits/main --jq '.commit.message' | head -2
echo "=== libreoffice-vclspike main ==="
gh api repos/SlugAir928437/libreoffice-vclspike/commits/main --jq '.sha[0:9]'
gh api repos/SlugAir928437/libreoffice-vclspike/commits/main --jq '.commit.message' | head -2
echo "=== local status ==="
cd /home/huang/vclspike && git status --short | head -5
cd /home/huang/core && git status --short | head -5
echo DONE
