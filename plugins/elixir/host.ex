defmodule Host do
  # Plugin host in Elixir: compiled modules (.beam) given to the code server of the VM. Contract and modes: ../SPEC.md
  @closes [100.0, 102.0, 101.0, 105.0, 107.0, 106.0, 110.0, 109.0]

  def main(["watch", dir]), do: watch(dir, %{}, nil)

  def main(["cycles", dir]) do
    files = fleet(dir)
    once = fn path, sum -> sum + once(path) end
    sum = Enum.reduce(List.duplicate(hd(files), 10), 0.0, once)
    mark("warm")
    sum = Enum.reduce(files, sum, once)
    mark("c100")
    sum = Enum.reduce(1..9, sum, fn _, sum -> Enum.reduce(files, sum, once) end)
    mark("c1000")
    IO.puts("sum #{sum}")
  end

  def main(["many", dir]) do
    files = fleet(dir)
    mark("empty")
    sum = Enum.reduce(files, 0.0, fn path, sum -> sum + load!(path).evaluate(@closes) end)
    mark("loaded")
    IO.puts("sum #{sum}")
  end

  def main(["bench", dir, first]) do
    times =
      for path <- fleet(dir) do
        t0 = now()
        module = load!(path)
        module.evaluate(@closes)
        t = now() - t0
        unload(module)
        t
      end

    IO.puts("load_us #{median(times) / 1000}")
    IO.puts("static_ns #{best(fn n -> static_loop(n, tl(@closes), 0.0) end)}")
    module = load!(first)
    IO.puts("call_ns #{best(fn n -> plugin_loop(n, module, tl(@closes), 0.0) end)}")
  end

  def main(["proc", good, bad]) do
    good = start(good)
    {:ok, value} = ask(good)
    IO.puts("value #{value}")

    times =
      for _ <- 1..2000 do
        t0 = now()
        {:ok, _} = ask(good)
        now() - t0
      end

    IO.puts("proc_us #{median(times) / 1000}")
    {:exit, status} = ask(start(bad))
    IO.puts("survived child ended with status #{status}")
    {:ok, value} = ask(good)
    IO.puts("value #{value}")
  end

  # loading: the VM keeps the current and the old code of a module; delete makes it old, purge frees it

  defp load(path) do
    with {:ok, code} <- File.read(path),
         info when is_list(info) <- :beam_lib.info(code),
         module = info[:module],
         # a second file with the same module name would replace the first one, or a module of the host
         false <- :code.is_loaded(module),
         {:module, _} <- :code.load_binary(module, String.to_charlist(path), code) do
      if function_exported?(module, :evaluate, 1) do
        {:ok, module}
      else
        unload(module)
        {:error, "no evaluate/1 in #{inspect(module)}"}
      end
    else
      {:error, :beam_lib, reason} -> {:error, inspect(reason)}
      {:error, reason} -> {:error, inspect(reason)}
      _ -> {:error, "its module name is already taken"}
    end
  end

  defp load!(path) do
    {:ok, module} = load(path)
    module
  end

  defp unload(module) do
    :code.delete(module)
    :code.purge(module)
  end

  defp once(path) do
    module = load!(path)
    value = module.evaluate(@closes)
    unload(module)
    value
  end

  # watch: plugins is %{name => {signature, module or nil when there is nothing to call}}

  defp watch(dir, plugins, last) do
    found = for path <- fleet(dir), {:ok, s} <- [File.stat(path, time: :posix)], into: %{}, do: {Path.basename(path, ".beam"), {path, s}}
    first? = last == nil

    plugins =
      Map.filter(plugins, fn {name, {_, module}} ->
        Map.has_key?(found, name) or
          (
            if module, do: unload(module)
            IO.puts("unload #{name}")
            false
          )
      end)

    plugins =
      Enum.reduce(Enum.sort(found), plugins, fn {name, {path, s}}, plugins ->
        # File.stat gives whole seconds: the hash catches a same-size cp within the same second
        signature = {s.inode, s.mtime, s.size, with({:ok, bytes} <- File.read(path), do: :erlang.md5(bytes))}

        case plugins do
          %{^name => {^signature, _}} -> plugins
          _ -> Map.put(plugins, name, {signature, reload(name, path, plugins[name])})
        end
      end)

    {values, plugins} = Enum.flat_map_reduce(Enum.sort(plugins), plugins, &call/2)
    line = Enum.join(["tick" | values], " ")
    if line != last, do: IO.puts(line)
    if first?, do: IO.puts("ready")
    Process.sleep(50)
    watch(dir, plugins, line)
  end

  defp reload(name, path, old) do
    with {_, module} when module != nil <- old, do: unload(module)

    case load(path) do
      {:ok, module} ->
        IO.puts("load #{name}")
        module

      {:error, reason} ->
        IO.puts("loadfail #{name} #{one_line(reason)}")
        nil
    end
  end

  defp call({_, {_, nil}}, plugins), do: {[], plugins}

  defp call({name, {signature, module}}, plugins) do
    value = module.evaluate(@closes)
    true = is_number(value)
    {["#{name}=#{value}"], plugins}
  catch
    kind, reason ->
      IO.puts("error #{name} #{one_line(Exception.format_banner(kind, reason, __STACKTRACE__))}")
      unload(module)
      {[], Map.put(plugins, name, {signature, nil})}
  end

  defp one_line(text), do: String.replace(text, ~r/\s+/, " ")
  defp fleet(dir), do: Path.wildcard(Path.join(dir, "*.beam"))

  defp mark(label) do
    IO.puts("mark #{label}")
    "" <> _ = IO.read(:line)
  end

  # bench

  defp now, do: System.monotonic_time(:nanosecond)
  defp median(times), do: Enum.at(Enum.sort(times), div(length(times), 2))
  defp best(loop), do: Enum.min(for _ <- 1..5, do: per_call(loop, now(), 0))

  defp per_call(loop, t0, n) do
    loop.(1_000_000)
    t = now() - t0
    if t < 100_000_000, do: per_call(loop, t0, n + 1_000_000), else: t / (n + 1_000_000)
  end

  # the Erlang compiler inlines nothing unless asked: first/1 stays a call
  defp first([first | _]), do: first
  defp static_loop(0, _, sum), do: sum
  defp static_loop(n, rest, sum), do: static_loop(n - 1, rest, sum + first([n * 1.0 | rest]))
  defp plugin_loop(0, _, _, sum), do: sum
  defp plugin_loop(n, module, rest, sum), do: plugin_loop(n - 1, module, rest, sum + module.evaluate([n * 1.0 | rest]))

  # fallback: a port is a child process owned by the VM

  defp start(exe), do: Port.open({:spawn_executable, exe}, [:binary, :exit_status, line: 4096])

  defp ask(port) do
    Port.command(port, [Enum.join(@closes, " "), "\n"])

    receive do
      {^port, {:data, {:eol, line}}} -> {:ok, String.to_float(line)}
      {^port, {:exit_status, status}} -> {:exit, status}
    end
  end
end
