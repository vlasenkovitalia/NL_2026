import socket, sys
from concurrent.futures import ThreadPoolExecutor

port = int(sys.argv[1]) if len(sys.argv) > 1 else 4104

def request(command):
    with socket.create_connection(('127.0.0.1', port), timeout=5) as s:
        s.sendall((command + '\n').encode('ascii'))
        with s.makefile('rb') as f:
            reply = f.readline(8192)
        if not reply:
            raise RuntimeError('No response')
        return reply.decode('ascii').strip()

def check(condition, name):
    if not condition:
        raise AssertionError(name)
    print('PASS:', name)

import ipaddress
for ip, prefix in [('192.168.1.10',24), ('8.8.8.8',0), ('192.168.1.10',30), ('255.255.255.255',30), ('0.0.0.0',0)]:
    n = ipaddress.IPv4Network(f'{ip}/{prefix}', strict=False)
    expected = dict(mask=str(n.netmask), network=str(n.network_address), broadcast=str(n.broadcast_address), first=str(n.network_address+1), last=str(n.broadcast_address-1), hosts=str(n.num_addresses-2))
    actual = dict(item.split('=',1) for item in request(f'{ip} {prefix}').split())
    check(actual == expected, f'{ip}/{prefix} matches ipaddress')
for invalid in ['999.1.1.1 24','1.2.3 24','a.b.c.d 24','1.2.3.4 31','1.2.3.4 -1','1.2.3.4 33','01.2.3.4 24','1.2.3.4 x']:
    check(request(invalid).startswith('ERROR '), 'invalid: ' + invalid)
print('All Nim tests passed')
