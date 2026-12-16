import std/[net, strutils, os]

proc parseAddress(s: string): uint32 =
  let parts = s.split('.')
  if parts.len != 4: raise newException(ValueError, "invalid IPv4")
  for part in parts:
    if part.len == 0 or part.len > 3 or (part.len > 1 and part[0] == '0'):
      raise newException(ValueError, "invalid IPv4")
    for c in part:
      if c notin {'0'..'9'}: raise newException(ValueError, "invalid IPv4")
    let x = parseInt(part)
    if x > 255: raise newException(ValueError, "invalid IPv4")
    result = (result shl 8) or uint32(x)

proc address(x: uint32): string =
  for shift in [24,16,8,0]:
    if result.len > 0: result.add('.')
    result.add($( (x shr shift) and 255'u32 ))

proc response(line: string): string =
  try:
    let parts = line.splitWhitespace()
    if parts.len != 2: raise newException(ValueError, "expected IPv4 and prefix")
    let ip = parseAddress(parts[0])
    for c in parts[1]:
      if c notin {'0'..'9'}: raise newException(ValueError, "invalid prefix")
    let prefix = parseInt(parts[1])
    if prefix < 0 or prefix > 30: raise newException(ValueError, "prefix must be 0..30")
    let mask = if prefix == 0: 0'u32 else: high(uint32) shl (32-prefix)
    let network = ip and mask
    let broadcast = network or (not mask)
    let count = (1'u64 shl (32-prefix)) - 2'u64
    result = "mask=" & address(mask) & " network=" & address(network) &
      " broadcast=" & address(broadcast) & " first=" & address(network+1'u32) &
      " last=" & address(broadcast-1'u32) & " hosts=" & $count
  except ValueError:
    result = "ERROR invalid address or prefix"

proc server(port: Port) =
  let listener = newSocket()
  defer: listener.close()
  listener.setSockOpt(OptReuseAddr, true)
  listener.bindAddr(port, "127.0.0.1")
  listener.listen()
  echo "Listening on 127.0.0.1:", int(port)
  while true:
    var client: Socket
    listener.accept(client)
    try:
      let line = client.recvLine(timeout = 5000, maxLength = 4096)
      client.send(response(line) & "\n")
    except CatchableError:
      discard
    finally:
      client.close()

proc runClient(port: Port, args: seq[string]) =
  let socket = newSocket()
  defer: socket.close()
  socket.connect("127.0.0.1", port)
  socket.send(args.join(" ") & "\n")
  echo socket.recvLine(timeout = 5000)

let args = commandLineParams()
if args.len == 2 and args[0] == "server":
  server(Port(parseInt(args[1])))
elif args.len == 4 and args[0] == "client":
  runClient(Port(parseInt(args[1])), args[2..3])
else:
  quit("Usage: subnet server PORT | client PORT IPv4 PREFIX", 1)
