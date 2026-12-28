# Use the specified base image
FROM ubuntu:24.04

# Installing dependencies
RUN apt-get update && apt-get install -y \
  coreutils           \
  curl                \
  createrepo-c        \
  cron                \
  debianutils         \
  wget                \
  rsync

# Adding Enableit repo and key
RUN wget https://repos.obmondo.com/packagesign/public/apt/pubkey.gpg -O /etc/apt/keyrings/obmondo_custom.asc
RUN echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/obmondo_custom.asc] https://repos.obmondo.com/packagesign/public/apt noble main" | tee -a /etc/apt/sources.list.d/obmondo_custom.list

# Installing obmondo-scripts-common and obmondo-repository-mirror
RUN apt-get update && apt-get install -y \
  obmondo-scripts-common \
  obmondo-repository-mirror

# Fail the build if the installed snapshot_repo takes its source dir from $1
# instead of the REPOSRC env var. Images built with obmondo-repository-mirror
# 3.3.13 did; the cron job passes no argument, so REPOSRC fell back to
# /var/cache/packagesign, the snapshot path matched the live mirror path and
# the weekly run overwrote the live mirrors.
RUN grep -q 'REPOSRC="${REPOSRC:-' /usr/local/bin/snapshot_repo

# Fail the build if snapshot_repo lacks the guard that stops it when the
# snapshot path is the live repo (obmondo-repository-mirror 3.3.17 and later).
RUN grep -q 'assert_snapshot_path' /usr/local/bin/snapshot_repo

RUN touch /var/log/snapshot_repo.log

# The entrypoint installs the weekly job as root's crontab, with REPOSRC from
# the container's environment, then starts cron. Jobs that cron starts do not
# see the container's environment.
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
CMD ["/usr/local/bin/entrypoint.sh"]
