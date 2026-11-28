--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

-- Run on a tty of its own by test_proxy_restore.lua: proxy() with an inputfn
-- that raises an error, then report whether the error made it out to us and
-- whether our tty was put back the way that we found it.

require('./libtest')
local porch = require('porch')

local function stty()
	local f = assert(io.popen("stty -g"))
	local settings = f:read("a")

	f:close()
	return settings
end

local before = stty()
local cat = assert(porch.spawn("cat"))

print("ready")
local ok, err = pcall(cat.proxy, cat, io.stdin, function()
end, function(str)
	if str then
		error("inputfn failure")
	end
end)

-- Some systems (e.g., macOS) set PENDIN when ICANON is turned back on, and it
-- stays set until the next read retypes any pending input.  Do a read before we
-- compare so that it doesn't show up as a difference.
print("waiting")
io.read("l")

if ok then
	print("FAIL: proxy() returned normally")
elseif not tostring(err):match("inputfn failure") then
	print("FAIL: unexpected error: " .. tostring(err))
elseif stty() ~= before then
	print("FAIL: tty was not restored")
else
	print("PASS")
end

assert(cat:close())
