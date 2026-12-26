# 3-stage pipelined 8-bit MAC: RTL to GDSII on SKY130

| Metric (TT, 25 C, 1.8 V) | Result |
|---|---|
| Minimum clock period | 3.62 ns (target 4 ns) |
| Setup / hold slack | +0.38 / +0.13 ns |
| Power (default activity) | 1.47 mW |
| Die area | 100 x 100 um |
| KLayout DRC / LVS | 0 violations / match |

Limitation: 4 ns is NOT met at the slow corner (SS, 100 C, 1.60 V):
30 setup violations, worst slack -2.58 ns.
