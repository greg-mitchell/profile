if status is-interactive
    # Commands to run in interactive sessions can go here
end

fish_add_path /opt/homebrew/bin
fish_add_path $(go env GOPATH)/bin

# Integrate required nvm env vars
set -gx NVM_DIR (brew --prefix nvm)

