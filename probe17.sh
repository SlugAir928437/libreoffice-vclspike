#!/bin/bash
cd /home/huang/core || exit 1
for m in avmedia xmloff xo ucb package deployment i18npool lng unoxml filter sfx2 svtools uui; do
    echo "--- $m"
    ls "$m"/Library_*.mk 2>/dev/null | sed 's/.*Library_//; s/\.mk//' | tr '\n' ' '
    echo
done
