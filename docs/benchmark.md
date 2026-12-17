# Benchmark

Time from the Tab key press until the window server reports the switcher's panel on screen. Real key events, 30 presses each, 8 open windows, MacBook Pro with M2 Pro and macOS 27.3, 17 December 2026. Both switchers were measured one after the other by the same stopwatch, with the other one closed.

| | NimbleTab 0.1.0 | AltTab 11.12.0, as installed | AltTab 11.12.0, display delay 0 |
|---|---|---|---|
| Median | 30.4 ms | 125.3 ms | 24.3 ms |
| Best | 14.3 ms | 118.1 ms | 19.2 ms |
| 90th percentile | 49.8 ms | 137.0 ms | 39.2 ms |
| Worst | 94.0 ms | 582.3 ms | 129.1 ms |
| Memory footprint afterwards | 80 MB | 163 MB | 162 MB |
| CPU time used in 20 idle seconds | 0.00 s | 0.01 s | 0.05 s |

## What this does and does not show

- **AltTab is not slow.** It waits 100 ms before it shows its panel, on purpose, so that a quick tap does not flash it. With that delay set to 0 it is as fast as NimbleTab; the difference between 24 and 30 ms is less than the spread of either.
- The difference you notice is the default. NimbleTab shows the panel at once.
- One Mac, one set of windows, one run. Yours will differ, and first presses after launch are slower in both.

## Measure it yourself

The stopwatch sends no input and needs no permission. You press the keys, it watches the screen.

```bash
swiftc -O bench/latency.swift -o /tmp/latency && /tmp/latency
```

Memory: `footprint -p $(pgrep -x NimbleTab)`. AltTab without its delay: `open /Applications/AltTab.app --args -windowDisplayDelay 0`.
