-- .testing.lua -- configuration of testing.nvim for this project.
-- Written by `testing migrate`; edit freely (it is never overwritten). Every key is optional; the
-- keys are documented in testing.nvim's docs/CONFIG.md. Loading this file executes it (same trust
-- as running the specs).
return {
  -- Lua module root of the project.
  plugin = "markdown",
  -- How the spec files are run: "auto" = sniffed per file, "h" = on the project's own TESTS/harness.lua,
  -- "script" = a self-running script in its own process.
  -- TESTS/sheets_spec.lua is busted style: one case per test sheet (`sheet:<id>`, testing sheets report).
  dialect = { ["TESTS/sheets_spec.lua"] = "busted", ["*"] = "h" },
  -- Dependencies (directory names) put on the runtimepath: $<NAME>_DIR, .deps/<name>, ../<name>,
  -- stdpath('data')/lazy/<name>.
  deps = { "color_my_ascii.nvim", "hover.nvim", "lib.nvim" },
  -- "none" = all specs in one nvim, "file" = one nvim per spec file
  -- (nothing leaks from one file into the next).
  isolated = "file",
  -- Environment variables the specs read; a child editor inherits an allowlist only (never secrets).
  env_allow = { "MAGICK_*" },
  -- Guards (testing.nvim docs/GUARDS.md). The suite runs `isolated = "file"`, so setup() state
  -- and the child's own stdpath sandbox are harmless; everything below is checked strictly.
  -- (TESTS/testing_config_spec.lua pins these four modes so none is quietly relaxed again.)
  guards = {
    fs = "error",
    state = "error",
    process_net = "error",
    deprecation = "error",
  },
  guard_allow = {
    -- `rg` is the real search tool of the file-refs / link-delete features; `cmd` runs the
    -- short-name probe (`cmd /c for %I`) of the path resolver on Windows.
    -- `wsl`, `tmux` (and `sh` for the fzf probe on Linux) run the real fzf-lua window of pty_table_list_spec.lua.
    -- `nvim` is the embedded editor of the screen spec (table_render_screen_spec.lua); `taskkill` / `powershell` are how its handle is killed and checked on Windows.
    spawn = { "rg", "cmd", "nvim", "taskkill", "powershell", "ps", "wsl", "tmux", "sh", "cat", "rm" },
  },
  -- The runner counts which commands, keymaps and autocommands the specs exercise (docs/SURFACE.md of testing.nvim);
  -- `scripts/test.sh surface` compares that with surface.baseline.json (a regression gate, not a percentage).
  surface = { track = true },
  -- Findings the minimal conformance editor cannot avoid (docs/CONFORMANCE.md of testing.nvim); reviewed 2026-10-14.
  conformance = {
    -- gated: a failed check makes `scripts/test.sh conformance` exit 1
    gate = true,
    waivers = {
      {
        check = "K14",
        text = ":Hover",
        reason = ":Hover belongs to hover.nvim, which markdown.nvim loads as a dependency; hover.nvim documents it",
        expires = "2027-04-14",
      },
    },
  },
  -- The pipeline is derived (`scripts/test.sh ci list`). The GitHub workflow is generated from `workflow`:
  -- `testing init --workflow=public --force` writes it (testing.nvim docs/WORKFLOW-CI.md), the step
  -- workflow-in-sync checks it.
  ci = {
    workflow = {
      name = "markdown.nvim",
      layout = "hosted",
      -- the steps that depend on the platform: the windows and macOS legs run only these
      platform = { "suite", "conformance" },
      packages = { { name = "ripgrep", why = "file_refs_spec scans the workspace with rg" } },
      -- `testing ci land`: a check branch ci/** runs the hosted legs, main moves only once it is green there
      land = { mac_later = true },
      -- the job that moves `ci-verified` after a green push
      publish = {
        why = "buffer-ctx.nvim checks out markdown.nvim at ci-verified (its test sheet bctx-mdlink-markdown)",
      },
    },
    steps = {
      ["workflow-in-sync"] = { preset = "workflow-in-sync" },
    },
  },
}
