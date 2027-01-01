"""Generate.py, which leaves the release's host.yaml as it is: Archipelago writes its settings again at its end, one
file for every session, which a process shut in to its own session (confine.py) can't.

Usage: python generate_run.py <Generate.py's arguments>
"""
import sys


def main() -> None:
    # Depends on (Archipelago 0.6.8): settings.skip_autosave; Generate.main() returning (args, seed), Main.main(args,
    # seed) as Generate.py runs them
    import settings
    settings.skip_autosave = True
    import own_worlds
    own_worlds.use()
    from Generate import main as arguments
    args, seed = arguments()
    from Main import main as generate
    generate(args, seed)


if __name__ == "__main__":
    sys.argv[0] = "Generate.py"
    main()
