# lcd_fmt.v 의 LCD 문구가 모두 정확히 16글자(128비트)인지 확인한다.
# Verilog는 넘치는 앞 글자를 말없이 잘라 버리고(0x00 검사로도 못 잡음), 모자라면 0x00을 채운다.
# 사용: python3 sim/lcd_width_check.py rtl/lcd_fmt.v      (문구를 고친 뒤 꼭 돌린다)
import re, sys
W = {'LV':24,'WT':24,'TP':16,'TB':16,'DH':16,'DM':16,'STG':40,'REM':40,'RN':8,'RT':8,'SL':8,'BT':8,
     'cname':72,'ttext':24,'sname':48,'TOTAL':128,'help_t':128,'note_t':128,'warn_t':128,'base2':128,
     'spin_lv':2,'bal_try':2}

def top_split(e, sep):
    out, d, q, cur = [], 0, False, ''
    for ch in e:
        if ch == '"': q = not q
        if not q:
            if ch in '({': d += 1
            elif ch in ')}': d -= 1
        if ch == sep and d == 0 and not q: out.append(cur); cur = ''
        else: cur += ch
    return out + [cur]

def strip_parens(e):
    e = e.strip()
    while e.startswith('(') and e.endswith(')'):
        d = 0
        for i, ch in enumerate(e):
            d += ch == '('; d -= ch == ')'
            if d == 0 and i < len(e) - 1: return e
        e = e[1:-1].strip()
    return e

def width(e):
    e = strip_parens(e)
    parts = top_split(e, '?')
    if len(parts) > 1:                       # c ? a : b  (b 안에 또 ?: 가 있을 수 있음)
        rest = '?'.join(parts[1:])
        d, q = 0, 0
        for i, ch in enumerate(rest):
            if ch == '"': q ^= 1
            if q: continue
            if ch in '({': d += 1
            elif ch in ')}': d -= 1
            elif ch == '?' and d == 0: d -= 100
            elif ch == ':' and d == 0:
                a, b = width(rest[:i]), width(rest[i+1:])
                return a if a == b else -1
            elif ch == ':' and d < 0: d += 100
        return -999
    if e.startswith('{') and e.endswith('}'):
        ws = [width(x) for x in top_split(e[1:-1], ',')]
        return sum(ws) if all(w > 0 for w in ws) else -1
    m = re.fullmatch(r'"([^"]*)"', e)
    if m: return 8 * len(m.group(1))
    m = re.fullmatch(r"(\d+)'[bdh][0-9a-fA-F_]+", e)
    if m: return int(m.group(1))
    return W.get(e, -999)

src = open(sys.argv[1]).read()
bad = n = 0
for m in re.finditer(r'\b(line1|line2|base2|note_t|warn_t|help_t)\s*=\s*(.+?);', src, re.S):
    n += 1
    w = width(m.group(2))
    if w != 128:
        bad += 1
        print(f"  {w // 8 if w > 0 else '?'} chars: {m.group(1)} = {' '.join(m.group(2).split())}")
print(f"checked {n} assignments, {bad} not 16 chars")
sys.exit(1 if bad else 0)
