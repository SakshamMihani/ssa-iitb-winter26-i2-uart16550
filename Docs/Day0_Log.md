# Day-0 Log: tool installation and checks (I-2)

**Author:** Saksham Mihani  |  **Project:** I-2 (16550-compatible UART on an AMD FPGA)  |  **Licence:** CC BY 4.0
**Repository:** https://github.com/SakshamMihani/ssa-iitb-winter26-i2-uart165501.

## 1\. Tool Versions

|Tool|Command|Output|
|-|-|-|
|Windows|`winver`|version 26H2 (OS Build 26300.9974)|
|WSL (Ubuntu)|`wsl --version` in PowerShell|2.7.11.0|
|Git|`git --version`|2.53.0|
|Python|'python3 --version' (run in WSL Ubuntu)|3.14.4|
|pySerial|'python3 -c "import serial; print(serial.\\\_\\\_version\\\_\\\_)'|3.5|
|Vivado|`version` in the Vivado Tcl Console|Vivado v2026.2 (64-bit), SW Build 6713330|
|Icarus Verilog (optional)|`iverilog -V` in WSL|12.0|

## 2\. Vivado Day-0 check

|Step|Done?|Evidence|
|-|-|-|
|Project created for part `xc7a35tcpg236-1`|yes|<screenshot: docs/img/01\_project.png>|
|Behavioural simulation of `blink` in xsim shows `led` toggling|yes|<screenshot: docs/img/02\_xsim\_wave.png>|
|Synthesis and implementation complete|yes|<screenshot: docs/img/03\_impl\_done.png>|
|Timing summary with a 10 ns clock (WNS and WHS both >= 0)|yes|<screenshot: docs/img/04\_timing.png>|
|Bitstream loaded on a board, LED blinks|not done|No board is available to me (mentor informed on <date>)|

## 3\. pySerial check

Command (no hardware needed, pySerial's software loopback):

```
python -c "import serial; s = serial.serial\_for\_url('loop://'); s.write(b'A'); print(s.read(1))"
```

Output: <paste, expected `b'A'`>

Opening a real serial port on a board was not possible without hardware.

## 4\. Notes

* Board-dependent checks (blink LED on hardware, real serial port) were replaced by the simulation and loopback checks above because no board is available.
* AI assistance: drafted this template and the commands; I ran every command myself and pasted the real output.

