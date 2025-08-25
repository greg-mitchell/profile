# Why Not X?

This documents my reasons for the particular tech choices.

## Shells

### Bash

Bash is a fine default for scripting, but it has limited user-friendly features
like advanced completions or information-rich prompts.

### Zsh

I tried very hard to get zsh to work well, but kept removing the plugins that
improved the look and feel. The several autocomplete plugins also conflicted
with keybindings and interacted in unexpected ways. All the plugins said they
were inspired by Fish, so I just tried it.

Fish is fast, pretty, and basically works well out of the box.

## Pathogen Plugins

I have a very minimal set of plugins for Vim, and mostly copied a basic .vimrc.
Why? I just don't use Vim as my daily driver editor, so my top need is init
speed and being unobtrusive for Git commits and editing over SSH.

Whitespace highlighting is the one plugin that clearly offers a lot of value,
since I don't want to have to manually fix that crap which definitely gets
highlighted on code reviews.
