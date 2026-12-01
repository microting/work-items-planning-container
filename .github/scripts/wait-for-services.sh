#!/usr/bin/env bash
# Waits until the CI MariaDB container (mariadbtest) accepts TCP connections and,
# when it is running, until RabbitMQ (some-rabbit) listens on AMQP. Replaces fixed sleeps.
# TCP on purpose: the image's init phase runs a temporary server with
# --skip-networking, so a socket ping can succeed before the real server is up.
set -euo pipefail

deadline=$((SECONDS + 120))

wait_for() {
  local name=$1; shift
  until "$@" >/dev/null 2>&1; do
    if ((SECONDS >= deadline)); then
      echo "::error::$name not ready in time"
      docker logs "$name" 2>&1 | tail -50
      exit 1
    fi
    sleep 1
  done
  echo "$name ready after ${SECONDS}s"
}

wait_for mariadbtest docker exec mariadbtest mariadb-admin ping -h 127.0.0.1 --protocol=tcp -uroot -psecretpassword --silent

if docker container inspect some-rabbit >/dev/null 2>&1; then
  # Plain TCP probe of the AMQP port. Never run rabbitmq-diagnostics here: run as root
  # before the broker has created its .erlang.cookie, it creates one root-owned and the
  # broker then crashes with eacces.
  wait_for some-rabbit docker exec some-rabbit bash -c 'exec 3<>/dev/tcp/127.0.0.1/5672'
fi
