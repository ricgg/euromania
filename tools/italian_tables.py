"""Reads the mintages in the Italian Wikipedia's pages ("Monete euro ..."), which go up to more recent years."""
import re
FACES=[1,2,5,10,20,50,100,200]
def grid(tab):
    """The cells of a wiki table, with those that span several rows or columns repeated."""
    rows,carry=[],{}
    for raw in re.split(r'\n\|-[^\n]*',tab[tab.index('\n'):]):
        cells=[]
        for line in raw.split('\n'):
            line=line.strip()
            if line[:1] in ('|','!') and line[:2]!='|}':
                for c in re.split(r'\|\||!!',line[1:]): cells.append(c.lstrip('|') if c.startswith('|') else c)
            elif cells and line: cells[-1]+='\n'+line
        if not cells: continue
        row,x,k=[],0,0
        while k<len(cells) or x in carry:
            if x in carry:
                n,v=carry[x]; row.append(v)
                if n>1: carry[x]=(n-1,v)
                else: del carry[x]
                x+=1; continue
            c=cells[k]; k+=1; m=re.match(r'([^|\[\]{}]*(?:rowspan|colspan|style|align|width|class)[^|\[\]{}]*)\|(.*)',c,re.S); a,v=(m[1],m[2]) if m else ('',c)
            rs=int((re.search(r'rowspan\s*=\s*"?\s*(\d+)',a) or [0,1])[1]); cs=int((re.search(r'colspan\s*=\s*"?\s*(\d+)',a) or [0,1])[1])
            for _ in range(cs):
                row.append(v.strip())
                if rs>1: carry[x]=(rs-1,v.strip())
                x+=1
        rows.append(row)
    return rows
def plain(s): return re.sub(r"\[\[(?:[^|\]]*\|)?([^\]]*)\]\]",r'\1',re.sub(r"<ref[^>]*/>|<ref.*?</ref>|<!--.*?-->|\{\{.*?\}\}|<[^>]+>","",s,flags=re.S)).replace("'",'').replace('&nbsp;',' ').strip()
def read(text):
    """{(face, year): {mint: (mintage or None, only in sets)}}"""
    out={}
    for tab in re.findall(r'\{\|.*?\n\|\}',text,re.S):
        g=grid(tab); col={}
        for h in g[:4]:
            for i,c in enumerate(h):
                m=re.search(r'€\s*([012])[.,](\d\d)\b',plain(c)) or re.search(r'\b([012])[.,](\d\d)\s*€',plain(c))
                if m and int(m[1])*100+int(m[2]) in FACES: col.setdefault(int(m[1])*100+int(m[2]),i)
        if len(col)<8: continue
        first=min(col.values())
        for r in g:
            y=next((m[1] for c in r[:first] if (m:=re.match(r'((?:19|20)\d\d)\b',plain(c)))),None)
            if not y or len(r)<=max(col.values()): continue
            mint=next((plain(c) for c in r[:first] if re.fullmatch(r'[ADFGJ]',plain(c))),'')
            for f,i in col.items():
                v=plain(r[i]); n=re.sub(r'[.\s]','',v)
                if v in('/','-','–','—','','?') : continue
                if '*' in v and not re.search(r'\d{4}',n): e=(None,True)
                elif re.fullmatch(r'\d{3,10}\*{0,3}',n): e=(int(re.sub(r'\D','',n)),False)
                elif re.fullmatch(r'\d{3,}\(\*\)',n): e=(int(re.sub(r'\D','',n)),True)
                else: out.setdefault('odd',[]).append((f,y,mint,v[:30])); continue
                out.setdefault((f,int(y)),{}).setdefault(mint,e)  # the first row of a year is the coins for circulation
    return out
