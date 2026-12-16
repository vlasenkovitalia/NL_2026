-module(draw).
-export([server/1, client/1]).

server([PortText]) ->
    Port = list_to_integer(PortText),
    {ok, Listen} = gen_tcp:listen(Port, [binary, {packet,line}, {active,false},
        {reuseaddr,true}, {ip,{127,0,0,1}}, {packet_size,4096}]),
    State = spawn(fun() -> state([], []) end),
    io:format("Listening on 127.0.0.1:~B~n", [Port]),
    accept(Listen, State).

accept(Listen, State) ->
    {ok, Socket} = gen_tcp:accept(Listen),
    Pid = spawn(fun() -> receive {socket,S} -> handle(S,State) end end),
    ok = gen_tcp:controlling_process(Socket, Pid),
    Pid ! {socket,Socket},
    accept(Listen, State).

handle(Socket, State) ->
    try
        case gen_tcp:recv(Socket, 0, 5000) of
            {ok, Line} ->
                Ref = make_ref(),
                State ! {self(), Ref, string:lexemes(binary_to_list(Line), " \t\r\n")},
                receive {Ref, Reply} -> gen_tcp:send(Socket, [Reply,"\n"])
                after 5000 -> gen_tcp:send(Socket,"ERROR timeout\n") end;
            _ -> ok
        end
    after gen_tcp:close(Socket) end.

state(Remaining, Results) ->
    receive
        {Pid, Ref, Command} ->
            {Reply, Next, Drawn} = execute(Command, Remaining, Results),
            Pid ! {Ref, Reply},
            state(Next, Drawn)
    end.

execute(["REGISTER"|Names], R, D) when Names =/= [] ->
    All = R ++ D ++ Names,
    case length(All) =:= length(lists:usort(All)) of
        true -> {"OK", R ++ Names, D};
        false -> {"ERROR duplicate", R, D}
    end;
execute(["DRAW"], [], D) -> {"EMPTY", [], D};
execute(["DRAW"], R, D) ->
    Name = lists:nth(rand:uniform(length(R)), R),
    {["DRAWN ",Name], lists:delete(Name,R), D ++ [Name]};
execute(["REMAINING"], R, D) -> {["REMAINING", [[" ",N] || N <- R]], R,D};
execute(["RESULTS"], R, D) -> {["RESULTS", [[" ",N] || N <- D]], R,D};
execute(_, R,D) -> {"ERROR invalid command",R,D}.

client([PortText|Command]) when Command =/= [] ->
    {ok,S} = gen_tcp:connect({127,0,0,1}, list_to_integer(PortText),
        [binary,{packet,line},{active,false}],5000),
    try
        ok = gen_tcp:send(S,[lists:join(" ",Command),"\n"]),
        {ok,Reply} = gen_tcp:recv(S,0,5000),
        io:format("~s",[Reply])
    after gen_tcp:close(S) end.
