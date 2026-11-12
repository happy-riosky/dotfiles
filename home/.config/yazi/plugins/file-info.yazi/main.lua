--- @since 26.9.1

local M = {}

-- Spot table geometry, kept in sync with the ui.Pos/widths in M:spot below.
-- ya.spot_table wraps the table area in a bordered box with Padding::uniform(1)
-- (yazi-plugin/src/utils/spot.rs), so the inner table is TABLE_W - 2*AREA_PAD
-- wide and the value column is whatever remains after the Length(14) labels.
local TABLE_W, LABEL_W, AREA_PAD = 60, 14, 1
local VALUE_W = TABLE_W - 2 * AREA_PAD - LABEL_W

-- Mimes that get a `wc -lwc` Counts section; mirrors the spotter rules this
-- plugin replaced when it generalized from line-count to catch-all.
local function is_textlike(mime)
	if mime:sub(1, 5) == "text/" then
		return true
	end
	return mime == "application/json"
		or mime == "application/ndjson"
		or mime == "application/javascript"
		or mime == "application/wine-extension-ini"
end

-- Lexically normalize an absolute path: collapse "//", "." and ".." segments.
local function normalize(path)
	local parts = {}
	for seg in path:gmatch("[^/]+") do
		if seg == ".." then
			if #parts > 0 and parts[#parts] ~= ".." then
				table.remove(parts)
			end
		elseif seg ~= "." then
			parts[#parts + 1] = seg
		end
	end
	return "/" .. table.concat(parts, "/")
end

-- Full absolute path of a symlink's target: relative targets resolve against
-- the symlink's parent directory (one level, like readlink, not realpath).
local function realpath(file)
	local raw = file.link_to and tostring(file.link_to) or nil
	if not raw then
		return nil
	end
	if raw:sub(1, 1) == "/" then
		return normalize(raw)
	end
	local dir = tostring(file.url):match("^(.*)/[^/]+$") or "/"
	return normalize(dir .. "/" .. raw)
end

-- Decode the UTF-8 codepoint at byte offset i; returns cp, byte length.
-- Stray continuation bytes decode as themselves with length 1.
local function next_cp(s, i)
	local b = s:byte(i)
	if b < 0x80 or b < 0xC0 then
		return b, 1
	elseif b < 0xE0 then
		return (b % 0x20) * 0x40 + s:byte(i + 1) % 0x40, 2
	elseif b < 0xF0 then
		return (b % 0x10) * 0x1000 + (s:byte(i + 1) % 0x40) * 0x40 + s:byte(i + 2) % 0x40, 3
	elseif b < 0xF8 then
		return (b % 0x8) * 0x40000 + (s:byte(i + 1) % 0x40) * 0x1000 + (s:byte(i + 2) % 0x40) * 0x40 + s:byte(i + 3) % 0x40, 4
	end
	return b, 1
end

-- Terminal cells a codepoint occupies: East-Asian wide ranges count as 2
-- (approximation of unicode-width, sufficient for paths).
local function cp_width(cp)
	if cp >= 0x1100
		and (cp <= 0x115F
			or cp >= 0x2E80 and cp <= 0xA4CF
			or cp >= 0xAC00 and cp <= 0xD7A3
			or cp >= 0xF900 and cp <= 0xFAFF
			or cp >= 0xFE30 and cp <= 0xFE4F
			or cp >= 0xFF00 and cp <= 0xFF60
			or cp >= 0xFFE0 and cp <= 0xFFE6)
	then
		return 2
	end
	return 1
end

local function dwidth(s)
	local w, i, n = 0, 1, #s
	while i <= n do
		local cp, len = next_cp(s, i)
		w, i = w + cp_width(cp), i + len
	end
	return w
end

-- Split s into chunks of at most `limit` display cells, breaking before a "/"
-- so continuation lines start with "/segment" and keep directory context: among
-- fitting boundaries the largest one leaving a tail of at least half the column
-- wins, which avoids orphaned bare filenames on the last line. A segment longer
-- than the whole column is hard-split, preferring "-", "." and "_" break points
-- inside it. ui.Table cells cannot wrap, so long values become continuation rows.
local function wrap_value(s, limit)
	if dwidth(s) <= limit then
		return { s }
	end
	local chunks = {}
	while true do
		local total = dwidth(s)
		if total <= limit then
			chunks[#chunks + 1] = s
			break
		end

		-- byte offsets of "/" boundaries whose prefix (excluding the slash) fits
		local bnds, acc, i, n = {}, 0, 1, #s
		while i <= n do
			local cp, len = next_cp(s, i)
			if acc + cp_width(cp) > limit then
				break
			end
			if cp == 0x2F and i > 1 and i < n then
				bnds[#bnds + 1] = { bytes = i - 1, width = acc }
			end
			acc, i = acc + cp_width(cp), i + len
		end

		local cut
		if #bnds > 0 then
			local pick = bnds[#bnds] -- greedy: largest fitting boundary
			for k = #bnds - 1, 1, -1 do
				if total - bnds[k].width >= math.floor(limit / 2) then
					pick = bnds[k]
					break
				end
			end
			cut = pick.bytes
			chunks[#chunks + 1] = s:sub(1, cut)
			s = s:sub(cut + 1)
		else
			-- first segment alone exceeds the column: hard-split it
			local fit, w, soft = 0, 0, 0
			i = 1
			while i <= n do
				local cp, len = next_cp(s, i)
				local cw = cp_width(cp)
				if w + cw > limit then
					break
				end
				w, fit = w + cw, i + len - 1
				if cp == 0x2D or cp == 0x2E or cp == 0x5F then
					soft = fit
				end
				i = i + len
			end
			local hard = soft * 2 >= fit and soft or fit
			if hard < 1 then -- limit smaller than one character; force progress
				hard = 1
			end
			chunks[#chunks + 1] = s:sub(1, hard)
			s = s:sub(hard + 1)
		end
	end
	return chunks
end

local function human_size(n)
	local units = { "B", "KiB", "MiB", "GiB", "TiB" }
	local v, i = n, 1
	while v >= 1024 and i < #units do
		v = v / 1024
		i = i + 1
	end
	if i == 1 then
		return string.format("%d %s", v, units[i])
	end
	return string.format("%.1f %s", v, units[i])
end

local function base_rows(job)
	local cha = job.file.cha or {}
	local rows = {
		ui.Row({ "Base" }):style(ui.Style():fg("green")),
		ui.Row { "  Created:", cha.btime and os.date("%Y-%m-%d %H:%M:%S", math.floor(cha.btime)) or "-" },
		ui.Row { "  Modified:", cha.mtime and os.date("%Y-%m-%d %H:%M:%S", math.floor(cha.mtime)) or "-" },
	}
	if not cha.is_dir and cha.len then
		rows[#rows + 1] = ui.Row { "  Size:", human_size(cha.len) }
	end
	rows[#rows + 1] = ui.Row { "  Mimetype:", job.mime }
	if job.file.link_to then
		local display = realpath(job.file)
		local orphan = job.file.cha and job.file.cha.is_orphan
		if orphan then
			display = display .. " (broken)"
		end
		local style = orphan and ui.Style():fg("red") or nil
		for i, chunk in ipairs(wrap_value(display, VALUE_W)) do
			local row = ui.Row { i == 1 and "  Realpath:" or "", chunk }
			rows[#rows + 1] = style and row:style(style) or row
		end
	end
	return rows
end

local function counts_rows(output, err)
	local lines, words, bytes
	if output and output.status.success then
		lines, words, bytes = output.stdout:match("^%s*(%d+)%s+(%d+)%s+(%d+)")
	end

	if lines then
		return {
			ui.Row({ "Counts" }):style(ui.Style():fg("green")),
			ui.Row { "  Lines:", lines },
			ui.Row { "  Words:", words },
			ui.Row { "  Bytes:", bytes },
		}
	end
	return {
		ui.Row({ "Counts" }):style(ui.Style():fg("green")),
		ui.Row { "  Error:", string.format("Failed to run `wc`: %s", err or "unexpected output") },
	}
end

local function plugin_rows(job)
	local ok, rows = pcall(function()
		local pair = { file = job.file, mime = job.mime }
		local spotter, previewer, fetchers, preloaders = nil, nil, {}, {}

		for _, v in pairs(rt.plugin.spotters:match(pair)) do
			spotter = v
			break
		end

		for _, v in pairs(rt.plugin.previewers:match(pair)) do
			previewer = v
			break
		end

		for _, v in pairs(rt.plugin.fetchers:match(pair)) do
			fetchers[#fetchers + 1] = v.name
		end
		fetchers = #fetchers ~= 0 and fetchers or { "-" }

		for _, v in pairs(rt.plugin.preloaders:match(pair)) do
			preloaders[#preloaders + 1] = v.name
		end
		preloaders = #preloaders ~= 0 and preloaders or { "-" }

		return {
			ui.Row({ "Plugins" }):style(ui.Style():fg("green")),
			ui.Row { "  Spotter:", spotter and spotter.name or "-" },
			ui.Row { "  Previewer:", previewer and previewer.name or "-" },
			ui.Row({ "  Fetchers:", fetchers }):height(#fetchers),
			ui.Row({ "  Preloaders:", preloaders }):height(#preloaders),
		}
	end)
	return ok and rows or {}
end

function M:spot(job)
	local sections = { base_rows(job), plugin_rows(job) }
	if is_textlike(job.mime) then
		local output, err = Command("wc"):arg({ "-lwc", "--", tostring(job.file.url) }):output()
		table.insert(sections, 2, counts_rows(output, err))
	end

	local rows = {}
	for _, section in ipairs(sections) do
		for _, row in ipairs(section) do
			rows[#rows + 1] = row
		end
		rows[#rows + 1] = ui.Row {}
	end
	rows[#rows] = nil

	ya.spot_table(
		job,
		ui.Table(rows)
			:area(ui.Pos { "center", w = TABLE_W, h = 20 })
			:row(1)
			:col(1)
			:col_style(th.spot.tbl_col)
			:cell_style(th.spot.tbl_cell)
			:widths { ui.Constraint.Length(LABEL_W), ui.Constraint.Fill(1) }
	)
end

return M
