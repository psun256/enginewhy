# nginy: Benchmark RoundRobin vs Adaptive strategy

## Setup

| Container      | IP                       | Role                                                       |
|----------------|--------------------------|------------------------------------------------------------|
| `bench-lb`     | `10.10.1.10`, `10.10.0.10` | Load balancer, built from this repository               |
| `bench-slow`   | `10.10.1.11`             | Backend limited to 0.5 CPU                                 |
| `bench-fast`   | `10.10.1.12`             | Backend limited to 1 CPU                                   |
| `bench-client` | `10.10.0.11`             | Runs `ab` (ApacheBench)                                    |

- `server.py`: each request does a fixed amount of CPU work, so the fast server can handle about
  twice as many requests per second as the slow one.
- `report.sh`: sends its CPU use to the load balancer every second.
- `config.yaml`: Adaptive only looks at CPU usage (`coefficients: [1.0, 0.0, 0.0, 0.0]`).

## Run

```sh
# ./run.sh [requests] [concurrency]
./run.sh              # by default, 2000 requests, 20 at a time
./run.sh 5000 50      # try other settings
docker compose down   # stop everything when you're done
```

## Example results


```
2000 requests, 20 at a time. Latencies in ms. slow/fast = requests each server handled.


Run 1:
strategy       req/s      mean    p50    p90    p99  failed   slow   fast
RoundRobin     53.99   370.473    129   1279   3379       0   1000   1000
Adaptive       67.62   295.785    132   1064   1142       0    727   1273

=======================================================================================

Run 2:
strategy       req/s      mean    p50    p90    p99  failed   slow   fast
RoundRobin     51.77   386.337    120   1336   3464       0   1000   1000
Adaptive       61.05   327.576    132   1081   1283       0    628   1372

=======================================================================================

Run 3:
strategy       req/s      mean    p50    p90    p99  failed   slow   fast
RoundRobin     46.96   425.929    129   1335   3998       0   1000   1000
Adaptive       58.79   340.193    159   1075   1306       0    664   1336
```

```
5000 requests, 50 at a time. Latencies in ms. slow/fast = requests each server handled.

Run 1:
strategy       req/s      mean    p50    p90    p99  failed   slow   fast
RoundRobin     38.89  1285.822    202   2563  11601       0   2500   2500
Adaptive       75.64   660.992    259   1438   2915       0   1648   3352

=======================================================================================

Run 2:
strategy       req/s      mean    p50    p90    p99  failed   slow   fast
RoundRobin     38.62  1294.557    201   2587  11541       2   2498   2500
Adaptive       75.58   661.555    231   1365   3249       0   1669   3331

=======================================================================================

Run 3:
strategy       req/s      mean    p50    p90    p99  failed   slow   fast
RoundRobin     39.58  1263.253    184   2494  11207       7   2493   2500
Adaptive       66.51   751.733    302   1688   3420       0   1621   3379
```


- RoundRobin splits requests evenly, so the slow server builds a queue and p99 latency is high.
- Adaptive sends more requests to the fast server, close to the 1:2 split that matches their
  capacity.
- RoundRobin has a lower p50 than Adaptive in every run. Half of RoundRobin's requests go to the fast server, which has spare capacity, so they finish quickly and keep the median low. Adaptive keeps the fast server busier, so even a typical request waits behind a few others. Its load reports also arrive once per second, so it sends traffic in bursts to whichever server was less loaded at the last report.

- The other half of RoundRobin's requests queue on the slow server. That's why its p90 and p99 are much worse, and why its mean latency is higher even though its median is lower.

In comparison:

- For 5000 requests, 50 requests concurrency:
  - Adaptive handles about 1.7–1.9× the requests per second of RoundRobin.
  - Adaptive's mean latency is about half of RoundRobin's (661–752 ms vs 1263–1295 ms).
  - Adaptive's p99 is about 25–30% of RoundRobin's, because it sends fewer requests to the slow server, so a long queue doesn't build up there.

- For 2000 requests, 20 requests concurrency:
  - Same pattern as with 5000 requests, with a smaller gap: Adaptive handles about 1.2–1.25× the requests per second, its p99 is about 33–37% of RoundRobin's, and RoundRobin's p50 is still lower.

## Notes

- SourceIPHash isn't included: with a single client IP, it sends every request to one server.
- Adaptive picks the first server whose load is at or below the average. When both servers report the same load (both idle, or both at 100%), the first one wins. Backends are ordered by id, so here `fast` is first, which slightly favors Adaptive.
- Load reports arrive once per second by our configuration script (`report.sh`), so Adaptive reacts to load with up to about a second of delay.
