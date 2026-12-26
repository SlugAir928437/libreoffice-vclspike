#!/bin/bash
grep -a 'scene=' /home/huang/vclspike-logcat-font.txt | head -3
echo "---"
grep -a 'forced font' /home/huang/vclspike-logcat-font.txt | head -3
echo "---"
grep -a 'label font' /home/huang/vclspike-logcat-font.txt | head -3
