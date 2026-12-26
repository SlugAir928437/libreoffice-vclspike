#!/bin/bash
# 运行并只打印关键日志
bash /home/huang/vclspike/run.sh > /home/huang/vclspike-run.out 2>&1
grep -aE "VclSpike|GTK Runtime|libreofficekit|Fatal signal|backtrace|#0|abort|CRITICAL" /home/huang/vclspike-run.out | head -40
