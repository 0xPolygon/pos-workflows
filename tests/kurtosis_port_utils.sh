#!/bin/bash

# `kurtosis port print` takes about a second, and the suites resolve a service
# URL on every RPC call. Resolved URLs are cached in files rather than shell
# variables because the helpers run in command substitutions and background
# subshells, which cannot write back to the caller.
PORT_URL_CACHE_DIR=${PORT_URL_CACHE_DIR:-$(mktemp -d)}
export PORT_URL_CACHE_DIR

# Prints the URL of a service's port, or nothing when it can't be resolved.
get_port_url() {
  local service_name=$1 port_id=$2
  local cache_file="$PORT_URL_CACHE_DIR/$service_name.$port_id"
  if [ -s "$cache_file" ]; then
    cat "$cache_file"
    return
  fi

  local url
  url=$(kurtosis port print "$ENCLAVE_NAME" "$service_name" "$port_id" 2> /dev/null) || url=""
  if [ -n "$url" ]; then
    echo "$url" > "$cache_file"
  fi
  echo "$url"
}

# Call after stopping or starting a service: it can come back on different
# host ports.
forget_port_urls() {
  rm -f "$PORT_URL_CACHE_DIR/$1".*
}
