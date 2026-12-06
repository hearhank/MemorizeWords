import urllib.request, re

def fetch(url, referer=None):
    headers = {'User-Agent': 'Mozilla/5.0'}
    if referer:
        headers['Referer'] = referer
    req = urllib.request.Request(url, headers=headers)
    return urllib.request.urlopen(req, timeout=15).read().decode('utf-8', 'ignore')

# main page
main = fetch('https://dict.eudic.net/dicts/en/apple')

# try tab-detail/-2 with referer
try:
    ee = fetch('https://dict.eudic.net/Dicts/en/tab-detail/-2', referer='https://dict.eudic.net/dicts/en/apple')
    print('EN-EN len:', len(ee))
    print(ee[:2000])
except Exception as e:
    print('EN-EN failed:', e)

print('=========')
# try example tab -12
try:
    ex = fetch('https://dict.eudic.net/Dicts/en/tab-detail/-12', referer='https://dict.eudic.net/dicts/en/apple')
    print('EXAMPLE len:', len(ex))
    print(ex[:1500])
except Exception as e:
    print('EXAMPLE failed:', e)
