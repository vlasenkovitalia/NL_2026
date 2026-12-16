import socket, sys
from concurrent.futures import ThreadPoolExecutor

port = int(sys.argv[1]) if len(sys.argv) > 1 else 4102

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

check(request('000000 FFFFFF') == 'Contrast: 21.000000:1; AA: PASS; AAA: PASS', 'black and white')
check(request('123456 123456') == 'Contrast: 1.000000:1; AA: FAIL; AAA: FAIL', 'same colors')
check(request('FFFFFF 000000') == request('000000 FFFFFF'), 'symmetry')
check(request('777777 FFFFFF').endswith('AA: FAIL; AAA: FAIL'), 'below AA')
check(request('666666 FFFFFF').endswith('AA: PASS; AAA: FAIL'), 'AA only')
for command in ['ZZZZZZ FFFFFF', '12345 000000', '000000', '#000000 FFFFFF']:
    check(request(command).startswith('ERROR '), 'invalid: ' + command)
print('All Ruby tests passed')
