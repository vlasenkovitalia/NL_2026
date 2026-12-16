require 'socket'

def luminance(code)
  raise ArgumentError, 'invalid RGB code' unless /\A[0-9a-fA-F]{6}\z/.match?(code)
  r, g, b = code.scan(/../).map do |pair|
    c = pair.to_i(16) / 255.0
    c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)**2.4
  end
  0.2126*r + 0.7152*g + 0.0722*b
end

def response(line)
  codes = line.split
  raise ArgumentError, 'expected two RGB codes' unless codes.length == 2
  a, b = codes.map { |c| luminance(c) }.minmax
  ratio = (b + 0.05) / (a + 0.05)
  format('Contrast: %.6f:1; AA: %s; AAA: %s', ratio,
         ratio >= 4.5 ? 'PASS' : 'FAIL', ratio >= 7 ? 'PASS' : 'FAIL')
rescue ArgumentError => e
  "ERROR #{e.message}"
end

def server(port)
  TCPServer.open('127.0.0.1', port) do |listener|
    puts "Listening on 127.0.0.1:#{port}"
    loop do
      socket = listener.accept
      Thread.new(socket) do |s|
        begin
          line = s.gets(4097)
          if line
            s.puts(line.bytesize <= 4096 && line.end_with?("\n") ? response(line) : 'ERROR invalid request')
          end
        rescue IOError, SystemCallError
          # A disconnected client must not stop the listener.
        ensure
          s.close
        end
      end
    end
  end
end

def client(port, codes)
  TCPSocket.open('127.0.0.1', port) do |s|
    s.puts(codes.join(' '))
    puts(s.gets || raise(IOError, 'no response'))
  end
end

mode, port, *codes = ARGV
case mode
when 'server' then server(Integer(port))
when 'client' then client(Integer(port), codes)
else abort 'Usage: ruby src/main.rb server PORT | client PORT RRGGBB RRGGBB'
end
