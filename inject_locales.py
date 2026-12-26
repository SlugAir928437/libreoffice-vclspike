#!/usr/bin/env python3
"""向 main.xcd 中 Setup 组件的 Office 分组注入 InstalledLocales 语言项。

正常安装时这一步由 langpack 的 xcu/xcd 完成；我们的构建 --with-lang 为空，
没有 langpack 数据，导致 desktop::langselect::prepareLocale() 找不到任何
可用 UI 语言而中止启动。注意必须注入到 <oor:component-data oor:name="Setup">
的数据段里，而不是前面的 <oor:component-schema>（那里只允许 schema 元素）。
"""
import re
import sys

SET_SNIPPET = (
    '<node oor:name="InstalledLocales">%s</node>'
)
ITEM_SNIPPET = (
    '<node oor:name="%s" oor:op="replace">'
    '<prop oor:name="Origin"><value>OpenOffice.org</value></prop>'
    '</node>'
)


def main(path, langs):
    with open(path, encoding='utf-8') as f:
        text = f.read()

    data = re.search(r'<oor:component-data[^>]*oor:name="Setup"[^>]*>', text)
    if not data:
        print('Setup component-data 未找到', file=sys.stderr)
        return 1
    start = data.end()

    snippet = SET_SNIPPET % ''.join(ITEM_SNIPPET % lang for lang in langs)
    # 找到 data 段中的 <node oor:name="InstalledLocales">，按 node 嵌套深度找到完整块
    m = re.search(r'<node\s+oor:name="InstalledLocales"', text[start:])
    if m:
        open_at = start + m.start()
        token_re = re.compile(r'<node\b[^>]*?(/?)>|</node>')
        depth = 0
        end_at = -1
        for t in token_re.finditer(text, open_at):
            if t.group(0) == '</node>':
                depth -= 1
                if depth == 0:
                    end_at = t.end()
                    break
            elif t.group(1) == '/':
                if depth == 0:
                    end_at = t.end()
                    break
            else:
                depth += 1
        if end_at > 0:
            text = text[:open_at] + snippet + text[end_at:]
            with open(path, 'w', encoding='utf-8') as f:
                f.write(text)
            print('InstalledLocales 更新：%s' % ','.join(langs))
            return 0

    office = re.search(r'<node oor:name="Office">', text[start:])
    if not office:
        print('Setup/Office 未找到', file=sys.stderr)
        return 1
    insert_at = start + office.end()
    text = text[:insert_at] + snippet + text[insert_at:]
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
    print('InstalledLocales 注入：%s' % ','.join(langs))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1], sys.argv[2:]))
