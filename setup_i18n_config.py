#!/usr/bin/env python3
"""同步 LibreOffice 构建配置中的多语言设置（幂等）。"""
import os
import re
import shutil
import sys
from pathlib import Path

DEFAULT_LANGS = ["zh-CN", "zh-TW", "ja", "ko", "de", "fr", "es", "pt-BR", "ru", "it"]


def main():
    if len(sys.argv) < 2:
        print("usage: setup_i18n_config.py CORE [lang ...]", file=sys.stderr)
        return 2
    core = Path(sys.argv[1])
    langs = sys.argv[2:] or DEFAULT_LANGS
    with_en = []
    for lang in langs + ["en-US"]:
        if lang not in with_en:
            with_en.append(lang)
    with_str = " ".join(with_en)

    lang_mk = core / "config_host_lang.mk"
    s = lang_mk.read_text()
    s = re.sub(r"(?m)^WITH_LANG=.*$", "WITH_LANG=" + with_str, s)
    s = re.sub(r"(?m)^WITH_LANG_LIST=.*$", "WITH_LANG_LIST=" + with_str, s)
    lang_mk.write_text(s)

    langs_h = core / "config_host/config_langs.h"
    s = langs_h.read_text()
    s = re.sub(r'(?m)^#define WITH_LANG "[^"]*"',
               '#define WITH_LANG "' + with_str + '"', s)
    langs_h.write_text(s)

    host_mk = core / "config_host.mk"
    s = host_mk.read_text()
    msgfmt = shutil.which("msgfmt") or "/usr/bin/msgfmt"
    msguniq = shutil.which("msguniq") or "/usr/bin/msguniq"
    if re.search(r"(?m)^export MSGFMT=\s*$", s):
        s = re.sub(r"(?m)^export MSGFMT=\s*$", "export MSGFMT=" + msgfmt, s)
    elif "export MSGFMT=" not in s:
        s += "export MSGFMT=" + msgfmt + "\n"
    if re.search(r"(?m)^export MSGUNIQ=\s*$", s):
        s = re.sub(r"(?m)^export MSGUNIQ=\s*$", "export MSGUNIQ=" + msguniq, s)
    elif "export MSGUNIQ=" not in s:
        s += "export MSGUNIQ=" + msguniq + "\n"
    host_mk.write_text(s)
    print("i18n config:", with_str)
    return 0


if __name__ == "__main__":
    sys.exit(main())
