--- @since 26.9.1

local M = {}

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
		if job.file.cha and job.file.cha.is_orphan then
			display = display .. " (broken)"
		end
		local row = ui.Row { "  Realpath:", display }
		if job.file.cha and job.file.cha.is_orphan then
			row = row:style(ui.Style():fg("red"))
		end
		rows[#rows + 1] = row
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
			:area(ui.Pos { "center", w = 60, h = 20 })
			:row(1)
			:col(1)
			:col_style(th.spot.tbl_col)
			:cell_style(th.spot.tbl_cell)
			:widths { ui.Constraint.Length(14), ui.Constraint.Fill(1) }
	)
end

return M
