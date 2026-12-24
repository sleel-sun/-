#!/usr/bin/env python3
"""往已挂载的 DMG 卷根写入 Finder 的 .DS_Store（图标视图 / 窗口 bounds / 背景图 / 图标位置）。

GitHub Actions 的 macOS runner 没有 Finder 自动化权限，osascript 往往写不出 .DS_Store，
这时由 dmg.mjs 调用本脚本做程序化兜底。依赖纯 Python 的 ds_store 与 mac_alias：

    python3 -m pip install --user ds_store mac_alias

用法：python3 write-dsstore.py '<json 配置>'
"""

import json
import os
import sys


def build_options(cfg):
    mount_dir = cfg['mountDir']
    background = cfg['backgroundPath']
    app_name = cfg['appName']
    applications_name = cfg['applicationsName']
    positions = cfg['positions']
    window = cfg['window']

    return {
        'dsstore': os.path.join(mount_dir, '.DS_Store'),
        'background': background,
        'icon_locations': {
            app_name: (positions['app']['x'], positions['app']['y']),
            applications_name: (positions['applications']['x'], positions['applications']['y']),
        },
        'window_rect': (window['x'], window['y'], window['width'], window['height']),
        'icon_size': float(cfg['iconSize']),
        'text_size': float(cfg['textSize']),
    }


def main():
    if len(sys.argv) != 2:
        print('usage: write-dsstore.py <json>', file=sys.stderr)
        return 2
    cfg = json.loads(sys.argv[1])
    opts = build_options(cfg)

    # 延迟导入：缺少 ds_store / mac_alias 时由 dmg.mjs 捕获并回退为普通 DMG。
    from ds_store import DSStore
    from mac_alias import Alias

    background = opts['background']
    if not os.path.isfile(background):
        raise FileNotFoundError(background)
    alias = Alias.for_file(background)

    x, y, w, h = opts['window_rect']
    bwsp = {
        'ShowStatusBar': False,
        'WindowBounds': '{{%d, %d}, {%d, %d}}' % (x, y, w, h),
        'ContainerShowSidebar': False,
        'PreviewPaneVisibility': False,
        'SidebarWidth': 200,
        'ShowTabView': False,
        'ShowToolbar': False,
        'ShowPathbar': False,
        'ShowSidebar': False,
    }
    icvp = {
        'viewOptionsVersion': 1,
        'backgroundType': 2,
        'backgroundColorRed': 1.0,
        'backgroundColorGreen': 1.0,
        'backgroundColorBlue': 1.0,
        'gridOffsetX': 0.0,
        'gridOffsetY': 0.0,
        'gridSpacing': 100.0,
        'arrangeBy': 'none',
        'showIconPreview': True,
        'showItemInfo': False,
        'labelOnBottom': True,
        'textSize': opts['text_size'],
        'iconSize': opts['icon_size'],
        'scrollPositionX': 0.0,
        'scrollPositionY': 0.0,
        'backgroundImageAlias': alias.to_bytes(),
    }

    # 'w+' 会清空已有 .DS_Store，避免留下 osascript 半写的旧文件。
    with DSStore.open(opts['dsstore'], 'w+') as d:
        d['.']['vSrn'] = ('long', 1)
        d['.']['bwsp'] = bwsp
        d['.']['icvp'] = icvp
        d['.']['icvl'] = (b'type', b'icnv')
        for name, (px, py) in opts['icon_locations'].items():
            d[name]['Iloc'] = (int(px), int(py))
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as exc:  # noqa: BLE001 - CLI 兜底，异常交给调用方
        print('[write-dsstore] %s: %s' % (type(exc).__name__, exc), file=sys.stderr)
        sys.exit(1)
