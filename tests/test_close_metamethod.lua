--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local core = require('porch.core')

-- The shell reports its pid before running cmd, so that we can check on the
-- process after it's been torn down.
local function spawn(cmd)
	local proc = assert(core.spawn("sh", "-c", "echo $$; " .. cmd))
	local output = ""

	assert(proc:release())
	assert(proc:read(function(data)
		output = output .. (data or "")
		return data == nil or output:match("%d+%s") ~= nil
	end, 3))

	return proc, assert(tonumber(output:match("(%d+)%s")))
end

local function alive(pid)
	return os.execute("kill -0 " .. pid .. " 2>/dev/null") == true
end

-- __close is passed the error object, if any, as its second argument.  That
-- must not be mistaken for the drain callback that close() takes, and the
-- process should be torn down regardless.
local proc, pid = spawn("exec cat")
local mt = getmetatable(proc)

mt.__close(proc, "error object")
assert(not alive(pid), "__close did not kill the process")

-- Closing again, e.g., from __gc, should be harmless.
mt.__gc(proc)

-- A process may be collected while close() is waiting on another to exit after
-- SIGTERM, with an alarm set in case it never does.  The collected process must
-- not cancel that alarm, or we'd wait forever on one that ignores SIGTERM.
local stubborn, stubborn_pid = spawn("trap '' TERM; exec cat")
local victim_pid
proc, victim_pid = spawn("exec cat")

local ok, err = stubborn:close(function()
	proc = nil
	collectgarbage()
	collectgarbage()
end)

assert(not ok and err:match("could not kill"),
    "close() should have resorted to SIGKILL: " .. tostring(err))
assert(proc == nil and not alive(victim_pid),
    "the collected process was not killed")
assert(not alive(stubborn_pid), "the closed process was not killed")
