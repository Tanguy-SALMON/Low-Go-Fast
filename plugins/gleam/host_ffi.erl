%% What Gleam has no syntax for: catching an exception, receiving a message, and results that are not {ok, _} or {error, _}.
-module(host_ffi).
-export([load/2, attempt/1, receive_line/1]).

%% The name asked for must be the one written in the file, or the VM answers badfile: a plugin cannot replace another module.
load(Name, Path) ->
    Module = binary_to_atom(<<"plugin@", Name/binary>>),
    maybe
        {ok, Code} ?= file:read_file(Path),
        {module, Module} ?= code:load_binary(Module, binary_to_list(Path), Code),
        true ?= erlang:function_exported(Module, evaluate, 1),
        {ok, fun Module:evaluate/1}
    else
        false -> {error, <<"no evaluate/1">>};
        {error, Reason} -> {error, text("~0tp", [Reason])}
    end.

attempt(Function) ->
    try {ok, Function()}
    catch Class:Reason -> {error, text("~0tp ~0tp", [Class, Reason])}
    end.

receive_line(Port) ->
    receive
        {Port, {data, {eol, Line}}} -> {ok, Line};
        {Port, {exit_status, Status}} -> {error, Status}
    end.

text(Format, Values) -> unicode:characters_to_binary(io_lib:format(Format, Values)).
