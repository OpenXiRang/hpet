# hpet

Intel High Precision Event Timer (HPET) IP (`RegIf` APB4 slave).

## Features

- General Capabilities (`GCAP_ID_LO/HI`), General Config (`ENABLE_CNF`, `LEG_RT_CNF`), General Interrupt Status (`GINTR_STA` W1C).
- 64-bit `MAIN_CNT` free-running timer (`0x0F0`/`0x0F4`).
- Parameterized `timers` comparators (`2..4`) with one-shot and periodic auto-increment mode (`TYPE_CNF`, `INT_ENB_CNF`).
