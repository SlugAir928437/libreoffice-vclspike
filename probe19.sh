#!/bin/bash
cd /home/huang/core || exit 1
echo '=== source of SvXMLExport ctor ==='
grep -rln 'SvXMLExport::SvXMLExport' --include=*.cxx . | head -5
echo '=== which mk includes it ==='
grep -rn 'svxmlexport' --include=*.mk . | head -5
echo '=== xmloff mk files ==='
ls xmloff/*.mk
