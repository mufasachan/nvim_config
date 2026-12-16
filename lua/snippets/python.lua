local ls = require "luasnip"
local s = ls.snippet
local sn = ls.snippet_node
local i = ls.insert_node
local t = ls.text_node
local c = ls.choice_node
local r = ls.restore_node
local fmta = require("luasnip.extras.fmt").fmta

-- marimo ---------------------------------------------------------------------
-- Templates use fmta (`<>` placeholders) so Python braces stay literal; a
-- literal `<` or `>` must be written `<<` / `>>`. Repeated placeholder names
-- mirror the first occurrence.

--- Only offer marimo snippets in buffers that import marimo.
local function is_marimo()
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, 40, false)) do
    if line:match "^%s*import marimo" then return true end
  end
  return false
end

local function mctx(trig, desc)
  return { trig = trig, desc = desc, condition = is_marimo, show_condition = is_marimo }
end

local function ms(trig, desc, fmt, nodes, opts)
  return s(mctx(trig, desc), fmta(fmt, nodes, { repeat_duplicates = true }), opts)
end

local pep723 = t {
  "# /// script",
  '# requires-python = ">=3.12"',
  "# dependencies = [",
  '#     "marimo",',
  '#     "numpy",',
  "# ]",
  "# ///",
  "",
  "",
}

local snippets = {
  s(
    "mainf",
    {
      t { "def main():", "\t" },
      i(1),
      t { "", "", 'if __name__ == "__main__":', "\tmain()", "" }
    }),

  -- Not gated: meant for an empty file.
  s({ trig = "minit", desc = "marimo notebook skeleton" }, fmta([[
<header>import marimo

app = marimo.App(width="<width>")

with app.setup:
    import marimo as mo
    import numpy as np
    <setup>


@app.cell
def _():
    <body>
    return


if __name__ == "__main__":
    app.run()
]], {
    header = c(1, { pep723, t "" }),
    width = c(2, { t "medium", t "full", t "compact" }),
    setup = i(3),
    body = i(0),
  })),

  ms("mcell", "marimo cell", [[
@app.cell
def _():
    <body>
    return
]], { body = i(0) }),

  s(mctx("mfn", "marimo reusable function / class"), {
    c(1, {
      sn(nil, fmta([[
@app.function
def <name>(<args>):
    <body>
]], { name = i(1, "name"), args = i(2), body = i(3, "pass") })),
      sn(nil, fmta([[
@app.class_definition
class <name>:
    <body>
]], { name = i(1, "Name"), body = i(2, "pass") })),
    }),
    i(0),
  }),

  ms("mmd", "marimo markdown cell (raw f-string: {{ }} for literal braces)", [[
@app.cell<hide>
def _():
    mo.md(
        rf"""
    # <title>

    <body>
    """
    )
    return
]], {
    hide = c(1, { t "(hide_code=True)", t "" }),
    title = i(2, "Title"),
    body = i(0),
  }),

  ms("mui", "marimo control bar + consumer cell", [[
@app.cell
def _():
    <slider> = mo.ui.slider(<srange>, label="<slider>")
    <dropdown> = mo.ui.dropdown(options=[<options>], label="<dropdown>")
    <check> = mo.ui.checkbox(label="<check>")
    mo.hstack([<slider>, <dropdown>, <check>], justify="start")
    return


@app.cell
def _():
    <slider>.value, <dropdown>.value, <check>.value<finish>
    return
]], {
    slider = i(1, "alpha"),
    srange = i(2, "start=0.0, stop=1.0, step=0.05, value=0.5"),
    dropdown = i(3, "model"),
    options = i(4, '"linear", "rbf"'),
    check = i(5, "normalize"),
    finish = i(0),
  }),

  ms("mform", "marimo batch form + gated consumer cell", [[
@app.cell
def _():
    <form> = (
        mo.md(
            """
        **<title>**

        {lr}

        {epochs}
        """
        )
        .batch(
            lr=mo.ui.number(start=1e-6, stop=1.0, value=1e-3, label="learning rate"),
            epochs=mo.ui.slider(1, 200, value=20, label="epochs"),
        )
        .form(submit_button_label="Run")
    )
    <form>
    return


@app.cell
def _():
    mo.stop(<form>.value is None, mo.md("Submit **<title>** to run."))
    lr, epochs = <form>.value["lr"], <form>.value["epochs"]
    <body>
    return
]], {
    form = i(1, "params"),
    title = i(2, "Hyperparameters"),
    body = i(0),
  }),

  ms("mstop", "marimo run button + gated expensive cell", [[
@app.cell
def _():
    <btn> = mo.ui.run_button(label="<label>")
    <btn>
    return


@app.cell
def _():
    mo.stop(not <btn>.value, mo.md("Click **<label>** to run."))
    <body>
    return
]], {
    btn = i(1, "run_btn"),
    label = i(2, "Run"),
    body = i(0),
  }),

  s(mctx("mcache", "marimo cache (disk block / disk decorator / memory decorator)"), {
    c(1, {
      sn(nil, fmta([[
with mo.persistent_cache(name="<name>"):
    <body>
]], { name = i(1, "cache"), body = i(2) })),
      sn(nil, fmta([[
@mo.persistent_cache
def <name>(<args>):
    <body>
]], { name = i(1, "load"), args = i(2), body = i(3, "pass") })),
      sn(nil, fmta([[
@mo.cache
def <name>(<args>):
    <body>
]], { name = i(1, "compute"), args = i(2), body = i(3, "pass") })),
    }),
    i(0),
  }),

  ms("mplot", "marimo reactive chart + selection cell", [[
@app.cell
def _():
    <chart> = mo.ui.<kind>(<fig>)
    <chart>
    return


@app.cell
def _():
    <chart>.value<finish>
    return
]], {
    chart = i(1, "chart"),
    kind = c(2, { t "plotly", t "altair_chart" }),
    fig = i(3, "fig"),
    finish = i(0),
  }),

  s(mctx("mtab", "marimo table / dataframe / data explorer"), fmta([[
<name> = mo.ui.<widget>
<name>
]], {
    name = i(1, "table"),
    widget = c(2, {
      sn(nil, { t "table(", r(1, "df"), t ', selection="multi")' }),
      sn(nil, { t "dataframe(", r(1, "df"), t ")" }),
      sn(nil, { t "data_explorer(", r(1, "df"), t ")" }),
    }),
  }, { repeat_duplicates = true }), { stored = { df = i(1, "df") } }),

  s(mctx("mtabs", "marimo tabs / side-by-side layout"), {
    c(1, {
      sn(nil, fmta([[
mo.ui.tabs({
    "<a>": <a_content>,
    "<b>": <b_content>,
})
]], { a = i(1, "run A"), a_content = i(2), b = i(3, "run B"), b_content = i(4) })),
      sn(nil, fmta([[
mo.hstack([<a>, <b>], widths="equal", gap=2)
]], { a = i(1), b = i(2) })),
    }),
    i(0),
  }),

  ms("mprog", "marimo progress bar loop", [[
for <x> in mo.status.progress_bar(<it>, title="<title>"):
    <body>
]], {
    x = i(1, "batch"),
    it = i(2, "loader"),
    title = i(3, "Training"),
    body = i(0),
  }),

  ms("margs", "marimo CLI argument (python nb.py --name value)", [[
<name> = <conv>(mo.cli_args().get("<name>", <default>))
]], {
    name = i(1, "lr"),
    conv = i(2, "float"),
    default = i(3, "1e-3"),
  }),

  ms("mcallout", "marimo callout", [[
mo.callout(mo.md(f"<msg>"), kind="<kind>")
]], {
    msg = i(1),
    kind = c(2, { t "warn", t "danger", t "info", t "success", t "neutral" }),
  }),
}

local autosnippets = {}

return snippets, autosnippets
