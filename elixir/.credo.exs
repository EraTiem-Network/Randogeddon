# Credo's checks, run strict (`mix credo --strict`, also in the image build): its defaults plus a @spec on every public
# function, at most 120 characters a line as the formatter
%{
  configs: [
    %{
      name: "default",
      files: %{
        included: ["config/", "apps/*/lib/", "apps/*/test/"],
        excluded: [~r"/_build/", ~r"/deps/"]
      },
      strict: true,
      color: true,
      checks: %{
        extra: [
          {Credo.Check.Readability.Specs, []},
          {Credo.Check.Readability.MaxLineLength, [max_length: 120]},
          # A module named in full once or twice reads better than an alias at the top
          {Credo.Check.Design.AliasUsage, [if_nested_deeper_than: 1, if_called_more_often_than: 2]}
        ]
      }
    }
  ]
}
