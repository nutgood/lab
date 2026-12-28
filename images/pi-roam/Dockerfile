# Pi Roam (https://pi.dev/roam): leca's Pi, a server with a worker per session,
# run by kubernetes/apps/mcnug/pi-roam. Its agents work in this container as
# user pi (uid 1000, home on the pod's volume), hence the dev tools.
#
# The official installer unpacks the stable channel's latest build (Node,
# pi-env, Pi Roam; each piece checked against the manifest's sha256) into
# /opt/pi/install. It can only fetch the latest, so the image build fails once
# stable moves past PI_ROAM_BUILD; Renovate then bumps it here and in the
# deployment's image tag in one PR.
FROM debian:trixie-slim

RUN apt-get update \
 && apt-get install --yes --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      fd-find \
      file \
      git \
      jq \
      less \
      make \
      nodejs \
      npm \
      openssh-client \
      procps \
      python3 \
      ripgrep \
      tini \
      unzip \
      xz-utils \
 && rm -rf /var/lib/apt/lists/* \
 && ln -s /usr/bin/fdfind /usr/local/bin/fd

# Renovate bumps it with the deployment (renovate.json5, custom.pi-roam)
ARG PI_ROAM_BUILD=202612251826
# HOME and XDG_DATA_HOME only steer the installer: the install goes to
# $XDG_DATA_HOME/pi/install, its command link to $HOME/.local/bin (dropped).
RUN set -eu; \
    curl -fsSL https://pi.dev/roam/install.sh -o /tmp/install.sh; \
    HOME=/tmp/installer XDG_DATA_HOME=/opt sh /tmp/install.sh --yes --no-enroll --channel stable; \
    current=$(readlink /opt/pi/install/current); \
    if [ "$current" != "pi-roam/$PI_ROAM_BUILD" ]; then \
      echo "stable installed $current, not pi-roam/$PI_ROAM_BUILD: bump PI_ROAM_BUILD" >&2; exit 1; \
    fi; \
    ln -s /opt/pi/install/current/bin/pi-roam /usr/local/bin/pi-roam; \
    rm -rf /tmp/install.sh /tmp/installer; \
    pi-roam --version

RUN useradd --uid 1000 --user-group --create-home --home-dir /home/pi --shell /bin/bash pi
USER 1000:1000
WORKDIR /home/pi
ENV HOME=/home/pi

EXPOSE 8799
ENTRYPOINT ["/usr/bin/tini", "--", "pi-roam"]
CMD ["server"]
