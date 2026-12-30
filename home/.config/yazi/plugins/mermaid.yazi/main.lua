--- @sync entry

local M = {}

local cached = ya.sync(function(st, key)
	if key == st.key then return st.diagram, st.x end
end)

local remember = ya.sync(function(st, key, path, diagram, limit)
	st.key, st.path, st.diagram, st.limit, st.x = key, path, diagram, limit, 0
end)

function M:entry(job)
	local file = cx.active.current.hovered
	if not file or tostring(file.path) ~= self.path then return end
	local x = ya.clamp(0, self.x + tonumber(job.args[1]), self.limit)
	if x == self.x then return end
	self.x = x
	ya.emit("peek", { force = true, only_if = file.url })
end

function M:peek(job)
	local path, cha, area = tostring(job.file.path), job.file.cha, job.area
	local theme = rt.term.light() and "light" or "dark"
	local key = table.concat({ path, tostring(cha.mtime), cha.len, area.w, theme }, "\0")
	local diagram, x = cached(key)
	if not diagram then
		local data = os.getenv("XDG_DATA_HOME") or os.getenv("HOME") .. "/.local/share"
		local out, err = Command("node")
			:arg { "--disable-warning=ExperimentalWarning", data .. "/yazi/merman/preview.mjs", tostring(area.w), theme, path }
			:stdout(Command.PIPED):stderr(Command.PIPED):output()
		if not out or not out.status.success then
			return ya.preview_widget(job, Err("Merman (bash scripts/setup-yazi-merman): %s", out and out.stderr or err))
		end
		diagram, x = out.stdout, 0
		local full = ui.Text.parse(diagram):area(ui.Rect { w = 65535, h = 65535 })
		remember(key, path, diagram, math.max(0, (full:max_width() or 0) - area.w))
	end
	local _, rows = diagram:gsub("\n", "")
	if job.skip > 0 and job.skip + area.h > rows then
		return ya.emit("peek", { math.max(0, rows - area.h), only_if = job.file.url, upper_bound = true })
	end
	ya.preview_widget(job, ui.Text.parse(diagram):area(area):scroll(x, job.skip))
end

function M:seek(job) require("code"):seek(job) end

return M
