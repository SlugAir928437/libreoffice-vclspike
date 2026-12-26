#!/usr/bin/env python3
# 把若干个 .component（新格式 XML）合并进 base rdb，输出合并后的 services.rdb
# 同一个组件库（uri）可以有多个 .component 文件（例如 package2.component 与 xstor.component
# 都挂在 libpackage2lo.a 下），因此不能按 (uri, loader) 整块去重，必须按 implementation name 合并。
import os
import sys
import copy
import xml.etree.ElementTree as ET

NS = 'http://openoffice.org/2010/uno-components'
ET.register_namespace('', NS)
Q = '{%s}' % NS

PROG = os.environ.get('LO_PROG', '/home/huang/core/instdir/program')

base = sys.argv[1]
out = sys.argv[2]
extra = sys.argv[3:]

tree = ET.parse(base)
root = tree.getroot()

# key -> (component element, set of implementation names)
have = {}
for comp in root.findall(Q + 'component'):
    key = (comp.get('uri'), comp.get('loader'))
    impls = {i.get('name') for i in comp.findall(Q + 'implementation')}
    if key in have:
        have[key][1].update(impls)
    else:
        have[key] = (comp, impls)

added = 0
skipped_files = 0
for path in extra:
    src = ET.parse(path).getroot()
    for comp in src.findall(Q + 'component'):
        uri = comp.get('uri') or ''
        # 只合并"确实链接进来的库"，否则运行时会去找不存在的组件
        if uri and not os.path.exists(os.path.join(PROG, uri)):
            skipped_files += 1
            continue
        key = (uri, comp.get('loader'))
        impls = comp.findall(Q + 'implementation')
        if key not in have:
            newcomp = copy.deepcopy(comp)
            root.append(newcomp)
            have[key] = (newcomp, {i.get('name') for i in impls})
            added += len(impls) if impls else 1
            continue
        existing_comp, existing_names = have[key]
        new_impls = [i for i in impls if i.get('name') not in existing_names]
        if not new_impls:
            continue
        for i in new_impls:
            existing_comp.append(copy.deepcopy(i))
            existing_names.add(i.get('name'))
            added += 1

tree.write(out, encoding='UTF-8', xml_declaration=True)
print('merged %d implementations (skipped %d unlinking components) from %d files -> %s'
      % (added, skipped_files, len(extra), out))