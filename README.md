# Profile

This repo contains my configured profile dotfiles, plus setup scripts.

Shell Theme: [bobthefish](https://github.com/oh-my-fish/theme-bobthefish)

![alt text](https://cloud.githubusercontent.com/assets/53660/18028510/f16f6b2c-6c35-11e6-8eb9-9f23ea3cce2e.gif)

Vim style:

![alt text](docs/vim.png "Vim styling")

## Supported Environments

- Debian-based Linux distros (Ubuntu and Mint have been tested)
- MacOS

## Installing

From repo root, run the following commands.

On Linux:

```sh
sudo ./install-toolchain.sh
./setup-profile.sh
```

On Mac:

```sh
./install-toolchain.sh
./setup-profile.sh
```

Note that the installed `.ssh/config` file will need to be customized or
omitted if you're not me, since it includes references to my publickey files.

## Configured Tools

### Toolchains

- Go: installs and adds to path

### Shell

- Installs and `chsh` to [Fish](https://fishshell.com/)
- Uses [Oh My Fish](https://github.com/oh-my-fish/oh-my-fish)
- Sets the theme to [bobthefish](https://github.com/oh-my-fish/theme-bobthefish)
- Installs a [Nerd Font](https://github.com/ryanoasis/nerd-fonts) to show the nifty
  symbols used by the theme

### Configs

- **Git** config with commonly-used aliases, including helpers in `~/scripts`
- **Vim** config and a small number of plugins
- **SSH** config, see [doc](docs/ssh.md)

## Why These Choices?

See [Why Not X?](docs/why-not.md)
