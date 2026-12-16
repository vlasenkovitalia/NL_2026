defmodule Codes do
  use GenServer
  def start_link(ttl), do: GenServer.start_link(__MODULE__, ttl)
  def init(ttl), do: {:ok, {ttl, %{}}}
  def handle_call({:issue, id}, _from, {ttl, entries}) do
    old = case Map.get(entries, id) do
      {code, _} -> code
      nil -> nil
    end
    code = fresh(old)
    expires = System.monotonic_time(:millisecond) + ttl
    {:reply, "CODE " <> code, {ttl, Map.put(entries, id, {code, expires})}}
  end
  def handle_call({:verify, id, code}, _from, {ttl, entries}) do
    now = System.monotonic_time(:millisecond)
    case Map.get(entries, id) do
      {_, expires} when expires <= now ->
        {:reply, "FAIL", {ttl, Map.delete(entries, id)}}
      {^code, _} -> {:reply, "OK", {ttl, Map.delete(entries, id)}}
      _ -> {:reply, "FAIL", {ttl, entries}}
    end
  end
  defp fresh(old) do
    # 128 random bits encoded as hexadecimal; no modulo bias.
    code = Base.encode16(:crypto.strong_rand_bytes(16), case: :lower)
    if code == old, do: fresh(old), else: code
  end
end

defmodule TCP do
  def server(port, ttl) do
    {:ok, state} = Codes.start_link(ttl)
    {:ok, listener} = :gen_tcp.listen(port, [:binary, packet: :line, active: false,
      reuseaddr: true, ip: {127,0,0,1}, packet_size: 4096])
    IO.puts("Listening on 127.0.0.1:#{port}")
    accept(listener, state)
  end
  defp accept(listener, state) do
    {:ok, socket} = :gen_tcp.accept(listener)
    pid = spawn(fn -> receive do {:socket, s} -> handle(s, state) end end)
    :ok = :gen_tcp.controlling_process(socket, pid)
    send(pid, {:socket, socket})
    accept(listener, state)
  end
  defp handle(socket, state) do
    try do
      case :gen_tcp.recv(socket, 0, 5000) do
        {:ok, line} ->
          reply = case String.split(line) do
            ["ISSUE", id] -> GenServer.call(state, {:issue, id})
            ["VERIFY", id, code] -> GenServer.call(state, {:verify, id, code})
            _ -> "ERROR invalid command"
          end
          :gen_tcp.send(socket, reply <> "\n")
        _ -> :ok
      end
    after
      :gen_tcp.close(socket)
    end
  end
  def client(port, command) do
    {:ok, socket} = :gen_tcp.connect({127,0,0,1}, port, [:binary, packet: :line, active: false], 5000)
    try do
      :ok = :gen_tcp.send(socket, Enum.join(command, " ") <> "\n")
      {:ok, reply} = :gen_tcp.recv(socket, 0, 5000)
      IO.write(reply)
    after
      :gen_tcp.close(socket)
    end
  end
end

case System.argv() do
  ["server", port] -> TCP.server(String.to_integer(port), 60_000)
  ["server", port, ttl] ->
    value = String.to_integer(ttl)
    if value <= 0, do: raise(ArgumentError, "TTL must be positive")
    TCP.server(String.to_integer(port), value)
  ["client", port | command] when command != [] -> TCP.client(String.to_integer(port), command)
  _ -> IO.puts(:stderr, "Usage: elixir src/main.exs server PORT [TTL_MS] | client PORT COMMAND")
end
