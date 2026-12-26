#!/bin/bash
cd /home/huang/core || exit 1
echo '=== search messages ==='
grep -rn 'missing "uri"\|missing .uri.\|"uri" attribute' --include=*.cxx --include=*.hxx . 2>/dev/null | head -10
echo '=== readRdbFile ==='
grep -rn -A30 'ServiceManager::readRdbFile' cppuhelper/source/servicemanager.cxx | head -60
