# Day-0 Log: tool installation and checks (I-2)

**Author:** <your name>  |  **Project:** I-2 (16550-compatible UART on an AMD FPGA)  |  **Licence:** CC BY 4.0
**Repository:** <paste your GitHub repository link>

## 1. Tool versions

| Tool | Command | Output |
|---|---|---|
| Windows | `winver` | <paste> |
| WSL (Ubuntu) | `wsl --version` in PowerShell | <paste> |
| Git | `git --version` | <paste> |
| Python | `python --version` | <paste> |
| pySerial | `pip show pyserial` | <paste> |
| Vivado | `version` in the Vivado Tcl Console | <paste> |
| Icarus Verilog (optional) | `iverilog -V` in WSL | <paste> |

## 2. Vivado Day-0 check

| Step | Done? | Evidence |
|---|---|---|
| Project created for part `xc7a35tcpg236-1` | <yes/no> | <screenshot: docs/img/01_project.png> |
| Behavioural simulation of `blink` in xsim shows `led` toggling | <yes/no> | <screenshot: docs/img/02_xsim_wave.png> |
| Synthesis and implementation complete | <yes/no> | <screenshot: docs/img/03_impl_done.png> |
| Timing summary with a 10 ns clock (WNS and WHS both >= 0) | <yes/no> | <screenshot: docs/img/04_timing.png> |
| Bitstream loaded on a board, LED blinks | not done | No board is available to me (mentor informed on <date>) |

## 3. pySerial check

Command (no hardware needed, pySerial's software loopback):

```
python -c "import serial; s = serial.serial_for_url('loop://'); s.write(b'A'); print(s.read(1))"
```

Output: <paste, expected `b'A'`>

Opening a real serial port on a board was not possible without hardware.

## 4. Notes

- Board-dependent checks (blink LED on hardware, real serial port) were replaced by the simulation and loopback checks above because no board is available.
- AI assistance: <describe exactly where you used AI, for example "drafted this template and the commands; I ran every command myself and pasted the real output">.
