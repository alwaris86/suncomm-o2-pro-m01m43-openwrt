mkdir -p /var/lock /var/run/ubus /var/cache/apk /etc/suncomm /rom/etc/apk /tmp/sessions; cp /etc/apk/world /rom/etc/apk/world
cp -r /new/usr /new/www /; chmod 755 /usr/sbin/suncomm-appstore; suncomm-appstore apply
echo 'root::0:0:99999:7:::' > /etc/shadow; rm -f /etc/config/uhttpd
ubusd & sleep 1; rpcd -s /var/run/ubus/ubus.sock -t 30 & sleep 5
exec uhttpd -f -h /www -p 0.0.0.0:80 -x /cgi-bin -u /ubus -t 60 -T 30
