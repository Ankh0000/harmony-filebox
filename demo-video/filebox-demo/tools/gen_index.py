# -*- coding: utf-8 -*-
"""生成 filebox-demo 的 HyperFrames 合成（index.html）与截图素材。

用法：python tools/gen_index.py
- 按分镜表生成 index.html：场景、GSAP 时间线、聚焦推近与高亮框
- 截图素材已在 assets/shots/ 中，默认直接复用；设置环境变量 FILEBOX_SHOTS
  指向原始实机截图目录时，会按 ASSETS 映射重新拷贝覆盖
时间线完全由分镜表推导，改分镜后重新运行即可。
"""
import html
import os
import shutil

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
SHOTS_DIR = os.path.join(PROJ, 'assets', 'shots')
SRC_DIR = os.environ.get('FILEBOX_SHOTS', '')

FRAME_W, FRAME_H = 1920, 1080
SRC_W, SRC_H = 1280, 720

# 版式：split = 左文右图；wide = 居中大图 + 底部说明
LAYOUT = {
    'split': dict(px=520, py=162, pw=1344, ph=756),
    'wide': dict(px=256, py=120, pw=1408, ph=792),
}

# 素材：语义名 -> 原始截图名
ASSETS = {
    'files-all': 's1.jpeg',
    'files-all-bg': 's1.jpeg',
    'files-list': 'c3.jpeg',
    'files-menu': 's10.jpeg',
    'files-vaulted': 's11.jpeg',
    'files-search': 'e1.jpeg',
    'files-search-card': 'e1.jpeg',
    'storage-summary': 'st1.jpeg',
    'storage-recycle': 'st3.jpeg',
    'storage-shard': 'st7.jpeg',
    'storage-confirm': 'st8.jpeg',
    'storage-cleaned': 'st9.jpeg',
    'vault-setup': 's4.jpeg',
    'vault-item': 's12.jpeg',
    'vault-wrong': 's14.jpeg',
    'vault-unlocked': 's19.jpeg',
    'vault-menu': 's20.jpeg',
    'vault-restored': 'v7.jpeg',
    'vault-delete': 'v2.jpeg',
    'vault-passwd': 'cp4.jpeg',
    'suggest-empty': 'sg1.jpeg',
    'suggest-list': 'sg2.jpeg',
    'gallery-open': 'op1.jpeg',
    'gallery-open-card': 'op1.jpeg',
    'desktop-icon': 'h1.jpeg',
    'desktop-menu': 'h2.jpeg',
    'card-preview': 'h3.jpeg',
    'card-live': 'h6.jpeg',
}

# 分镜表。focus = (cx, cy, zoom)：zoom 相对版式基准比例，cx/cy 为原图坐标
STORY = [
    dict(kind='intro', dur=9.0),

    dict(kind='chapter', dur=3.2, no='01', title='基础功能',
         sub='单设备文件管理 · 浏览 / 操作 / 搜索 / 分类'),

    dict(kind='shot', layout='split', dur=5.5, img='files-all', chip='01 · 基础功能',
         title='文件浏览与分类查看',
         bullets=['全部 / 图片 / 文档 / 音频 / 视频 / 压缩包 / 其他',
                  '设备目录与导入文件',
                  '缩略图 · 大小 · 修改时间'],
         focus=(427, 320, 1.5)),
    dict(kind='shot', layout='split', dur=5.0, img='files-list', chip='01 · 基础功能',
         title='文件列表与元信息',
         bullets=['滚动浏览全部文件', '图片缩略图与类型图标', '大小、时间与所在目录'],
         focus=(427, 320, 1.5)),
    dict(kind='shot', layout='split', dur=5.0, img='files-menu', chip='01 · 基础功能',
         title='基本文件操作',
         bullets=['重命名 / 复制 / 移动', '加密到保险箱 / 分享至应用', '导出副本 / 删除'],
         focus=(960, 331, 2.0), ring=(1077, 171, 187, 320)),
    dict(kind='shot', layout='split', dur=4.5, img='files-vaulted', chip='01 · 基础功能',
         title='加密移入保险箱',
         bullets=['原文件从文件库移除', '生成密文与索引条目'],
         focus=(290, 350, 2.2), ring=(173, 287, 134, 22)),
    dict(kind='shot', layout='split', dur=4.5, img='files-search', chip='01 · 基础功能',
         title='按名称搜索',
         bullets=['输入即筛选', '搜索框聚焦与软键盘'],
         focus=(400, 400, 1.6), ring=(173, 200, 214, 40)),

    dict(kind='chapter', dur=3.2, no='02', title='存储分析',
         sub='空间占用 · 分类占比 · 可回收项'),

    dict(kind='shot', layout='split', dur=5.5, img='storage-summary', chip='02 · 存储分析',
         title='空间占用与分类占比',
         bullets=['72.1 MB · 15 个文件', '按类型统计占比', '占用最大的文件排行'],
         focus=(457, 350, 1.4)),
    dict(kind='shot', layout='split', dur=5.0, img='storage-recycle', chip='02 · 存储分析',
         title='大文件与可回收空间',
         bullets=['按占用排序', '空文件夹 / 临时文件 / 残留分片'],
         focus=(853, 480, 1.5), ring=(1167, 620, 80, 33)),
    dict(kind='shot', layout='split', dur=5.0, img='storage-shard', chip='02 · 存储分析',
         title='识别残留分片',
         bullets=['.filebox-part-* 临时分片', '3 项 · 约 878.9 KB'],
         focus=(853, 480, 1.5)),
    dict(kind='shot', layout='split', dur=4.5, img='storage-confirm', chip='02 · 存储分析',
         title='一键清理确认',
         bullets=['将删除 3 项', '预计释放 878.9 KB'],
         focus=(613, 373, 1.8), ring=(453, 307, 320, 133)),
    dict(kind='shot', layout='split', dur=5.0, img='storage-cleaned', chip='02 · 存储分析',
         title='清理后即时刷新',
         bullets=['分类占比同步更新', '大文件列表与可回收项重算'],
         focus=(427, 420, 1.5)),

    dict(kind='chapter', dur=3.2, no='03', title='文件安全空间',
         sub='PBKDF2-SHA256 派生密钥 · AES-256-GCM 加密'),

    dict(kind='shot', layout='split', dur=5.0, img='vault-setup', chip='03 · 文件安全空间',
         title='启用加密空间',
         bullets=['密码至少 8 位', '密钥由密码派生，不落盘'],
         focus=(512, 370, 1.25)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-item', chip='03 · 文件安全空间',
         title='密文与索引',
         bullets=['已加密 1 个文件', '密文 .fbx + index.json'],
         focus=(396, 295, 1.7)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-wrong', chip='03 · 文件安全空间',
         title='错误密码被拒',
         bullets=['提示密码不正确', '解锁按钮保持禁用'],
         focus=(396, 295, 1.7)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-unlocked', chip='03 · 文件安全空间',
         title='正确密码解锁',
         bullets=['解锁后可见密文条目', '可还原或删除'],
         focus=(396, 295, 1.7)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-menu', chip='03 · 文件安全空间',
         title='还原或删除',
         bullets=['还原到文件库', '从加密空间删除'],
         focus=(960, 403, 2.0), ring=(1064, 353, 187, 100)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-restored', chip='03 · 文件安全空间',
         title='还原后自动刷新',
         bullets=['明文落盘后移除密文与索引', '文件页同步出现该文件'],
         focus=(427, 320, 1.5)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-delete', chip='03 · 文件安全空间',
         title='删除不可恢复',
         bullets=['密文删除后无法恢复'],
         focus=(640, 373, 1.8), ring=(453, 313, 374, 120)),
    dict(kind='shot', layout='split', dur=4.5, img='vault-passwd', chip='03 · 文件安全空间',
         title='修改密码',
         bullets=['旧密码立即失效', '新密码可解锁'],
         focus=(396, 295, 1.7)),

    dict(kind='chapter', dur=3.2, no='04', title='场景化智能服务',
         sub='时段建议 · 最近打开'),

    dict(kind='shot', layout='split', dur=4.5, img='suggest-empty', chip='04 · 场景化建议',
         title='建议页空状态',
         bullets=['打开几个文件后', '按时段给出建议'],
         focus=(427, 320, 1.5)),
    dict(kind='shot', layout='split', dur=5.5, img='suggest-list', chip='04 · 场景化建议',
         title='时段建议与最近打开',
         bullets=['下午 · 工作时段 · 14:06', '最近打开 旅行视频.mp4', '打开次数与时间'],
         focus=(400, 305, 1.6), ring=(15, 230, 235, 80)),
    dict(kind='shot', layout='wide', dur=4.5, img='gallery-open', chip='04 · 场景化建议',
         title='系统图库打开', desc='点击文件行直接预览，打开记录写入最近使用',
         focus=(640, 360, 1.0)),

    dict(kind='chapter', dur=3.2, no='05', title='元服务卡片',
         sub='桌面卡片 · 搜索直达 · 最近文件直达'),

    dict(kind='shot', layout='wide', dur=4.5, img='desktop-icon', chip='05 · 元服务卡片',
         title='长按应用图标', desc='在桌面长按「文件匣」',
         focus=(440, 557, 2.2)),
    dict(kind='shot', layout='wide', dur=4.5, img='desktop-menu', chip='05 · 元服务卡片',
         title='选择「卡片」', desc='长按菜单 → 卡片',
         focus=(463, 540, 2.0), ring=(373, 624, 180, 23)),
    dict(kind='shot', layout='wide', dur=5.0, img='card-preview', chip='05 · 元服务卡片',
         title='卡片预览并添加', desc='在桌面搜索文件、查看最近打开与存储占用',
         focus=(600, 450, 1.5), ring=(493, 340, 214, 213)),
    dict(kind='shot', layout='wide', dur=5.5, img='card-live', chip='05 · 元服务卡片',
         title='卡片显示真实数据', desc='时段标签 · 最近打开 · 71.3 MB / 13 个文件 · 无需清理',
         focus=(797, 227, 2.4), ring=(687, 120, 220, 213)),
    dict(kind='shot', layout='split', dur=4.5, img='files-search-card', chip='05 · 元服务卡片',
         title='点卡片搜索框',
         bullets=['应用打开并聚焦搜索框', '软键盘直接弹出'],
         focus=(400, 400, 1.6), ring=(173, 200, 214, 40)),
    dict(kind='shot', layout='wide', dur=4.5, img='gallery-open-card', chip='05 · 元服务卡片',
         title='点卡片最近文件', desc='直接用系统图库打开该文件',
         focus=(640, 360, 1.0)),

    dict(kind='info', dur=10.0),
    dict(kind='outro', dur=7.0),
]

CHAPTER_COUNT = 5


def clamp(value, low, high):
    return max(low, min(high, value))


def focus_transform(layout_name, focus):
    """把 (cx, cy, zoom) 换算成 GSAP 的 x / y / scale，并夹住窗口不越出原图。"""
    lay = LAYOUT[layout_name]
    base = lay['pw'] / SRC_W
    cx, cy, zoom = focus
    half_w = SRC_W / (2.0 * zoom)
    half_h = SRC_H / (2.0 * zoom)
    cx = clamp(cx, half_w, SRC_W - half_w)
    cy = clamp(cy, half_h, SRC_H - half_h)
    x = -(cx - SRC_W / 2.0) * base * zoom
    y = -(cy - SRC_H / 2.0) * base * zoom
    return x, y, zoom, base


def ring_rect(layout_name, focus, ring):
    """高亮框：原图坐标 -> 面板坐标（按最终聚焦状态）。"""
    lay = LAYOUT[layout_name]
    x, y, zoom, base = focus_transform(layout_name, focus)
    half_w = SRC_W / (2.0 * zoom)
    half_h = SRC_H / (2.0 * zoom)
    cx = SRC_W / 2.0 - x / (base * zoom)
    cy = SRC_H / 2.0 - y / (base * zoom)
    left = (ring[0] - (cx - half_w)) * base * zoom
    top = (ring[1] - (cy - half_h)) * base * zoom
    return left, top, ring[2] * base * zoom, ring[3] * base * zoom


def esc(text):
    return html.escape(text, quote=False)


def build():
    os.makedirs(SHOTS_DIR, exist_ok=True)
    for name, src in ASSETS.items():
        dst_path = os.path.join(SHOTS_DIR, name + '.jpeg')
        src_path = os.path.join(SRC_DIR, src) if SRC_DIR else ''
        if src_path and os.path.exists(src_path):
            shutil.copyfile(src_path, dst_path)
        elif not os.path.exists(dst_path):
            raise SystemExit(
                '缺少截图素材：' + dst_path
                + '（可用环境变量 FILEBOX_SHOTS 指向原始截图目录）')

    scenes = []
    tweens = []
    cursor = 0.0
    chapter_index = 0

    for index, item in enumerate(STORY):
        start = round(cursor, 3)
        dur = item['dur']
        cursor += dur
        t0 = start
        kind = item['kind']
        track = index % 8

        if kind == 'intro':
            scenes.append(f'''
      <div class="clip scene intro" data-start="{start}" data-duration="{dur}" data-track-index="{track}">
        <img class="bg" src="assets/shots/files-all-bg.jpeg" alt="">
        <div class="veil"></div>
        <div class="chip">赛题五 · 难题攻关</div>
        <h1 class="t">文件匣<span>FileBox</span></h1>
        <div class="s">基于 OpenHarmony 的智能文件管理器</div>
        <div class="tags">
          <span>单设备文件管理</span><span>存储分析</span><span>文件安全空间</span>
          <span>场景化建议</span><span>元服务卡片</span>
        </div>
      </div>''')
            tweens.append(f'''
      tl.fromTo("#s{index} .bg", {{scale: 1.10}}, {{scale: 1.0, duration: 7.0, ease: "power1.out"}}, {t0});
      tl.fromTo("#s{index} .chip", {{x: -24}}, {{x: 0, duration: 0.6, ease: "power3.out"}}, {t0});
      tl.fromTo("#s{index} .t", {{scale: 1.06}}, {{scale: 1, duration: 1.2, ease: "power3.out"}}, {t0});
      tl.fromTo("#s{index} .s", {{opacity: 0, y: 24}}, {{opacity: 1, y: 0, duration: 0.6, ease: "power3.out"}}, {t0 + 0.5});
      tl.fromTo("#s{index} .tags span", {{opacity: 0, y: 18}}, {{opacity: 1, y: 0, duration: 0.45, ease: "power3.out", stagger: 0.14}}, {t0 + 1.2});
      tl.to("#s{index}", {{opacity: 0, duration: 0.4, ease: "power1.in"}}, {t0 + dur - 0.4});''')

        elif kind == 'chapter':
            chapter_index += 1
            scenes.append(f'''
      <div class="clip scene chapter" data-start="{start}" data-duration="{dur}" data-track-index="{track}">
        <div class="no">{esc(item['no'])}</div>
        <div class="t">{esc(item['title'])}</div>
        <div class="s">{esc(item['sub'])}</div>
        <div class="line"></div>
      </div>''')
            tweens.append(f'''
      tl.fromTo("#s{index} .no", {{opacity: 0, x: -80}}, {{opacity: 1, x: 0, duration: 0.55, ease: "power3.out"}}, {t0});
      tl.fromTo("#s{index} .t", {{opacity: 0, y: 30}}, {{opacity: 1, y: 0, duration: 0.55, ease: "power3.out"}}, {t0 + 0.12});
      tl.fromTo("#s{index} .s", {{opacity: 0, y: 22}}, {{opacity: 1, y: 0, duration: 0.5, ease: "power3.out"}}, {t0 + 0.28});
      tl.fromTo("#s{index} .line", {{scaleX: 0}}, {{scaleX: 1, duration: 0.6, ease: "power3.out"}}, {t0 + 0.2});
      tl.to("#s{index}", {{opacity: 0, duration: 0.3, ease: "power1.in"}}, {t0 + dur - 0.3});''')

        elif kind == 'shot':
            layout = item['layout']
            lay = LAYOUT[layout]
            x1, y1, zoom, base = focus_transform(layout, item['focus'])
            drift = 1.03
            ring_html = ''
            if item.get('ring'):
                left, top, width, height = ring_rect(layout, item['focus'], item['ring'])
                ring_html = (f'<div class="ring-layer" data-layout-allow-overflow><div class="ring" style="left:{left:.1f}px;'
                             f'top:{top:.1f}px;width:{width:.1f}px;height:{height:.1f}px"></div></div>')
            if layout == 'split':
                dots = ''.join('<i class="on"></i>' if i == chapter_index - 1 else '<i></i>'
                               for i in range(CHAPTER_COUNT))
                bullets = ''.join(f'<li>{esc(b)}</li>' for b in item['bullets'])
                body = f'''
        <div class="brand" data-layout-ignore><b>文件匣</b> FileBox</div>
        <div class="col">
          <div class="chip">{esc(item['chip'])}</div>
          <h2 class="title">{esc(item['title'])}</h2>
          <ul class="bullets">{bullets}</ul>
        </div>
        <div class="dots">{dots}</div>
        <div class="panel"><img data-layout-allow-overflow src="assets/shots/{item['img']}.jpeg" alt="">{ring_html}</div>'''
            else:
                body = f'''
        <div class="brand" data-layout-ignore><b>文件匣</b> FileBox</div>
        <div class="chip top">{esc(item['chip'])}</div>
        <div class="panel"><img data-layout-allow-overflow src="assets/shots/{item['img']}.jpeg" alt="">{ring_html}</div>
        <div class="cap"><div class="t">{esc(item['title'])}</div><div class="d">{esc(item['desc'])}</div></div>'''
            scenes.append(f'''
      <div class="clip scene shot {layout}" data-start="{start}" data-duration="{dur}" data-track-index="{track}">{body}
      </div>''')

            push = 1.2
            drift_start = t0 + 0.35 + push
            drift_dur = max(0.5, dur - (0.35 + push) - 0.35)
            if layout == 'split':
                text_tweens = f'''
      tl.fromTo("#s{index} .title", {{opacity: 0, y: 22}}, {{opacity: 1, y: 0, duration: 0.5, ease: "power3.out"}}, {t0 + 0.2});
      tl.fromTo("#s{index} .bullets li", {{opacity: 0, x: -18}}, {{opacity: 1, x: 0, duration: 0.45, ease: "power3.out", stagger: 0.12}}, {t0 + 0.4});
      tl.fromTo("#s{index} .dots", {{opacity: 0}}, {{opacity: 1, duration: 0.4}}, {t0 + 0.3});'''
            else:
                text_tweens = f'''
      tl.fromTo("#s{index} .cap .t", {{opacity: 0, y: 18}}, {{opacity: 1, y: 0, duration: 0.5, ease: "power3.out"}}, {t0 + 0.25});
      tl.fromTo("#s{index} .cap .d", {{opacity: 0, y: 14}}, {{opacity: 1, y: 0, duration: 0.5, ease: "power3.out"}}, {t0 + 0.45});'''
            tweens.append(f'''
      tl.fromTo("#s{index} .panel", {{opacity: 0, x: 50, scale: 0.985}}, {{opacity: 1, x: 0, scale: 1, duration: 0.6, ease: "power3.out"}}, {t0});
      tl.fromTo("#s{index} .brand", {{opacity: 0}}, {{opacity: 1, duration: 0.4}}, {t0});
      tl.fromTo("#s{index} .chip", {{opacity: 0, y: 18}}, {{opacity: 1, y: 0, duration: 0.45, ease: "power3.out"}}, {t0 + 0.1});{text_tweens}
      tl.fromTo("#s{index} .panel img", {{x: 0, y: 0, scale: 1}}, {{x: {x1:.2f}, y: {y1:.2f}, scale: {zoom:.3f}, duration: {push}, ease: "power2.inOut"}}, {t0 + 0.35});
      tl.to("#s{index} .panel img", {{x: {x1 * drift:.2f}, y: {y1 * drift:.2f}, scale: {zoom * drift:.3f}, duration: {drift_dur:.2f}, ease: "none"}}, {drift_start:.3f});''')
            if item.get('ring'):
                tweens.append(f'''
      tl.fromTo("#s{index} .ring", {{opacity: 0, scale: 1.18}}, {{opacity: 1, scale: 1, duration: 0.45, ease: "power3.out"}}, {t0 + 1.7});
      tl.to("#s{index} .ring", {{scale: 1.05, duration: 0.7, ease: "sine.inOut", repeat: 3, yoyo: true}}, {t0 + 2.2});
      tl.to("#s{index} .ring-layer", {{scale: {drift}, duration: {drift_dur:.2f}, ease: "none"}}, {drift_start:.3f});''')
            tweens.append(f'''
      tl.to("#s{index}", {{opacity: 0, duration: 0.25, ease: "power1.in"}}, {t0 + dur - 0.25});''')

        elif kind == 'info':
            left = ['OpenHarmony SDK 26.0.0 · runtimeOS OpenHarmony',
                    '标准系统 · 兼容版本 4.0 Release（API\u00a010）',
                    '设备类型 default / tablet · 宽屏自适应 720vp',
                    'ArkTS + Stage 模型 · FormExtensionAbility 卡片',
                    '脚本化签名：release/entry-default-signed.hap']
            right = ['QEMU x86_64 实机全流程验证（OpenHarmony 7.0）',
                     '保险箱：PBKDF2-SHA256 派生 + AES-256-GCM',
                     'API 10 兼容分支实跑：图标、对话框、密钥派生',
                     '已知限制：未实现跨设备分布式文件流转',
                     '源码与 HAP：github.com/Ankh0000/harmony-filebox']
            left_html = ''.join(f'<li>{esc(t)}</li>' for t in left)
            right_html = ''.join(f'<li>{esc(t)}</li>' for t in right)
            scenes.append(f'''
      <div class="clip scene info" data-start="{start}" data-duration="{dur}" data-track-index="{track}">
        <div class="h">工程与<span>合规</span></div>
        <div class="cols">
          <div class="c"><h3>技术栈</h3><ul>{left_html}</ul></div>
          <div class="c"><h3>验证与已知限制</h3><ul>{right_html}</ul></div>
        </div>
      </div>''')
            tweens.append(f'''
      tl.fromTo("#s{index} .h", {{opacity: 0, y: 26}}, {{opacity: 1, y: 0, duration: 0.55, ease: "power3.out"}}, {t0});
      tl.fromTo("#s{index} .c", {{opacity: 0, y: 30}}, {{opacity: 1, y: 0, duration: 0.55, ease: "power3.out", stagger: 0.15}}, {t0 + 0.2});
      tl.fromTo("#s{index} .c li", {{opacity: 0, x: -16}}, {{opacity: 1, x: 0, duration: 0.4, ease: "power3.out", stagger: 0.12}}, {t0 + 0.5});
      tl.to("#s{index}", {{opacity: 0, duration: 0.3, ease: "power1.in"}}, {t0 + dur - 0.3});''')

        elif kind == 'outro':
            scenes.append(f'''
      <div class="clip scene outro" data-start="{start}" data-duration="{dur}" data-track-index="{track}">
        <div class="t">文件匣<span>FileBox</span></div>
        <div class="s">基于 OpenHarmony 的智能文件管理器</div>
        <div class="r">github.com/Ankh0000/harmony-filebox</div>
        <div class="th">谢谢观看</div>
      </div>''')
            tweens.append(f'''
      tl.fromTo("#s{index} .t", {{opacity: 0, y: 30}}, {{opacity: 1, y: 0, duration: 0.6, ease: "power3.out"}}, {t0});
      tl.fromTo("#s{index} .s", {{opacity: 0, y: 20}}, {{opacity: 1, y: 0, duration: 0.5, ease: "power3.out"}}, {t0 + 0.25});
      tl.fromTo("#s{index} .r", {{opacity: 0, y: 18}}, {{opacity: 1, y: 0, duration: 0.5, ease: "power3.out"}}, {t0 + 0.5});
      tl.fromTo("#s{index} .th", {{opacity: 0}}, {{opacity: 1, duration: 0.6}}, {t0 + 1.0});''')

    total = round(cursor, 3)

    # 给每个场景补 id，方便时间线选择器
    scenes = [s.replace('<div class="clip scene', f'<div id="s{i}" class="clip scene', 1)
              for i, s in enumerate(scenes)]

    page = f'''<!doctype html>
<html lang="zh-CN" data-resolution="landscape">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width={FRAME_W}, height={FRAME_H}" />
    <title>文件匣 FileBox 演示</title>
    <script src="assets/vendor/gsap.min.js"></script>
    <style>
      :root {{
        --bg: #070b14;
        --ink: #f2f6ff;
        --muted: #93a4bf;
        --mint: #8fe8c8;
        --line: rgba(143, 232, 200, 0.35);
        --font: "Microsoft YaHei", "Noto Sans SC", sans-serif;
      }}
      * {{ margin: 0; padding: 0; box-sizing: border-box; }}
      html, body {{
        width: {FRAME_W}px; height: {FRAME_H}px; overflow: hidden;
        background: var(--bg); font-family: var(--font); color: var(--ink);
      }}
      #root {{
        position: relative; width: {FRAME_W}px; height: {FRAME_H}px; overflow: hidden;
        background:
          radial-gradient(1200px 700px at 78% 16%, rgba(95, 211, 174, 0.10), transparent 60%),
          radial-gradient(900px 600px at 10% 88%, rgba(80, 120, 255, 0.10), transparent 60%),
          var(--bg);
      }}
      .scene {{ position: absolute; left: 0; top: 0; width: {FRAME_W}px; height: {FRAME_H}px; overflow: hidden; }}

      .brand {{ position: absolute; left: 72px; top: 56px; font-size: 22px; letter-spacing: 0.16em; color: var(--muted); }}
      .brand b {{ color: var(--mint); font-weight: 600; }}
      .chip {{
        display: inline-block; padding: 8px 20px; border: 1px solid var(--line); border-radius: 999px;
        color: var(--mint); font-size: 28px; letter-spacing: 0.06em;
      }}

      .split .col {{ position: absolute; left: 72px; top: 232px; width: 408px; }}
      .split .title {{ margin-top: 26px; font-size: 50px; line-height: 1.24; font-weight: 700; }}
      .split .bullets {{ margin-top: 34px; list-style: none; }}
      .split .bullets li {{
        position: relative; padding-left: 26px; margin-bottom: 18px;
        font-size: 28px; line-height: 1.5; color: #d6e2f5;
      }}
      .split .bullets li::before {{
        content: ""; position: absolute; left: 0; top: 14px; width: 10px; height: 10px;
        border-radius: 50%; background: var(--mint);
      }}
      .split .dots {{ position: absolute; left: 72px; bottom: 96px; display: flex; gap: 12px; }}
      .split .dots i {{ width: 34px; height: 6px; border-radius: 3px; background: rgba(255, 255, 255, 0.14); }}
      .split .dots i.on {{ background: var(--mint); }}

      .panel {{
        position: absolute; left: {LAYOUT['split']['px']}px; top: {LAYOUT['split']['py']}px;
        width: {LAYOUT['split']['pw']}px; height: {LAYOUT['split']['ph']}px;
        border-radius: 22px; overflow: hidden; background: #000;
        box-shadow: 0 30px 80px rgba(0, 0, 0, 0.55), 0 0 0 1px rgba(255, 255, 255, 0.08);
      }}
      .panel img {{ position: absolute; left: 0; top: 0; width: 100%; height: 100%; display: block; }}
      .ring-layer {{ position: absolute; left: 0; top: 0; width: 100%; height: 100%; }}
      .ring {{
        position: absolute; border: 3px solid var(--mint); border-radius: 14px;
        box-shadow: 0 0 0 6px rgba(143, 232, 200, 0.16), 0 0 28px rgba(143, 232, 200, 0.45);
      }}

      .wide .panel {{
        left: {LAYOUT['wide']['px']}px; top: {LAYOUT['wide']['py']}px;
        width: {LAYOUT['wide']['pw']}px; height: {LAYOUT['wide']['ph']}px;
      }}
      .wide .chip.top {{ position: absolute; left: 256px; top: 52px; }}
      .wide .brand {{ left: auto; right: 256px; top: 60px; }}
      .wide .cap {{ position: absolute; left: 256px; top: 944px; width: 1408px; display: flex; align-items: baseline; gap: 26px; }}
      .wide .cap .t {{ font-size: 40px; font-weight: 700; white-space: nowrap; }}
      .wide .cap .d {{ font-size: 28px; color: #cbd8ee; }}

      .intro .bg {{ position: absolute; left: 0; top: 0; width: 100%; height: 100%; object-fit: cover; opacity: 0.16; }}
      .intro .veil {{
        position: absolute; left: 0; top: 0; width: 100%; height: 100%;
        background: linear-gradient(90deg, rgba(7, 11, 20, 0.96) 0%, rgba(7, 11, 20, 0.84) 46%, rgba(7, 11, 20, 0.52) 100%);
      }}
      .intro .chip {{ position: absolute; left: 140px; top: 300px; }}
      .intro .t {{ position: absolute; left: 136px; top: 356px; font-size: 150px; font-weight: 800; letter-spacing: 0.02em; }}
      .intro .t span {{ color: var(--mint); font-size: 62px; font-weight: 600; letter-spacing: 0.22em; margin-left: 26px; }}
      .intro .s {{ position: absolute; left: 140px; top: 560px; font-size: 42px; color: #dbe6f7; }}
      .intro .tags {{ position: absolute; left: 140px; top: 676px; display: flex; gap: 16px; }}
      .intro .tags span {{
        padding: 12px 22px; border: 1px solid var(--line); border-radius: 999px;
        font-size: 28px; color: var(--mint);
      }}

      .chapter .no {{
        position: absolute; left: 420px; top: 300px; font-size: 230px; font-weight: 800;
        color: var(--mint); letter-spacing: -0.02em; line-height: 1;
      }}
      .chapter .t {{ position: absolute; left: 760px; top: 330px; font-size: 96px; font-weight: 800; }}
      .chapter .s {{ position: absolute; left: 766px; top: 478px; font-size: 32px; color: var(--muted); }}
      .chapter .line {{
        position: absolute; left: 766px; top: 560px; width: 360px; height: 6px;
        background: var(--mint); border-radius: 3px; transform-origin: left center;
      }}

      .info .h {{ position: absolute; left: 120px; top: 104px; font-size: 64px; font-weight: 800; }}
      .info .h span {{ color: var(--mint); margin-left: 6px; }}
      .info .cols {{ position: absolute; left: 120px; top: 250px; width: 1680px; display: flex; gap: 56px; }}
      .info .c {{
        flex: 1; background: rgba(255, 255, 255, 0.04); border: 1px solid rgba(255, 255, 255, 0.08);
        border-radius: 20px; padding: 38px 42px;
      }}
      .info .c h3 {{ font-size: 30px; color: var(--mint); margin-bottom: 24px; letter-spacing: 0.06em; }}
      .info .c ul {{ list-style: none; }}
      .info .c li {{
        position: relative; padding-left: 28px; margin-bottom: 18px;
        font-size: 28px; line-height: 1.5; color: #dbe6f7;
      }}
      .info .c li::before {{
        content: ""; position: absolute; left: 0; top: 15px; width: 9px; height: 9px;
        border-radius: 50%; background: var(--mint);
      }}

      .outro .t {{ position: absolute; left: 0; width: 100%; top: 340px; text-align: center; font-size: 120px; font-weight: 800; }}
      .outro .t span {{ color: var(--mint); font-size: 54px; font-weight: 600; letter-spacing: 0.2em; margin-left: 22px; }}
      .outro .s {{ position: absolute; left: 0; width: 100%; top: 520px; text-align: center; font-size: 38px; color: var(--muted); }}
      .outro .r {{ position: absolute; left: 0; width: 100%; top: 632px; text-align: center; font-size: 32px; color: var(--mint); }}
      .outro .th {{ position: absolute; left: 0; width: 100%; top: 752px; text-align: center; font-size: 30px; color: #cbd8ee; }}

      #progress {{ position: absolute; left: 0; bottom: 0; width: 100%; height: 6px; background: rgba(255, 255, 255, 0.08); }}
      #progress-fill {{ width: 100%; height: 100%; background: var(--mint); transform-origin: left center; }}
    </style>
  </head>
  <body>
    <div id="root" data-composition-id="main" data-start="0" data-duration="{total}" data-width="{FRAME_W}" data-height="{FRAME_H}">
{''.join(scenes)}
      <div id="progress"><div id="progress-fill"></div></div>
    </div>
    <script>
      const tl = gsap.timeline({{ paused: true }});
      tl.fromTo("#progress-fill", {{scaleX: 0}}, {{scaleX: 1, duration: {total}, ease: "none"}}, 0);
{''.join(tweens)}
      tl.to({{}}, {{duration: 0.01}}, {total - 0.01});
      window.__timelines = window.__timelines || {{}};
      window.__timelines["main"] = tl;
      tl.seek(0);
    </script>
  </body>
</html>
'''
    out = os.path.join(PROJ, 'index.html')
    with open(out, 'w', encoding='utf-8') as handle:
        handle.write(page)
    print('已生成', out)
    print('场景数', len(STORY), '总时长', total, '秒')


if __name__ == '__main__':
    build()
