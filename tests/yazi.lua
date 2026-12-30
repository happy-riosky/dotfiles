local function assert_ratio(expected, label)
	assert(
		vim.deep_equal(rt.mgr.ratio, expected),
		string.format("%s: expected %s, got %s", label, vim.inspect(expected), vim.inspect(rt.mgr.ratio))
	)
end

rt = { mgr = { ratio = { 1, 2, 4 } } }
ya = {
	dbg = function() end,
	emit = function(action)
		assert(action == "app:resize")
	end,
}

local original_require = require
require = function(name)
	if name == "toggle-pane" then
		error("sync plugins cannot yield to require another plugin")
	end
	return original_require(name)
end

local cycle = dofile("home/.config/yazi/plugins/cycle-preview.yazi/main.lua")
local resize = dofile("home/.config/yazi/plugins/resize-preview.yazi/main.lua")
local state = {}

cycle.entry(state)
assert_ratio({ 0, 2, 4 }, "first T")

resize.entry(nil, { args = { "1" } })
assert_ratio({ 0, 2, 5 }, "resize in two-pane mode")

cycle.entry(state)
assert_ratio({ 0, 0, 9999 }, "second T")

resize.entry(nil, { args = { "-1" } })
assert_ratio({ 0, 0, 9999 }, "resize in fullscreen mode")

cycle.entry(state)
assert_ratio({ 1, 2, 5 }, "third T")

cycle.entry(state)
cycle.entry(state)
cycle.entry(state)
assert_ratio({ 1, 2, 5 }, "second layout cycle")

rt.mgr.ratio = { 1, 2, 1 }
resize.entry(nil, { args = { "-1" } })
assert_ratio({ 1, 2, 1 }, "minimum preview ratio")

rt.mgr.ratio = { 1, 2, 9998 }
resize.entry(nil, { args = { "1" } })
assert_ratio({ 1, 2, 9998 }, "maximum preview ratio")

local function chainable(o)
	return setmetatable(o, { __index = function(self)
		return function()
			return self
		end
	end })
end

ui = {
	Row = function(t)
		return chainable(t)
	end,
	Style = function()
		return chainable({})
	end,
	Pos = function(t)
		return t
	end,
	Constraint = { Length = function()
		return {}
	end, Fill = function()
		return {}
	end },
	Table = function(rows)
		return chainable({ rows = rows })
	end,
}
th = { spot = { tbl_col = {}, tbl_cell = {} } }
rt = { plugin = {} }
for _, kind in ipairs({ "spotters", "previewers", "fetchers", "preloaders" }) do
	rt.plugin[kind] = { match = function()
		return {}
	end }
end

local WC_ARGV, WC_STDOUT, WC_FAIL = nil, nil, nil
local SPOTTED = nil
ya.spot_table = function(job, tbl)
	SPOTTED = { job = job, rows = tbl.rows }
end

Command = setmetatable({}, {
	__call = function(_, cmd)
		local b = { argv = { cmd } }
		local function add(_, t)
			if type(t) == "table" then
				for _, v in ipairs(t) do
					b.argv[#b.argv + 1] = v
				end
			else
				b.argv[#b.argv + 1] = t
			end
			return b
		end
		b.arg = add
		b.output = function()
			if WC_FAIL then
				return nil, "no such file or directory"
			end
			WC_ARGV = b.argv
			return { status = { success = true }, stdout = WC_STDOUT }
		end
		return b
	end,
})

local fi = dofile("home/.config/yazi/plugins/file-info.yazi/main.lua")

local function spot_value(label)
	for _, row in ipairs(SPOTTED.rows) do
		if row[1] == label then
			return row[2]
		end
	end
	return nil
end

local function has_row(first)
	for _, row in ipairs(SPOTTED.rows) do
		if row[1] == first then
			return true
		end
	end
	return false
end

WC_STDOUT = "      42     210     900 /tmp/notes.txt\n"
fi:spot({
	file = { url = "/tmp/notes.txt", cha = { btime = 1000000000, mtime = 1600000000, len = 1048576 } },
	mime = "text/plain",
})
assert(
	vim.deep_equal(WC_ARGV, { "wc", "-lwc", "--", "/tmp/notes.txt" }),
	"wc invoked with -lwc and the hovered url"
)
assert(has_row("Base") and has_row("Counts") and has_row("Plugins"), "renders base, counts and plugins sections")
assert(spot_value("  Lines:") == "42", "renders line count")
assert(spot_value("  Words:") == "210", "renders word count")
assert(spot_value("  Bytes:") == "900", "renders byte count")
assert(spot_value("  Created:") == os.date("%Y-%m-%d %H:%M:%S", 1000000000), "keeps base created row")
assert(spot_value("  Modified:") == os.date("%Y-%m-%d %H:%M:%S", 1600000000), "keeps base modified row")
assert(spot_value("  Size:") == "1.0 MiB", "renders human-readable size")
assert(spot_value("  Mimetype:") == "text/plain", "keeps base mimetype row")
assert(not has_row("  Realpath:"), "no realpath row for a regular file")
assert(spot_value("  Spotter:") == "-", "keeps plugins section with no rules matched")
assert(SPOTTED.job.mime == "text/plain", "spot receives the job")

WC_FAIL = true
fi:spot({
	file = { url = "/tmp/gone.txt", cha = {} },
	mime = "text/plain",
})
assert(spot_value("  Error:") ~= nil, "wc failure renders error row")
assert(spot_value("  Mimetype:") == "text/plain", "base section survives wc failure")

fi:spot({
	file = {
		url = "/Users/riosky/.zshrc",
		link_to = "/Users/riosky/dotfiles/home/.zshrc",
		cha = { is_link = true },
	},
	mime = "text/plain",
})
assert(
	spot_value("  Realpath:") == "/Users/riosky/dotfiles/home/.zshrc",
	"absolute link target shown as realpath"
)

-- symlink realpath rows: label row plus ""-labeled continuation rows when the
-- target exceeds the 46-cell value column (ui.Table cells cannot wrap)

local function realpath_rows()
	local out = {}
	for _, row in ipairs(SPOTTED.rows) do
		if row[1] == "  Realpath:" or row[1] == "" then
			out[#out + 1] = row
		end
	end
	return out
end

fi:spot({
	file = {
		url = "/Users/riosky/.config/yazi/yazi.toml",
		link_to = "../../dotfiles/home/.config/yazi/yazi.toml",
		cha = { is_link = true },
	},
	mime = "application/json",
})
assert(
	table.concat(vim.tbl_map(function(r)
		return r[2]
	end, realpath_rows())) == "/Users/riosky/dotfiles/home/.config/yazi/yazi.toml",
	"relative target joined with parent dir and normalized (wrapped rows reassemble)"
)

fi:spot({
	file = {
		url = "/Users/riosky/broken-link",
		link_to = "/gone/target",
		cha = { is_link = true, is_orphan = true },
	},
	mime = "text/plain",
})
assert(
	spot_value("  Realpath:") == "/gone/target (broken)",
	"orphan symlink appends (broken) marker"
)

-- long symlink realpaths wrap into continuation rows (value column = 44 cells:
-- 60 table width - 2 border padding - 14 label column; ui.Table cannot wrap)

fi:spot({
	file = {
		url = "/Users/riosky/lnk",
		link_to = "/very-long-path/segment-two/segment-three/final-part",
		cha = { is_link = true },
	},
	mime = "text/plain",
})
local wrapped = realpath_rows()
assert(#wrapped == 2, "long realpath splits into label + continuation rows")
assert(
	wrapped[1][1] == "  Realpath:" and wrapped[1][2] == "/very-long-path/segment-two",
	"first row keeps the label; break leaves a tail of at least half the column"
)
assert(
	wrapped[2][1] == "" and wrapped[2][2] == "/segment-three/final-part",
	"continuation starts with / and keeps directory context"
)

-- regression: trailing "/" must not be clipped at the right edge (the value
-- column is 44 cells, not 46) and the tail keeps its "skills/" context
fi:spot({
	file = {
		url = "/Users/riosky/lnk-skills",
		link_to = "/Users/riosky/.agents/skills/ask-matt/SKILL.md",
		cha = { is_link = true },
	},
	mime = "text/plain",
})
wrapped = realpath_rows()
assert(#wrapped == 2, "skills path wraps into two rows")
assert(
	wrapped[1][2] == "/Users/riosky/.agents",
	"no dangling (or clipped) skills/ at the right edge"
)
assert(wrapped[2][2] == "/skills/ask-matt/SKILL.md", "continuation keeps the skills/ directory context")

-- wide chars count as 2 cells: 1 ascii slash + 30 CJK chars = 61 cells -> 43 + 18
fi:spot({
	file = {
		url = "/Users/riosky/lnk-cjk",
		link_to = "/" .. string.rep("宽", 30),
		cha = { is_link = true },
	},
	mime = "text/plain",
})
wrapped = realpath_rows()
assert(#wrapped == 2, "CJK realpath wraps by display width")
assert(
	wrapped[1][2] == "/" .. string.rep("宽", 21) and wrapped[2][2] == string.rep("宽", 9),
	"wide codepoints split at character boundaries, not bytes or naive char counts"
)

fi:spot({
	file = {
		url = "/Users/riosky/broken-long",
		link_to = "/very-long-path/segment-two/segment-three/final-part",
		cha = { is_link = true, is_orphan = true },
	},
	mime = "text/plain",
})
wrapped = realpath_rows()
assert(
	#wrapped == 2 and wrapped[2][2] == "/segment-three/final-part (broken)",
	"broken marker appended before wrapping lands on the last chunk"
)

WC_FAIL, WC_ARGV = nil, nil
fi:spot({
	file = { url = "/Users/riosky/Pics/logo.png", cha = { is_dir = true, len = 4096 } },
	mime = "image/png",
})
assert(WC_ARGV == nil, "wc not invoked for non-text mime")
assert(not has_row("Counts"), "no counts section for non-text mime")
assert(not has_row("  Size:"), "no size row for directories")
assert(spot_value("  Mimetype:") == "image/png", "non-text files still render base and plugins sections")

ya.sync = function(fn) return fn end
ya.clamp = function(lo, x, hi) return math.max(lo, math.min(x, hi)) end
local mermaid = dofile("home/.config/yazi/plugins/mermaid.yazi/main.lua")
local state = { path = "/tmp/a & b.mmd", x = 0, limit = 17 }
cx = { active = { current = { hovered = { path = state.path, url = state.path } } } }
local updates = 0
ya.emit = function(action, args)
	assert(action == "peek" and args.force and args.only_if == state.path)
	assert(args[1] == nil, "preserve vertical position")
	updates = updates + 1
end
local function pan(step) mermaid.entry(state, { args = { tostring(step) } }) end
pan(-12)
pan(12)
pan(12)
pan(12)
assert(state.x == 17 and updates == 2, "stop at the last column without redundant redraws")
pan(-12)
assert(state.x == 5 and updates == 3, "pan back from the right edge")
cx.active.current.hovered.path = "/tmp/other.md"
pan(-12)
assert(updates == 3, "ignore other previews")
