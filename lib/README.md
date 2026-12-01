# Libraries

The Ada libraries the firmware is built with, kept here so that our changes
to them are part of this repository. `alire.toml` pins each one to its folder
here, so Alire builds them from these sources and does not download them.

Each was copied from the upstream commit below. `patches/` holds our changes
to each one, as diffs against that commit.

| Folder | Upstream | Commit | Changed |
|---|---|---|---|
| `adl_middleware` | https://github.com/Fabien-Chouteau/adl-middleware | `fe2417e` | FAT file system, SD card start-up ([patch](patches/adl_middleware.patch)) |
| `enet` | https://github.com/stcarrez/ada-enet | `5441088` | DHCP ([patch](patches/enet.patch)) |
| `enet_stm32` | https://github.com/stcarrez/ada-enet (`drivers/enet_stm32`) | `ea31548` | STM32 Ethernet driver ([patch](patches/enet_stm32.patch)) |
| `hal` | https://github.com/Fabien-Chouteau/hal | `730aa93` | No |
| `stm32_gui` | https://github.com/GNAT-Academic-Program/stm32_gui | `e2e5c9d` | No |
| `stm32_hal` | https://github.com/GNAT-Academic-Program/stm32_hal | `9276ee8` | SD card and USART drivers, pins ([patch](patches/stm32_hal.patch)) |
| `stm32f746disco` | https://github.com/GNAT-Academic-Program/stm32f746disco | `8704ddc` | No |

The other libraries (`cortex_m`, `embedded_components`, `ethernet`) and the
`gnat_arm_elf` compiler are unchanged and still come from the Alire index.
