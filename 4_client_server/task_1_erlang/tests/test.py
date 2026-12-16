import socket, sys
from concurrent.futures import ThreadPoolExecutor

port = int(sys.argv[1]) if len(sys.argv) > 1 else 4101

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

names = ['Alice', 'Bob', 'Carol', 'Dave']
check(request('REMAINING') == 'REMAINING', 'fresh state')
check(request('REGISTER Alice Bob Carol Dave') == 'OK', 'registration')
check(request('REGISTER Alice Eve') == 'ERROR duplicate', 'duplicate registration')
check(request('REGISTER Zoe Zoe') == 'ERROR duplicate', 'duplicates within list')
check(request('REMAINING').split()[1:] == names, 'remaining unchanged')
with ThreadPoolExecutor(max_workers=8) as pool:
    replies = list(pool.map(request, ['DRAW'] * 8))
drawn = [r.split()[1] for r in replies if r.startswith('DRAWN ')]
check(sorted(drawn) == sorted(names) and replies.count('EMPTY') == 4, 'concurrent draws without repetition')
check(request('DRAW') == 'EMPTY', 'exhaustion')
check(request('REMAINING') == 'REMAINING', 'no remaining participants')
check(sorted(request('RESULTS').split()[1:]) == sorted(names), 'results')
check(request('REGISTER Alice') == 'ERROR duplicate', 'drawn participant cannot register again')
print('All Erlang tests passed')
