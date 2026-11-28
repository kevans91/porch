--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local porch = require('porch')

-- proxy() only does anything to its input if it's a tty, so the real test runs
-- as a separate process on a tty of its own.
local helper = assert(porch.spawn(arg[-1], "proxy_restore.lua"))
helper.timeout = 5

-- Keep whatever the helper said if a match fails, since that'll say why.
local seen
helper.ctx.fail_handler = function(contents)
	seen = contents
end

local function expect(pattern)
	if not helper:match(pattern) then
		error(string.format("expected %q from the helper, got: %s",
		    pattern, tostring(seen)))
	end
end

expect("ready")
assert(helper:write("x\r"))
expect("waiting")
-- A newline, rather than a CR, so that the helper's read finishes even if the
-- tty was left without ICANON or ICRNL.
assert(helper:write("y\n"))
expect("PASS")
assert(helper:close())
