#!/bin/bash
# 校验脚本语法与 workflow YAML
set -e
cd /home/huang/vclspike
for f in link.sh find_missing_syms.sh gen_stubs.sh assemble.sh gen_uiconfig.sh build_apk.sh ci/build-gtk4.sh ci/build-lo-libs.sh; do
    bash -n "$f" && echo "ok  $f"
done
python3 -m py_compile gen_maps.py merge_rdb.py inject_locales.py && echo "ok  python"
python3 - <<'PY'
import sys
try:
    import yaml
except ImportError:
    print("pyyaml missing"); sys.exit(0)
for p in ["/home/huang/core/.github/workflows/android-desktop-ui.yml",
          "/home/huang/core/.github/workflows/android-build.yml"]:
    with open(p) as fh:
        d = yaml.safe_load(fh)
    print("yaml ok", p, "jobs:", list(d.get("jobs", {})))
PY
