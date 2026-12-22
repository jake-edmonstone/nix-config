use std/assert
assert $env.config.rm.always_trash
assert equal $env.config.edit_mode "vi"
assert equal ($env.config.keybindings | where name starts-with "fzf_" | get name) [fzf_history]
assert not ($env.__fzf_completer_registered? | default false)
cd $nu.home-dir
$env.USER = "test-user"
assert not ((do $env.PROMPT_COMMAND | ansi strip) | str contains "test-user")
$env.SSH_TTY = "/dev/test"
assert ((prompt-path | ansi strip) | str starts-with "test-user in ")
assert ((prompt-path) | str contains $"(ansi attr_bold)~")
assert ((do $env.PROMPT_INDICATOR_VI_INSERT) | str contains $"(ansi attr_bold)λ")
assert equal (duration-label 754000) "12m 34s"
mkcd repo
assert not ((do $env.PROMPT_COMMAND | ansi strip) | str contains "test-user")
git init -q -b main
"change" | save example
assert equal (lla | get name | sort) [".git" example]
assert ((git-info) | str contains $"(ansi $theme.pink)main")
assert ((git-info) | str contains $"(ansi $theme.green)?1")
mkcd subdir
assert ((prompt-path) | str contains $"(ansi attr_bold)repo(ansi reset)(ansi $theme.purple)/(ansi attr_bold)subdir")
