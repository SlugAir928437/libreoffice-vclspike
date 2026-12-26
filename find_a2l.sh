#!/bin/bash
ls -1 /home/huang/gtk/.pixiewood/root/bin 2>/dev/null | head -50
echo "---"
find /home/huang -maxdepth 6 -name "llvm-addr2line*" -type f 2>/dev/null | head -10
echo "---"
ls /home/huang/gtk/.pixiewood/ 2>/dev/null
echo "---"
ls /home/huang/gtk/.pixiewood/root 2>/dev/null
