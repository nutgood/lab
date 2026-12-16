# A virtual AirPrint printer that files every job in paperless-ngx.
# ippeveprinter (CUPS' IPP Everywhere printer) takes the jobs and avahi
# advertises it over mDNS; paperless-upload sends each document to paperless'
# API. Deployed by kubernetes/apps/mcnug/airprint.
FROM debian:trixie-slim

RUN apt-get update \
 && apt-get install --yes --no-install-recommends \
      avahi-daemon \
      ca-certificates \
      cups-filters-core-drivers \
      cups-ipp-utils \
      curl \
      dbus-daemon \
      tini \
 && rm -rf /var/lib/apt/lists/*

COPY avahi-daemon.conf /etc/avahi/avahi-daemon.conf
COPY entrypoint.sh /usr/local/bin/entrypoint
COPY paperless-upload.sh /usr/local/bin/paperless-upload

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint"]
