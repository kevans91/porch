--
-- Copyright (c) 2024 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

local core = require("porch.core")
local direct = require("porch.direct")
local tty = core.tty

local generator = {}

local inbuf = ""
local outbuf = ""
local pending_echo = ""
local pending_size
local process
local exited = false
local scriptf
local signaled = false

local flush_size

-- Escape for double quotes and escape characters
local function escape_arg(str)
	local nstr = ""
	for i = 1, #str do
		local chr = str:sub(i, i)

		if chr == "\\" or chr == "\"" then
			nstr = nstr .. "\\"
		end

		nstr = nstr .. chr
	end

	return nstr
end

-- Escape for double quotes, escape characteres and pattern characters
local function escape_pattern(str)
	local nstr = ""
	for i = 1, #str do
		local chr = str:sub(i, i)

		if chr == "\\" or chr == "\"" then
			nstr = nstr .. "\\"
		elseif chr:match("[-^$()%%%.%[%]*+?]") then
			nstr = nstr .. "%"
		end

		nstr = nstr .. chr
	end

	return nstr
end

local function isprint(val)
	if val >= 0x20 then
		return true
	end

	-- Control characters that we consider printable
	return val == 0x09 or val == 0x0a or val == 0x0d
end

-- Strip any echo of our input from the front of str.  The echo may come from
-- the process' tty or from the other end of something like ssh(1), and we don't
-- want it in the generated script either way: porch(1) disables echo by
-- default, and a remote echo won't arrive until after the write that caused it,
-- so a match on it would never succeed.  If the output doesn't look like an
-- echo of what we wrote, then we assume that echo is disabled and stop looking.
local function strip_echo(str)
	local pos = 1
	local ended = false

	while #pending_echo > 0 and pos <= #str do
		local chr = pending_echo:sub(1, 1)
		local val = chr:byte(1)
		local echoed

		if chr == "\r" or chr == "\n" then
			echoed = str:match("^\r*\n", pos) or str:match("^\r+", pos)
			if echoed then
				ended = true
			end
		elseif isprint(val) then
			if str:sub(pos, pos) == chr then
				echoed = chr
			end
		else
			-- ECHOCTL renders these as ^X, and VEOF is followed by
			-- backspaces to erase it.
			local ctl = string.char(0x40 + val):gsub("%p", "%%%0")

			echoed = str:match("^%^" .. ctl .. "\b*", pos)
			if not echoed and str:sub(pos, pos) == chr then
				echoed = chr
			end
		end

		if not echoed then
			pending_echo = ""
			break
		end

		pos = pos + #echoed
		pending_echo = pending_echo:sub(2)
	end

	-- The echo of a line ending still ends whatever the process sent before
	-- it, so leave one behind to keep that from running into what follows.
	if ended then
		return "\n" .. str:sub(pos)
	end

	return str:sub(pos)
end

local function output(str)
	if not str then
		-- EOF
		exited = true
		return
	end

	flush_size()
	io.stdout:write(str)
	outbuf = outbuf .. strip_echo(str)
end

local function dump_matches()
	local outlines = {}
	for line in outbuf:gmatch("[^\r\n]+") do
		outlines[#outlines + 1] = line
	end

	local line_count = #outlines
	outbuf = ""
	if line_count > 0 then
		-- We'll output up to 3 lines of context before, just in
		-- case the user actually wanted to swap something out.
		local max_context = 3
		local context = math.min(max_context, line_count - 1)

		if context > 0 then
			scriptf:write("--[[ CONTEXT\n")

			local lower = line_count - context
			for i = lower, line_count - 1 do
				local line = outlines[i]

				scriptf:write("match \"")
				scriptf:write(escape_pattern(line))
				scriptf:write("\"\n")
			end
			scriptf:write("]]\n")
		end

		scriptf:write("match \"")
		scriptf:write(escape_pattern(outlines[line_count]))
		scriptf:write("\"\n")
	end
end

local function write_size(width, height)
	-- size() is processed immediately, so it needs to be queued up to
	-- happen at the right point.
	scriptf:write("enqueue(function()\n")
	scriptf:write("\tsize(" .. width .. ", " .. height .. ")\n")
	scriptf:write("end)\n\n")
end

-- Record a resize that happened since we last recorded anything, before
-- anything that it might have caused.  Consecutive resizes without anything in
-- between are coalesced, since we only care about where it ended up.
function flush_size()
	if not pending_size then
		return
	end

	dump_matches()
	write_size(pending_size.width, pending_size.height)
	pending_size = nil
end

local function input_line(write_line, terminate)
	scriptf:write("write \"")
	scriptf:write(escape_arg(write_line:match("[^\r\n]*")))
	if terminate then
		scriptf:write("\\r")
	end
	scriptf:write("\"\n\n")
end

-- Record what the process has sent so far before the first of a new line of
-- input goes out to it.  Anything after that may be a response to what's being
-- typed (an echo, a line editor completing a word or redrawing typeahead), so
-- it has to come after the write() in the script, or the script would wait on
-- output that it hasn't provoked yet.
local function start_line()
	flush_size()
	dump_matches()
end

local function input(str)
	local control = false

	if str then
		for i = 1, #str do
			local chr = str:sub(i, i)
			local val = chr:byte(1)

			if #inbuf == 0 then
				start_line()
			end

			if chr == "^" or chr == "\\" then
				-- write() would interpret these when the script is
				-- replayed, so they need to be escaped.
				inbuf = inbuf .. "\\" .. chr
			elseif isprint(val) then
				inbuf = inbuf .. chr
			else
				inbuf = inbuf .. "^" .. string.char(0x40 + val)
				control = true
			end
		end
	end

	while inbuf:match("[\r\n]") do
		-- Chop off the next line; it may be empty if the user just hit
		-- enter.
		local write_line = inbuf:match("^[^\r\n]*\r\n") or
		    inbuf:match("^[^\r\n]*[\r\n]")
		inbuf = inbuf:sub(#write_line + 1)

		input_line(write_line, true)
	end

	-- A control character may get a response without the line being
	-- finished (e.g., ^C), so send whatever's left along now instead of
	-- waiting for the rest of it.  Anything that came in with it stays
	-- together so that, e.g., an escape sequence doesn't get split up.
	if control and #inbuf > 0 then
		input_line(inbuf, false)
		inbuf = ""
	end

	if not str then
		-- At EOF, dump anything remaining in the input buffer and
		-- bail out.
		if #inbuf > 0 then
			input_line(inbuf)
		end

		flush_size()

		-- If the process went away after a signal that we forwarded,
		-- then the script should expect it to go away, too.  We may
		-- also have stopped without it, e.g., on a second signal.
		if signaled and exited then
			scriptf:write("eof()\n")
		end
		return
	end

	-- Only expect an echo if the tty would echo it, or if it's in raw mode.
	-- In the latter case the process is likely doing its own line editing
	-- (e.g., a shell) or proxying to something that will (e.g., ssh(1)).
	-- -ECHO with ICANON is what we would see at a password prompt.
	local lflag = process.term:fetch("lflag")
	if lflag & tty.lflag.ECHO ~= 0 or lflag & tty.lflag.ICANON == 0 then
		pending_echo = pending_echo .. str
	else
		pending_echo = ""
	end

	assert(process:write(str))
end

-- A signal was forwarded to the process; record it so that the script ends the
-- same way that our session did.
local function signal(signo)
	local signame

	for name, num in pairs(core.signals) do
		if num == signo then
			signame = name
			break
		end
	end

	flush_size()

	-- Anything already typed went to the process before the signal did.
	if #inbuf > 0 then
		input_line(inbuf, false)
		inbuf = ""
	else
		dump_matches()
	end

	if signame then
		scriptf:write("signal(signals." .. signame .. ")\n\n")
	else
		scriptf:write("signal(" .. signo .. ")\n\n")
	end

	signaled = true
end

local function resize(width, height)
	-- Anything already typed went to the process before the resize did, and
	-- we won't record the rest of the line until it's done.
	if #inbuf > 0 then
		input_line(inbuf, false)
		inbuf = ""
	end

	pending_size = {
		width = width,
		height = height,
	}
end

-- XXX Remove?
-- We mostly care about config.command here, as we'll record it for spawn(),
-- execute it, then read the output until the user interjects.
function generator.generate_script(scriptfile, config)
	if not config or not config.command then
		error("No command specified")
	end

	process = direct.spawn(table.unpack(config.command))

	-- What the user types should reach the process exactly as it was typed.
	assert(process:raw(true))

	-- Unlike with porch(1), we don't want to disable ECHO by default.
	local term = process.term
	local mask = term:fetch("lflag")
	mask = mask | tty.lflag.ECHO
	assert(term:update({lflag = mask}))

	io.stdout:setvbuf("no")
	scriptf = assert(io.open(scriptfile, "w"))

	scriptf:write("-- Generated by porchgen(1)\n")
	scriptf:write("spawn(")

	local narg = 1
	for _, arg in pairs(config.command) do
		if narg > 1 then
			scriptf:write(", ")
		end

		scriptf:write("\"", escape_arg(arg), "\"")
		narg = narg + 1
	end

	scriptf:write(")\n\n")

	-- Start the process off with our window size before it's released, both
	-- now and when the script is replayed.
	local width, height = core.winsize(io.stdin)
	if width and (width ~= 0 or height ~= 0) then
		assert(process.term:size(width, height))
		write_size(width, height)
	end

	scriptf:write("release()\n\n")

	return process:proxy(io.stdin, output, input, nil, signal, resize)
end

return generator
