#!/bin/bash
grep -a 'VclText' /home/huang/vclspike-logcat-font.txt | head -6
echo "--- paint status ---"
grep -a -E 'TriggerPaintEvent done|src_status|damaged 24,24' /home/huang/vclspike-logcat-font.txt | head -8
