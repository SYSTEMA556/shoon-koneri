import subprocess,sys
B='test/read_aloud/read_aloud_bar_layout_test.dart'; D='test/read_aloud/read_aloud_dock_test.dart'; F='test/read_aloud/reading_fix_sheet_test.dart'; W='test/read_aloud/pronunciation/fixable_words_test.dart'
L='lib/read_aloud/ui/read_aloud_bar_layout.dart'; M='lib/read_aloud/ui/read_aloud_bar_motion.dart'; S='lib/read_aloud/ui/reading_fix_sheet.dart'; X='lib/read_aloud/pronunciation/fixable_words.dart'
T='packages/tategaki/'
ms=[
('A 幅の文字数を4に戻す',L,'* text.length','* 4',B,None),
('B 板の円盤の位置をずらす',L,'toolsLeft + sizes.discSize / 2','toolsLeft + sizes.discSize',B,None),
('C 波紋が薄くならない',M,'opacity: opacity * (1 - t)','opacity: opacity',B,None),
('D 広い画面でも狭い寸法を使う',L,'? roomy\n','? compact\n',D,None),
('E 動きの準備を後回しにする(元の不具合)','lib/read_aloud/ui/read_aloud_bar.dart',None,None,D,'lazy'),
('F 操作の列を低くしすぎる',L,'toolsHeight: 52','toolsHeight: 24',D,None),
('G 記号でつながない',X,'(?:[・＝]$_katakana)*','',W,None),
('H 第3話をつながない',X,"    '第$_digits$_kanji',\n",'',W,None),
('I 理由を出さない',S,'setState(() => _hasTriedToSave = true)','setState(() {})',F,None),
('J 幅だけの変化を無視する',T+'lib/src/tategaki_text_paged.dart','(_cachedWidth != widget.width ||\n              _cachedHeight','(_cachedHeight',T+'test/tategaki_text_paged_follow_test.dart',None),
('K 大きさの変化を全部無視する',T+'lib/src/tategaki_text_paged.dart','widget.preservePositionOnResize &&','false &&',T+'test/tategaki_text_paged_follow_test.dart',None),
('L 縦書きで読んでいた所を戻さない',T+'lib/src/tategaki_text.dart','      _keepFirstVisibleElement(current);\n','',T+'test',None),
('M 板の円盤だけ大きさを変える','lib/read_aloud/ui/read_aloud_bar.dart','dimension: sizes.discSize','dimension: sizes.discSize + 4',D,None),
]
for name,f,a,b,t,kind in ms:
    o=open(f).read()
    if kind=='lazy':
        i=o.index('    _open = AnimationController('); j=o.index('    )..addStatusListener(_onStatus);\n',i)+len('    )..addStatusListener(_onStatus);\n')
        init=o[i:j].strip().replace('_open = ','',1)
        s=o[:i]+o[j:]; s=s.replace('  late final AnimationController _open;\n','  late final AnimationController _open = '+init+'\n',1)
    else:
        assert o.count(a)>=1,(name,a); s=o.replace(a,b,1)
    open(f,'w').write(s)
    cwd='packages/tategaki' if t.startswith(T) else '.'
    tt=t[len(T):] if t.startswith(T) else t
    r=subprocess.run(['flutter','test','--reporter','expanded',tt],cwd=cwd,capture_output=True,text=True)
    fails=sorted({l.split(': ',1)[-1] for l in r.stdout.split('\n') if '[E]' in l})
    print('MUT',name,'=>','落ちた' if r.returncode else '★落ちない',fails or r.stdout[-300:] if r.returncode else '',flush=True)
    open(f,'w').write(o)
