-- Markdown reading mode: text centred with markdown rendered, like reading a
-- blog post. Markdown buffers only: :MDRead / :MarkdownRead toggles it.
-- Settings: vim.g.mdread, only the keys to change, e.g. in options.lua:
--   vim.g.mdread = { width = 100, relativenumber = true }
local defaults = {
  width = 120,
  number = true,
  relativenumber = false,
  dim = false,
  backdrop = 0, -- 0 opaque, 100 see-through
}

local function read()
  local o = vim.tbl_extend("force", defaults, vim.g.mdread or {})
  Snacks.zen({
    toggles = { dim = o.dim },
    win = {
      width = o.width,
      backdrop = { transparent = false, blend = o.backdrop },
      wo = {
        wrap = true,
        linebreak = true,
        number = o.number,
        relativenumber = o.relativenumber,
      },
    },
    on_open = function() require("render-markdown").set(true) end,
    on_close = function() require("render-markdown").set(false) end,
  })
end

return {
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = { heading = { width = "block", left_pad = 1, right_pad = 2 } },
  },
  {
    "folke/snacks.nvim",
    init = function()
      vim.api.nvim_create_autocmd("FileType", {
        pattern = "markdown",
        callback = function(ev)
          for _, name in ipairs({ "MarkdownRead", "MDRead" }) do
            vim.api.nvim_buf_create_user_command(ev.buf, name, read, { desc = "Markdown reading mode" })
          end
        end,
      })
    end,
  },
}
