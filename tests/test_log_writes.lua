--
-- Copyright (c) 2026 Kyle Evans <kevans@FreeBSD.org>
--
-- SPDX-License-Identifier: BSD-2-Clause
--

require('./libtest')
local porch = require('porch')

local function logged(log_writes, writes)
	local cat = assert(porch.spawn("cat"))
	cat.timeout = 3

	local logf = assert(io.tmpfile())
	assert(cat:log(logf, log_writes))

	for _, write in ipairs(writes) do
		assert(cat:write(write[1], write[2]))
	end

	-- Make sure everything has made it through cat(1).
	assert(cat:write("sync\r"))
	assert(cat:match("sync"))

	logf:flush()
	logf:seek("set")
	local contents = logf:read("a")

	-- close() will also close the logfile.
	assert(cat:close())
	return contents
end

local function count(str, pattern)
	return select(2, str:gsub(pattern, ""))
end

-- Writes are logged by default, unless overridden per-write.
local contents = logged(nil, {
	{"public\r"},
	{"secret\r", {log = false}},
	{"hunter2\r", {log = "<redacted>\r"}},
})

-- Each of these show up once from the write and again in cat(1)'s output.
assert(count(contents, "public") == 2, "write was not logged")
assert(count(contents, "secret") == 1, "write with log = false was logged")
assert(count(contents, "<redacted>") == 1, "write replacement was not logged")
assert(count(contents, "hunter2") == 1, "write replacement did not replace")

-- With log_writes disabled, writes are only logged if requested.
contents = logged(false, {
	{"public\r"},
	{"secret\r", {log = true}},
	{"hunter2\r", {log = "<redacted>\r"}},
})

assert(count(contents, "public") == 1, "write was logged")
assert(count(contents, "secret") == 2, "write with log = true was not logged")
assert(count(contents, "<redacted>") == 1, "write replacement was not logged")
assert(count(contents, "hunter2") == 1, "write replacement did not replace")
