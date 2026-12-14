mkdir -p /var/lock /var/run /var/cache/apk /etc/suncomm /rom/etc/apk; cp /etc/apk/world /rom/etc/apk/world
cp -r /new/usr /new/www /; chmod 755 /usr/sbin/suncomm-appstore
F=0; ck() { if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: got '$2' want '$3'"; F=$((F+1)); fi; }
S=suncomm-appstore; P=/usr/libexec/package-manager-call
pin() { grep -E "^$1([=<>~]|$)" /etc/apk/world; }
st() { $S status | sed -n "s/^$1: //p"; }
PR=$(pin procd); $S apply; PR=$(pin procd)
ck "apply locks all" "$(st 'locked system parts')" "333 of 333"; ck "daily off by default" "$(st 'OpenWrt daily store')" off
ck "hook installed" "$([ -x /etc/apk/commit_hooks.d/suncomm-appstore ] && echo y)" y
$S daily >/dev/null; ck "daily rc" $? 0; ck "daily on" "$(st 'OpenWrt daily store')" on
ck "nss feed stays off" "$(grep -c '^http.*/nss/' /etc/apk/repositories.d/distfeeds.list)" 0
ck "daily choice saved" "$([ -f /etc/suncomm/appstore.daily ] && echo y)" y
apk update >/tmp/u 2>&1; ck "update lists rc" $? 0; tail -1 /tmp/u
echo "newer system parts offered: $(apk list --upgradeable 2>/dev/null | wc -l)"
$P install procd; ck "lock repaired after install procd" "$(pin procd)" "$PR"
$P upgrade >/dev/null; ck "upgrade all replaces nothing" "$(st 'locked system parts')" "333 of 333"; ck "procd version" "$(pin procd)" "$PR"
$P install nano >/dev/null; ck "new app installs" "$(apk info -e nano)" nano; ck "new app not locked" "$(pin nano)" nano
ck "count ignores own apps" "$(st 'locked system parts')" "333 of 333"
$P install tcpdump >/dev/null
$S apply; ck "apply (update) keeps daily" "$(st 'OpenWrt daily store')" on
$S frozen >/dev/null; ck "frozen rc" $? 0; ck "daily off" "$(st 'OpenWrt daily store')" off; ck "app still there" "$(apk info -e nano)" nano
ck "app still unlocked" "$(pin nano)" nano
A=$(md5sum < /etc/apk/world); $S apply; $S daily >/dev/null; $S frozen >/dev/null; ck "world unchanged by switching" "$(md5sum < /etc/apk/world)" "$A"
$P remove nano >/dev/null; ck "app removed" "$(pin nano)" ""; ck "no temp files" "$(ls /tmp/appstore.* /etc/apk/world.new 2>/dev/null)" ""
echo "RESULT fails=$F"
exit $F
