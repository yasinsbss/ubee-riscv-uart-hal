#!/usr/bin/env python3
"""Analyze real Vivado CSV only; never substitutes emulator timing."""
import csv
import pathlib
import statistics
import sys

def load_measurements(path):
    path=pathlib.Path(path)
    status=path.with_name('full_status.txt')
    if not status.exists() or status.read_text().strip()!='PASS':
        raise ValueError('Tam Vivado testi PASS olmadan sonuç analizi yapılmaz.')
    rows=[{k:int(v) for k,v in r.items()} for r in csv.DictReader(path.open())]
    expected={1}|{256+rep*256+idx*4+method for rep in range(3) for idx in range(5) for method in range(2)}
    if len(rows)!=31 or {r['id'] for r in rows}!=expected:
        raise ValueError('Ölçüm kimlikleri eksik, yinelenmiş veya beklenmeyen değerde.')
    for r in rows:
        if not 0<r['retired']<=r['cycles']<0xffffffff:
            raise ValueError('Geçersiz veya doymuş cycle/instruction sayacı.')
        if r['id']==1:
            continue
        expected_length=[0,1,8,16,32][(r['id']&31)//4]
        if r['status'] or r['bus_error'] or r['irq'] or r['accepted']!=r['length'] or r['length']!=expected_length:
            raise ValueError('Hatalı ölçüm kaydı veya beklenmeyen uzunluk.')
    return rows

def summarize(rows):
    result=[]
    for length in [0,1,8,16,32]:
        groups=[[r for r in rows if r['id']>=256 and r['length']==length and (r['id']&1)==method] for method in [0,1]]
        a,b=groups
        ra=statistics.median(r['cycles'] for r in a)
        rb=statistics.median(r['cycles'] for r in b)
        s={'length':length,'ref_median':ra,'buffer_median':rb,
           'ref_min':min(r['cycles'] for r in a),'ref_max':max(r['cycles'] for r in a),
           'buffer_min':min(r['cycles'] for r in b),'buffer_max':max(r['cycles'] for r in b),
           'reduction_pct':100*(ra-rb)/ra,'speedup':ra/rb,'ref_us':ra/100,'buffer_us':rb/100}
        for name,group in [('ref',a),('buffer',b)]:
            for key in ['retired','stall','axi_wait','branch','mispredict','loads','stores','mem_wait']:
                s[name+'_'+key]=statistics.median(r[key] for r in group)
        result.append(s)
    return result

if __name__=='__main__':
    path = pathlib.Path(sys.argv[1] if len(sys.argv)>1 else 'evidence/full_results.csv')
    try:
        rows=load_measurements(path)
    except ValueError as e:
        raise SystemExit(str(e))
    bench=[r for r in rows if r['id']>=256]
    base={((r['id']>>8)-1,r['id']&1):r['cycles'] for r in bench if r['length']==0}
    print('UART 9600 baud / 100 MHz. Süre: API kabul süresi, polling dahil.')
    print('bayt,yöntem,ham_cycle_medyan,ham_cycle_min,ham_cycle_max,sıfır_çağrı_farkı_medyan,API_us_medyan')
    for length in [0,1,8,16,32]:
        for method in [0,1]:
            rs=[r for r in bench if r['length']==length and (r['id']&1)==method]
            raw=[r['cycles'] for r in rs]
            net=[r['cycles']-base[((r['id']>>8)-1,method)] for r in rs]
            print(f"{length},{'ref' if method==0 else 'buffer'},{statistics.median(raw)},{min(raw)},{max(raw)},{statistics.median(net)},{statistics.median(raw)/100:.3f}")
    print('Sıfır çağrı farkı, sabit çağrı/ölçüm maliyetine yaklaşık düzeltmedir; ham kayıtlar esas alınır.')
