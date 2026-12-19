# What needs Linux (/proc, POSIX modes) is left out elsewhere (tag: linux), and what needs the shared folders'
# helper where it isn't built (tag: shared_folder: no compiler), and what runs the zygote (archipelago/zygote.py)
# where there is no python3 or no checkout of it beside elixir/ (tag: python). The helper's GenServer runs once for
# every test that uses it, as it will in the gateway
linux = :os.type() == {:unix, :linux}
helper = Randogeddon.Gateway.SharedFolder.helper() != nil
zygote = Path.expand("../../../../archipelago/zygote.py", __DIR__)
python = System.find_executable("python3") != nil and File.regular?(zygote)

if helper, do: {:ok, _} = Randogeddon.Gateway.SharedFolder.start_link([])

exclude =
  if(linux, do: [], else: [linux: true]) ++
    if(linux and helper, do: [], else: [shared_folder: true]) ++
    if(linux and python, do: [], else: [python: true])

ExUnit.start(exclude: exclude)
