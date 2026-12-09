-- Suncomm O2 Pro: System > Firmware switch ("Start OpenWrt now") (the owner 2026-12-05). Behind the normal Suncomm LuCI login (admin tree, stok token).
module("luci.controller.suncomm_switch", package.seeall)

function index()
	entry({"admin", "system", "suncomm_switch"}, call("action_switch"), _("Firmware switch"), 91)
end

local function fork_exec(command)   -- same helper as Suncomm's own system.lua (detached, survives the page)
	local nixio = require "nixio"
	local pid = nixio.fork()
	if pid > 0 then return
	elseif pid == 0 then
		nixio.chdir("/")
		local null = nixio.open("/dev/null", "w+")
		if null then
			nixio.dup(null, nixio.stderr); nixio.dup(null, nixio.stdout); nixio.dup(null, nixio.stdin)
			if null:fileno() > 2 then null:close() end
		end
		nixio.exec("/bin/sh", "-c", command)
	end
end

function action_switch()
	local http = require "luci.http"
	local result, done
	if http.formvalue("go") == "1" and http.getenv("REQUEST_METHOD") == "POST" then
		result = luci.sys.exec("/usr/sbin/suncomm-start-openwrt go 2>&1")
		done = result:match("^OK") ~= nil
		if done then fork_exec("sleep 5; reboot") end
	end
	local status = luci.sys.exec("/usr/sbin/suncomm-start-openwrt check 2>&1")
	luci.template.render("suncomm_switch", { status = status, result = result, done = done })
end
