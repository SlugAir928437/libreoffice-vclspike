#!/bin/bash
echo "=== Gdk/Gsk/GTK 警告与渲染相关 ==="
grep -aE "Gdk|Gsk|Gtk|EGL|GL |cairo|surface|Surface" /home/huang/vclspike-logcat.txt | grep -v "InputManager\|SurfaceControl\|screenshot\|DigestGenerator" | tail -40
