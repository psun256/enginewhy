#!/bin/sh
# Reports this container's CPU use to the load balancer's health check listener once per second.
# CPU comes from the container's own cgroup, as a % of its CPU limit, so each server reports
# its own load rather than the host's. 
# mem, net and io are sent as 0.
#
# Usage: report.sh <healthcheck host:port>

LB="$1"

read quota period < /sys/fs/cgroup/cpu.max
if [ "$quota" = "max" ]; then
    cpus=$(nproc)
else
    cpus=$(awk -v q="$quota" -v p="$period" 'BEGIN { print q / p }')
fi

usage_usec() { awk '/^usage_usec/ { print $2 }' /sys/fs/cgroup/cpu.stat; }
uptime_usec() { awk '{ printf "%.0f", $1 * 1000000 }' /proc/uptime; }

# The outer loop reconnects whenever the connection to the load balancer closes.
while true; do
    prev_cpu=$(usage_usec)
    prev_t=$(uptime_usec)
    while true; do
        sleep 1
        cpu_now=$(usage_usec)
        t_now=$(uptime_usec)
        cpu=$(awk -v u=$((cpu_now - prev_cpu)) -v t=$((t_now - prev_t)) -v c="$cpus" \
            'BEGIN { p = (t > 0) ? u / (t * c) * 100 : 0; if (p > 100) p = 100; printf "%.1f", p }')
        prev_cpu=$cpu_now
        prev_t=$t_now
        echo "{\"cpu\":$cpu,\"mem\":0,\"net\":0,\"io\":0}"
    done | nc "${LB%:*}" "${LB#*:}"
    sleep 1
done
