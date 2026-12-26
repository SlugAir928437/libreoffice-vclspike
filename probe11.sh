#!/bin/bash
cd /home/huang/core || exit 1
grep -n 'uri' cppuhelper/source/servicemanager.cxx | head -30
