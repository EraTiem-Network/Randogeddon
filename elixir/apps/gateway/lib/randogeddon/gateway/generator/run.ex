defmodule Randogeddon.Gateway.Generator.Run do
  @moduledoc """
  What a generation and a spoiler log's background run do, each in a task of `Randogeddon.Gateway.Generator`'s. A task
  owns its Generate.py's port (`Randogeddon.Gateway.ProcessRun`) and tells the generator what happens as it happens
  (casts: its log's lines, its progress, its process once started); the generator ends or holds it through
  `ProcessRun.end_run/2` and `ProcessRun.pause/2`.

  The folders Generate.py writes into (a temporary one, the session's) are Archipelago's user's to write too: each file
  is written new and read only as a regular file, never through a link put there
  (`Randogeddon.Gateway.SharedFolder`).
  """

  require Logger

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Gateway.Apworlds.Versions
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.Generation
  alias Randogeddon.Gateway.KeptFiles
  alias Randogeddon.Gateway.OwnWorlds
  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SharedFolder
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.SpoilerStages.State
  alias Randogeddon.Gateway.WorldHashes

  # Our scripts beside Generate.py in the image: this one leaves its host.yaml as it is
  @generate_run "generate_run.py"
  # How much of Generate.py's output is kept for its result: its last lines
  @max_lines 2000
  # The most a generated seed may be (copied from Generate.py's output): an uploaded one may unpack to 512 MB
  @max_generated_seed 2 * 1024 * 1024 * 1024
  # How much longer than a seed a spoiler log's background run may take
  @background_time_factor 4

  @typedoc """
  A task's context: the generator's pid, its settings, the key its log and process go under (a session's ID; a
  spoiler log's run: `{:spoiler, id}`) and its log's reference.
  """
  @type context :: %{server: pid(), config: map(), key: String.t() | {:spoiler, String.t()}, ref: reference()}

  @doc """
  Generates session `id`'s seed (the context's key) from `request`; `{:error, {:conflict, why}}` if it has one already.
  A release the gateway doesn't have is a result with the reason as its log.
  """
  @spec generate(context(), GenerateRequest.t()) :: {:ok, GenerateResult.t()} | {:error, {:conflict, String.t()}}
  def generate(%{config: config, key: id} = ctx, %GenerateRequest{} = request) do
    if SessionDirs.seed(config.dirs, id) != nil do
      {:error, {:conflict, "Session #{id} has a seed already"}}
    else
      case Archipelago.home(config.ap_root, request.ap_version) do
        {:ok, home} -> {:ok, generate_in(ctx, request, home)}
        {:error, message} -> {:ok, %GenerateResult{log: [message]}}
      end
    end
  end

  defp generate_in(%{config: config} = ctx, request, home) do
    apworlds = config.apworlds
    release = apworlds.release(request.ap_version)
    GenServer.cast(ctx.server, {:progress, ctx.key, %GenerationProgress{stage: "STARTING", percent: 0}})

    # The APWorlds of its games, kept by their checksum: the later runs of its spoiler need the very same. With locks,
    # the Lockageddon the image brings too (a later image may bring another under the same release)
    used =
      release.games
      |> Enum.filter(&(&1.game in request.games))
      |> Enum.map(& &1.apworld)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    result =
      apworlds.holding(request.ap_version, fn ->
        hashes = apworlds |> hashes(request, home, used) |> with_versions(apworlds, request, release)

        case WorldHashes.chosen(apworlds, request.ap_version, home, known(hashes)) do
          {:ok, versions} -> run(ctx, request, {home, versions}, hashes)
          {:error, name} -> %GenerateResult{log: ["The chosen version of #{name} isn't kept any more: choose another"]}
        end
      end)

    # Stopped for its time or cancelled: no game is to blame
    if result.seed_name != nil or result.stopped_after_minutes != nil or result.cancelled do
      result
    else
      %{result | suspects: Generation.suspects(request.games, result.log, release, apworlds.files())}
    end
  end

  defp hashes(apworlds, request, home, used) do
    files =
      Map.new(used, fn file ->
        case apworlds.file_of(request.ap_version, file) do
          nil -> {file, ""}
          path -> {file, WorldHashes.sha256(path)}
        end
      end)

    with true <- Generation.locks?(request),
         hash when is_binary(hash) <- WorldHashes.bundled(home, :lockageddon) do
      Map.put(files, WorldHashes.bundled_lockageddon(), hash)
    else
      _ -> files
    end
  end

  # The older APWorlds chosen for a game in place of the library's
  defp with_versions(hashes, apworlds, request, release) do
    for {game, hash} <- request.versions, game in request.games, reduce: hashes do
      hashes ->
        newest = Enum.find_value(release.games, &(&1.game == game && &1.apworld))
        kept = apworlds.version_of(request.ap_version, hash)

        cond do
          newest != nil and hashes[newest] == hash -> hashes
          kept != nil -> hashes |> Map.delete(newest) |> Map.put(Versions.file_of(kept), hash)
          true -> Map.put(hashes, newest || game, hash)
        end
    end
  end

  # An APWorld whose file couldn't be read has no hash: nothing to look up
  defp known(hashes), do: Map.reject(hashes, fn {_name, hash} -> hash == "" end)

  defp run(%{config: config} = ctx, request, {home, versions}, hashes) do
    work = value!(ProcessTemp.make("generate", temp_options(config)))

    try do
      # What it is generated from, by file name: written here, and kept as it is (not read back from here)
      yamls = yaml_files(request)
      done!(SharedFolder.folder(work, "players"))
      done!(SharedFolder.folder(work, "output"))
      Enum.each(yamls, fn {name, content} -> done!(SharedFolder.write(work, "players/" <> name, content)) end)

      Logger.info("Generating a seed from #{length(request.yamls)} YAMLs with Archipelago #{request.ap_version}")
      # A seed number of its own, kept: its spoiler log's later levels are generated with it again. The seed itself
      # only with a spoiler without playthrough (level 1), so the session can start; the playthrough comes in the
      # background. Race mode: nobody can reproduce the seed, and it has no spoiler log (nothing to complete after)
      seed = seed_number()
      settings = Generation.arguments(request)
      spoiler = if request.race, do: ["--race", "--spoiler", "0"], else: ["--spoiler", "1"]
      paths = {Path.join(work, "players"), Path.join(work, "output")}
      command = generate_command(config, home, script(home, @generate_run), paths, seed) ++ spoiler ++ settings

      # What ran, so it can be run again by hand
      line(ctx, "$ cd #{Path.expand(home)}")
      line(ctx, "$ #{Generation.shown(command)}")
      line(ctx, "[gateway] YAMLs: #{yamls |> Enum.map(&elem(&1, 0)) |> Enum.sort() |> Enum.join(", ")}")

      network = yamls |> Enum.map(&elem(&1, 1)) |> Confine.worlds_network()
      confine = Confine.with_logs(%Confine{network: network, write: [work]}, home)
      env = OwnWorlds.environment(config.apworlds, request.ap_version, versions, work)
      options = run_options(ctx, config.minutes * 60_000, confine, env)

      case ProcessRun.run(command, home, {:queue.new(), 0}, &generation_line(ctx, &1, &2), options) do
        {:ok, ran} ->
          generated(ctx, request, ran, %{work: work, yamls: yamls, seed: seed, settings: settings, hashes: hashes})

        {:error, reason} ->
          line(ctx, "[gateway] Generate.py could not be started: #{inspect(reason)}")
          %GenerateResult{log: ["Generate.py could not be started: #{inspect(reason)}"]}
      end
    after
      ProcessTemp.remove(work)
    end
  end

  # A line of Generate.py's output: into its log, its stage if it starts one, and kept for the result
  defp generation_line(ctx, text, kept) do
    line(ctx, text)

    case Generation.progress(text) do
      nil -> :ok
      progress -> GenServer.cast(ctx.server, {:progress, ctx.key, progress})
    end

    keep(kept, text)
  end

  # Only its end is of use (the error, the seed's name): the rest of a long output isn't kept
  defp keep({lines, count}, text) when count >= @max_lines, do: {:queue.in(text, :queue.drop(lines)), count}
  defp keep({lines, count}, text), do: {:queue.in(text, lines), count + 1}

  defp generated(%{config: config} = ctx, request, ran, prepared) do
    lines = ran.acc |> elem(0) |> :queue.to_list()
    minutes = config.minutes

    case ran.ended do
      :cancelled ->
        line(ctx, "[gateway] Cancelled")
        %GenerateResult{log: Enum.take(lines, -20), cancelled: true}

      :stopped ->
        Logger.warning("Generating took longer than #{minutes} minutes: stopped")
        line(ctx, "[gateway] Stopped: it took longer than #{minutes} minutes")
        %GenerateResult{log: Enum.take(lines, -20), stopped_after_minutes: minutes}

      _ ->
        seed_or_failure(ctx, request, ran.status, lines, prepared)
    end
  end

  defp seed_or_failure(ctx, request, status, lines, prepared) do
    # Only a regular file of its output is taken (copied, never through a link), into the session's directory
    zip =
      prepared.work
      |> SharedFolder.files("output")
      |> Map.keys()
      |> Enum.sort()
      |> Enum.find(&(String.starts_with?(&1, "AP_") and String.ends_with?(&1, ".zip")))

    if zip do
      install(ctx, request, zip, lines, prepared)
    else
      hint = Generation.killed_hint(status)
      line(ctx, "[gateway] Generate.py ended with exit code #{status}, without a seed#{hint}")
      %GenerateResult{log: failure_log(lines, hint)}
    end
  end

  # The error from its traceback on, not the list of every world it prints first
  defp failure_log(lines, hint) do
    error =
      case Generation.last_traceback(lines) do
        nil -> Enum.take(lines, -60)
        at -> lines |> Enum.drop(at) |> Enum.take(60)
      end

    log = if String.trim(hint) == "", do: error, else: error ++ [String.trim(hint)]
    if log == [], do: ["Generate.py ended without a seed"], else: log
  end

  defp install(%{config: config, key: id} = ctx, request, zip, lines, prepared) do
    target = SessionDirs.dir(config.dirs, id)
    File.mkdir_p!(target)
    done!(copy_seed(prepared.work, zip, target))

    :ok = keep_generation(config, id, request, prepared)
    :ok = KeptFiles.keep(config.dirs, id)

    seed_name = zip |> String.replace_prefix("AP_", "") |> String.replace_suffix(".zip", "")
    Logger.info("Generated seed #{seed_name}")
    line(ctx, "[gateway] Seed #{seed_name}")
    %GenerateResult{seed_name: seed_name, seed_file: zip, log: Enum.take(lines, -10)}
  end

  # What it was generated from, for its spoiler log's later levels (a race has none)
  defp keep_generation(_config, _id, %{race: true}, _prepared), do: :ok

  defp keep_generation(config, id, request, prepared) do
    target = SessionDirs.dir(config.dirs, id)
    done!(SharedFolder.folder(target, "generation/players"))

    Enum.each(prepared.yamls, fn {name, content} ->
      done!(SharedFolder.write(target, "generation/players/" <> name, content))
    end)

    state = %State{
      seed: prepared.seed,
      release: request.ap_version,
      level: 1,
      apworlds: prepared.hashes,
      arguments: prepared.settings
    }

    done!(SpoilerStages.save(config.dirs, id, state))
  end

  # The seed copied in pieces from its output into the session's directory, written new there
  defp copy_seed(work, zip, target), do: copy_seed(work, zip, target, make_ref())

  defp copy_seed(work, zip, target, ref) do
    SharedFolder.write(target, zip, fn writer ->
      case SharedFolder.copy_to(work, "output/" <> zip, writer, @max_generated_seed) do
        :ok -> :ok
        {:error, reason} -> throw({ref, reason})
      end
    end)
  catch
    :throw, {^ref, reason} -> {:error, reason}
  end

  @doc """
  Completes session `id`'s spoiler log (the context's key `{:spoiler, id}`) from `state` to `level`: Generate.py once
  more with the seed's number and inputs, only its spoiler, with the very APWorlds the seed was generated with; taken
  only if it places everything as the seed did. Where it can't go on, the state says why (`stopped`).
  """
  @spec complete_spoiler(context(), State.t(), pos_integer()) :: :ok
  def complete_spoiler(%{config: config, key: {:spoiler, id}} = ctx, %State{} = state, level) do
    case Archipelago.home(config.ap_root, state.release) do
      {:ok, home} ->
        case WorldHashes.chosen(config.apworlds, state.release, home, state.apworlds) do
          {:ok, versions} -> complete_with(ctx, state, level, {home, versions})
          {:error, changed} -> stop(config, id, state, "#{changed} changed since the seed was generated")
        end

      {:error, _} ->
        stop(config, id, state, "Archipelago #{state.release} is gone from the gateway")
    end
  end

  defp complete_with(%{config: config, key: {:spoiler, id}} = ctx, state, level, home) do
    GenServer.cast(ctx.server, {:new_log, ctx.key, ctx.ref, state.release})
    text = config.apworlds.holding(state.release, fn -> run_spoiler(ctx, state, level, home) end)

    with text when is_binary(text) <- text,
         {:ok, current} <- SessionDirs.spoiler(config.dirs, id) do
      if SpoilerStages.placements_of(text) == SpoilerStages.placements_of(current) do
        # Beside it, then in its place at once (never through a link put there)
        dir = SessionDirs.dir(config.dirs, id)
        done!(SharedFolder.write(dir, Path.basename(SessionDirs.spoiler_file(config.dirs, id)), text))
        done!(SpoilerStages.save(config.dirs, id, %{state | level: level}))
        :ok = KeptFiles.keep(config.dirs, id, ["spoiler.txt", SpoilerStages.path()])
        line(ctx, "[gateway] The spoiler log is at level #{level} now")
        Logger.info("Spoiler log of #{id} at level #{level}")
      else
        line(ctx, "[gateway] Its placements differ from the seed's: the spoiler log stays at level #{state.level}")
        why = "the placements differ from the seed's (an APWorld that doesn't place the same with the same seed)"
        stop(config, id, state, why)
      end
    end

    :ok
  end

  defp stop(config, id, state, why) do
    case SpoilerStages.save(config.dirs, id, %{state | stopped: why}) do
      :ok -> KeptFiles.keep(config.dirs, id, [SpoilerStages.path()])
      {:error, reason} -> Logger.warning("Spoiler log of #{id}: its state can't be written: #{inspect(reason)}")
    end
  end

  # Generate.py once more for the session, only its spoiler log at `level`; its text, or nil (ended, failed)
  defp run_spoiler(%{config: config, key: {:spoiler, id}} = ctx, state, level, {home, versions}) do
    output = value!(ProcessTemp.make("spoiler", temp_options(config)))

    try do
      # Generate.py with a playthrough that doesn't give up
      script = script(home, SpoilerStages.spoiler_run())
      players = Path.join(SessionDirs.generation_dir(config.dirs, id), "players")

      command =
        generate_command(config, home, script, {players, output}, state.seed) ++
          ["--spoiler", Integer.to_string(level), "--spoiler_only"] ++ state.arguments

      line(ctx, "$ cd #{Path.expand(home)}")
      line(ctx, "$ #{Generation.shown(command)}")
      limit = config.minutes * @background_time_factor
      confine = %Confine{network: Confine.network_of(players), write: [output], read: [players]}
      # Its time, without the time it is paused
      env = OwnWorlds.environment(config.apworlds, state.release, versions, output)
      options = run_options(ctx, limit * 60_000, Confine.with_logs(confine, home), env)

      log_line = fn text, acc ->
        line(ctx, text)
        acc
      end

      case ProcessRun.run(command, home, nil, log_line, options) do
        {:ok, ran} ->
          spoiler_of(ctx, state, ran, output, limit)

        {:error, reason} ->
          line(ctx, "[gateway] Generate.py could not be started: #{inspect(reason)}")
          stop(config, id, state, "Generate.py could not be started (see its log)")
          nil
      end
    after
      ProcessTemp.remove(output)
    end
  end

  defp spoiler_of(%{config: config, key: {:spoiler, id}} = ctx, state, ran, output, limit) do
    case ran.ended do
      :yields ->
        line(ctx, "[gateway] Ended (a change of the APWorlds, or its session is gone): it starts over later")
        nil

      :stopped ->
        line(ctx, "[gateway] Stopped: it took longer than #{limit} minutes")
        stop(config, id, state, "it took longer than #{limit} minutes")
        nil

      _ ->
        read_spoiler(ctx, state, ran.status, output)
    end
  end

  # Its output folder is Archipelago's user's to write: only a regular file is read, never through a link
  defp read_spoiler(%{config: config, key: {:spoiler, id}} = ctx, state, status, output) do
    spoiler =
      output
      |> SharedFolder.files()
      |> Map.keys()
      |> Enum.sort()
      |> Enum.find(&String.ends_with?(&1, "_Spoiler.txt"))

    if spoiler do
      value!(SharedFolder.read_text(output, spoiler, SeedFiles.max_spoiler_file()))
    else
      hint = Generation.killed_hint(status)
      line(ctx, "[gateway] Generate.py ended with exit code #{status}, without a spoiler log#{hint}")
      stop(config, id, state, "Generate.py ended with exit code #{status} (see its log)#{hint}")
      nil
    end
  end

  # Generate.py's (or a script's that takes the same) command: the players' YAMLs, the output, the seed number
  defp generate_command(config, home, script, {players, output}, seed) do
    python = Archipelago.python(home, config.python)

    [python, script, "--player_files_path", Path.expand(players), "--outputpath", Path.expand(output)] ++
      ["--seed", Integer.to_string(seed)]
  end

  # Each YAML by a safe, numbered file name; with locks the Lockageddon slot's last
  defp yaml_files(request) do
    named =
      request.yamls
      |> Enum.with_index()
      |> Enum.map(fn {yaml, index} -> {Generation.file_name(yaml.file_name, index), yaml.content} end)

    if Generation.locks?(request) do
      named ++ [{"zz-lockageddon.yaml", Generation.lockageddon_yaml(request)}]
    else
      named
    end
  end

  # 63 random bits: a 64-bit number that isn't negative
  defp seed_number do
    <<_sign::1, number::63>> = :crypto.strong_rand_bytes(8)
    number
  end

  # Our script around Generate.py, next to it in the image; Generate.py itself where there is none
  defp script(home, ours), do: if(File.regular?(Path.join(home, ours)), do: ours, else: "Generate.py")

  defp run_options(ctx, limit, confine, env) do
    on_start = fn proc -> GenServer.cast(ctx.server, {:started, ctx.key, proc}) end
    [start: [user: ctx.config.user, worlds: true, confine: confine, extra: env], limit: limit, on_start: on_start]
  end

  defp temp_options(config), do: [parent: config.temp_parent, user: config.user]

  defp line(ctx, text), do: GenServer.cast(ctx.server, {:line, ctx.key, ctx.ref, text})

  # A step that must be done: its failure ends the generation (raised)
  defp done!(:ok), do: :ok
  defp done!({:error, reason}), do: fail(reason)

  defp value!({:ok, value}), do: value
  defp value!({:error, reason}), do: fail(reason)

  @spec fail(term()) :: no_return()
  defp fail(reason) when is_binary(reason), do: raise(reason)
  defp fail(reason), do: raise("the generation's files: #{inspect(reason)}")
end
