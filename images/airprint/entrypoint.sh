#!/bin/bash
# dbus + avahi for mDNS, then the printer. If any of them exits, the container
# exits and kubernetes restarts it.
set -euo pipefail

: "${PRINTER_NAME:=Paperless}"
# one printer per paperless account: each needs its own mDNS host name
: "${AVAHI_HOSTNAME:=paperless-printer}"
sed -i "s/^host-name=.*/host-name=${AVAHI_HOSTNAME}/" /etc/avahi/avahi-daemon.conf

mkdir -p /run/dbus /run/avahi-daemon /var/spool/ippeveprinter /var/lib/ippeveprinter
rm -f /run/dbus/pid /run/avahi-daemon/pid

dbus-daemon --system --nofork --nopidfile &
while [ ! -S /run/dbus/system_bus_socket ]; do sleep 0.2; done

avahi-daemon --no-chroot --no-rlimits &
sleep 1

# No -n: ippeveprinter takes avahi's host name ($AVAHI_HOSTNAME.local) for its
# URIs and listens on every address.
# AirPrint: _universal subtype, URF + PDF + JPEG; iOS and macOS send PDF when
# it is offered, URF raster is converted by paperless-upload
ippeveprinter \
  -p 631 \
  -r _print,_universal \
  -f application/pdf,image/jpeg,image/urf \
  -s 20,20 \
  -2 \
  -M Paperless \
  -m paperless-ngx \
  -l "${PRINTER_LOCATION:-paperless-ngx}" \
  -K /var/lib/ippeveprinter \
  -d /var/spool/ippeveprinter \
  -c /usr/local/bin/paperless-upload \
  "$PRINTER_NAME" &

# first child to exit takes the container down
wait -n
exit 1
