require("krish.core.large_file") -- must be first: registers BufReadPre guard before foldmethod is set
require("krish.core.options")
require("krish.core.keymaps")
require("krish.core.compile_run")
require("krish.core.cf_test")
require("krish.core.auto_cmds")
require("krish.core.zen_tmux").setup()
require("krish.core.docs")
require("krish.core.manhover")
