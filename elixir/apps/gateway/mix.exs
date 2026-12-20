defmodule Mix.Tasks.Compile.SharedFolder do
  @moduledoc false
  # The shared folders' helper (c_src/shared_folder.c, run by Randogeddon.Gateway.SharedFolder) built with the system's
  # C compiler (CC, else cc) into the app's priv/ in _build, when the source is newer than the program there. Where
  # there is no Linux or no compiler (a checkout on Windows) it isn't built, said and no error: the rest compiles, and
  # SharedFolder answers {:error, :unavailable}. Here rather than in lib/: the gateway's own modules are compiled after
  # its compilers run, and no Hex package (elixir_make) for one file
  use Mix.Task.Compiler

  @source Path.expand("c_src/shared_folder.c", __DIR__)
  @flags ~w(-std=c17 -O2 -Wall -Wextra -Werror -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=2 -fstack-protector-strong
            -fstack-clash-protection -fPIE -pie -Wl,-z,relro -Wl,-z,now -Wl,-z,noexecstack)

  @impl Mix.Task.Compiler
  def run(_args) do
    target = target()

    cond do
      :os.type() != {:unix, :linux} -> skip("not on Linux")
      compiler() == nil -> skip("no C compiler (cc, or CC)")
      not Mix.Utils.stale?([@source], [target]) -> {:noop, []}
      true -> build(compiler(), target)
    end
  end

  @impl Mix.Task.Compiler
  def clean do
    _ = File.rm(target())
    :ok
  end

  # The gateway's place in _build, also when Mix runs this from the umbrella (which has no app_path of its own)
  defp target, do: Path.join(Mix.Project.build_path(), "lib/gateway/priv/shared_folder")

  defp compiler do
    case System.get_env("CC", "") do
      "" -> System.find_executable("cc")
      cc -> System.find_executable(cc)
    end
  end

  defp skip(why) do
    Mix.shell().info("shared_folder: not built (#{why}); Randogeddon.Gateway.SharedFolder is unavailable here")
    {:noop, []}
  end

  defp build(compiler, target) do
    File.mkdir_p!(Path.dirname(target))

    case System.cmd(compiler, @flags ++ [@source, "-o", target], stderr_to_stdout: true) do
      {_output, 0} ->
        Mix.shell().info("Compiled #{Path.relative_to_cwd(@source)}")
        {:ok, []}

      {output, status} ->
        _ = File.rm(target)
        Mix.shell().error(output)

        diagnostic = %Mix.Task.Compiler.Diagnostic{
          file: @source,
          severity: :error,
          message: "#{Path.basename(compiler)} ended with #{status}",
          position: 0,
          compiler_name: "shared_folder"
        }

        {:error, [diagnostic]}
    end
  end
end

defmodule Randogeddon.Gateway.MixProject do
  @moduledoc false
  use Mix.Project

  # VERSION in SemVer for Mix (elixir/mix.exs): a fourth part as build metadata
  @version "../../VERSION"
           |> Path.expand(__DIR__)
           |> File.read!()
           |> String.trim()
           |> String.replace(~r/^(\d+\.\d+\.\d+)\.(\d+)(-[^+]*)?$/, "\\1\\3+\\2")

  def project do
    [
      app: :gateway,
      version: @version,
      build_path: "../../_build",
      config_path: "../../config/config.exs",
      deps_path: "../../deps",
      lockfile: "../../mix.lock",
      elixir: "~> 1.20",
      elixirc_paths: elixirc_paths(Mix.env()),
      # The shared folders' helper (Mix.Tasks.Compile.SharedFolder above) after the gateway's own modules
      compilers: Mix.compilers() ++ [:shared_folder],
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      mod: {Randogeddon.Gateway.Application, []},
      extra_applications: [:logger]
    ]
  end

  # The tests' stand-ins (a MultiServer speaking WebSocket, a client) in test/support
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:core, in_umbrella: true},
      {:bandit, "~> 1.16"},
      {:plug, "~> 1.20"},
      {:plug_crypto, "~> 2.1"},
      # The relay: game clients' WebSockets on Bandit, and the gateway's own WebSocket client to MultiServer (Mint)
      {:websock_adapter, "~> 0.7"},
      {:mint_web_socket, "~> 1.0"}
    ]
  end
end
