function pyactivate
    set -l ACTIVATE_PATH ".venv/bin/activate.fish"
    if not test -e $ACTIVATE_PATH
        echo "Must be run in a Python package with a .venv!"
        return 1
    end
    source "$ACTIVATE_PATH"
end
