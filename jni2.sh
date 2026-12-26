#!/bin/bash
sed -n '1984,2050p' /home/huang/vclspike-logcat.txt | sed 's/^.*F DEBUG   : *//' | head -60
