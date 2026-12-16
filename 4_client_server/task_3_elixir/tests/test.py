import socket, sys
from concurrent.futures import ThreadPoolExecutor

port = int(sys.argv[1]) if len(sys.argv) > 1 else 4103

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

import time
import uuid
prefix = uuid.uuid4().hex

def issue(id):
    r = request('ISSUE ' + id)
    if not r.startswith('CODE '): raise AssertionError(r)
    return r.split()[1]

def verify(id, code): return request('VERIFY ' + id + ' ' + code)

id = prefix + 'a'
c = issue(id)
check(verify(id, 'wrong') == 'FAIL', 'wrong code')
check(verify(id, c) == 'OK', 'correct code')
check(verify(id, c) == 'FAIL', 'one-time use')
id = prefix + 'b'
old = issue(id)
new = issue(id)
check(old != new and verify(id, old) == 'FAIL', 'new issue cancels old')
check(verify(id, new) == 'OK', 'new code valid')
id = prefix + 'c'
c = issue(id)
from threading import Barrier
barrier = Barrier(2)
def concurrent(_):
    barrier.wait(timeout=5)
    return verify(id, c)
with ThreadPoolExecutor(max_workers=2) as pool:
    replies = list(pool.map(concurrent, range(2)))
check(sorted(replies) == ['FAIL', 'OK'], 'exactly one concurrent verification succeeds')
id = prefix + 'd'
c = issue(id)
time.sleep(2.2)
check(verify(id, c) == 'FAIL', 'expired code (server TTL 2000 ms)')
print('All Elixir tests passed')
