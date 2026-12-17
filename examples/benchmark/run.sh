#!/bin/sh
# Starts the benchmark setup and runs the same load against each strategy.
# Usage: ./run.sh [requests] [concurrency]
set -e
cd "$(dirname "$0")"

N=${1:-2000}
C=${2:-20}

docker compose up -d --build --wait
sleep 5  # let the servers send a few load reports

handled() { docker exec "bench-$1" curl -s localhost:8080/stats; }

bench() {
    name=$1
    port=$2
    slow0=$(handled slow)
    fast0=$(handled fast)
    out=$(docker exec bench-client ab -q -n "$N" -c "$C" "http://10.10.0.10:$port/")
    slow=$(( $(handled slow) - slow0 ))
    fast=$(( $(handled fast) - fast0 ))

    rps=$(echo "$out" | awk '/^Requests per second/ { print $4 }')
    mean=$(echo "$out" | awk '/^Time per request:.*\(mean\)$/ { print $4 }')
    p50=$(echo "$out" | awk '$1 == "50%" { print $2 }')
    p90=$(echo "$out" | awk '$1 == "90%" { print $2 }')
    p99=$(echo "$out" | awk '$1 == "99%" { print $2 }')
    failed=$(echo "$out" | awk '/^Failed requests/ { print $3 }')

    printf "%-11s %8s %9s %6s %6s %6s %7s %6s %6s\n" \
        "$name" "$rps" "$mean" "$p50" "$p90" "$p99" "$failed" "$slow" "$fast"
    sleep 5  # let CPU use settle before the next run
}

echo "$N requests, $C at a time. Latencies in ms. slow/fast = requests each server handled."
printf "%-11s %8s %9s %6s %6s %6s %7s %6s %6s\n" \
    "strategy" "req/s" "mean" "p50" "p90" "p99" "failed" "slow" "fast"
bench RoundRobin 8001
bench Adaptive 8002
