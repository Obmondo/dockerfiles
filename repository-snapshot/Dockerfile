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

# Install the scheduled job as root's crontab only. It used to also be left in
# /etc/cron.d, where cron reads it too.
RUN echo "0 10 * * 0 /usr/local/bin/snapshot_repo >> /var/log/snapshot_repo.log 2>&1" | crontab - && \
    touch /var/log/snapshot_repo.log

# Start the cron service
CMD ["cron", "-f"]
