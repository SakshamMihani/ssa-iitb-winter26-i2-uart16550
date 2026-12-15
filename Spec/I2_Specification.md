# I-2 Specification: 16550-compatible UART with FIFOs

**Project ID:** I-2  |  **Author:** Saksham Mihani  |  **Licence:** CC BY 4.0

## 1\. Overview

* A UART with a standard 16550 register map, a 16-byte transmit FIFO and a 16-byte receive FIFO, so a standard 8250/16550 driver can drive it.
* Scope: the project's Level 1. Level 2 extensions (two stop bits, 5 to 7 data bits, receive character-timeout interrupt, soft processor) are not attempted.
* System clock: 100 MHz. Frame format: 8 data bits, none/even/odd parity, 1 stop bit.
* Out of scope, listed as deviations: DMA mode, the modem control pins (RTS, CTS, DTR, DSR, RI, DCD) and the RS-232 line drivers.

## 2\. Standard followed

* PC16550D datasheet, "Universal Asynchronous Receiver/Transmitter With FIFOs" (TI document SNLS378C). Reset values below come from its master-reset table.
* Linux device-tree compatible string: `ns16550a`.

## 3\. Interface signals (processor-side register bus and serial pins)

|Signal|Direction|Width|Meaning|
|-|-|-|-|
|clk|in|1|100 MHz system clock|
|rst|in|1|Synchronous reset, active high|
|addr|in|3|Register index (A2 A1 A0)|
|wdata|in|8|Write data|
|rdata|out|8|Read data (registered, see section 6)|
|wr|in|1|Write strobe: 1 for one clock cycle per write|
|rd|in|1|Read strobe: 1 for one clock cycle per read|
|irq|out|1|One interrupt output (INTR in the datasheet)|
|rxd|in|1|Serial input (SIN), asynchronous to clk|
|txd|out|1|Serial output (SOUT), idles at 1|

## 4\. Register map and reset values

DLAB is bit 7 of the LCR. It selects between the two registers that share an index.

|Index (addr)|DLAB|Name|Access|Reset value|Function|
|-|-|-|-|-|-|
|0|0|RBR|R|n/a|Receive buffer: oldest byte in the receive FIFO (reads 0x00 when empty)|
|0|0|THR|W|n/a|Transmit holding: a write pushes a byte into the transmit FIFO (ignored when full)|
|0|1|DLL|R/W|0x00 (my choice)|Divisor latch, low byte|
|1|0|IER|R/W|0x00|Interrupt enable|
|1|1|DLM|R/W|0x00 (my choice)|Divisor latch, high byte|
|2|x|IIR|R|0x01|Interrupt identification|
|2|x|FCR|W|0x00|FIFO control|
|3|x|LCR|R/W|0x00|Line control|
|4|x|MCR|R/W|0x00|Modem control (loopback bit implemented)|
|5|x|LSR|R|0x60|Line status|
|6|x|MSR|R|xxxx0000 (0x00 here)|Modem status (reflects MCR in loopback mode)|
|7|x|SCR|R/W|0x00 (my choice)|Scratch register|

After reset both FIFOs are empty, `txd` is 1, `irq` is 0 and loopback is off. In MSR, bits 7:4 follow the modem inputs, which are tied off to 0 in this design, so the reset value reads 0x00.

### 4.1 Bit fields

**IER (index 1, DLAB = 0)**

|Bit|Name|Meaning|
|-|-|-|
|0|ERBFI|Enable received-data-available interrupt|
|1|ETBEI|Enable transmitter-holding-register-empty interrupt|
|2|ELSI|Enable receiver-line-status interrupt|
|3|EDSSI|Stored, no effect (no modem-status interrupt)|
|7:4|-|Always 0|

**IIR (index 2, read)**

|Bits|Meaning|
|-|-|
|0|0 = an interrupt is pending, 1 = none|
|3:1|Interrupt source (table below)|
|5:4|Always 0|
|7:6|11 when FIFOs are enabled (FCR bit 0 = 1), otherwise 00|

|IIR\[3:0]|Source|Priority|
|-|-|-|
|0001|None|-|
|0110|Receiver line status (OE, PE, FE or BI)|1 (highest)|
|0100|Received data available (FIFO count at or above the trigger level)|2|
|0010|Transmitter holding register empty|3|

**FCR (index 2, write)**

|Bit|Name|Meaning|
|-|-|-|
|0|FIFO enable|1 = FIFOs on|
|1|RCVR FIFO reset|1 = clear the receive FIFO (self-clearing)|
|2|XMIT FIFO reset|1 = clear the transmit FIFO (self-clearing)|
|3|DMA mode|Stored, ignored (see D5)|
|5:4|-|Reserved|
|7:6|RCVR trigger|00 = 1 byte, 01 = 4, 10 = 8, 11 = 14|

**LCR (index 3)**

|Bit|Name|Meaning|
|-|-|-|
|1:0|Word length|Stored; the frame is always 8 bits (see D4). Use 11 for 8 bits|
|2|Stop bits|Stored; the frame always has 1 stop bit (see D4). Use 0|
|3|PEN|Parity enable|
|4|EPS|1 = even parity, 0 = odd parity (when PEN = 1)|
|5|Stick parity|Stored, not implemented (see D4)|
|6|Set break|Stored, not implemented (see D4)|
|7|DLAB|1 = indexes 0 and 1 select DLL and DLM|

**MCR (index 4)**

|Bit|Name|Meaning|
|-|-|-|
|0|DTR|Stored, reads back|
|1|RTS|Stored, reads back|
|2|OUT1|Stored, reads back|
|3|OUT2|Stored, reads back|
|4|Loopback|1 = loopback mode (section 5)|
|7:5|-|Always 0|

**LSR (index 5, read)**

|Bit|Name|Meaning|
|-|-|-|
|0|DR|Data ready: receive FIFO holds at least 1 byte|
|1|OE|Overrun error (cleared by reading LSR)|
|2|PE|Parity error (cleared by reading LSR)|
|3|FE|Framing error: stop bit was 0 (cleared by reading LSR)|
|4|BI|Break interrupt (cleared by reading LSR)|
|5|THRE|Transmit FIFO empty|
|6|TEMT|Transmit FIFO empty and shift register idle|
|7|-|1 while any of PE, FE, BI is latched (cleared by reading LSR)|

Reset value 0x60 = THRE and TEMT set, everything else 0.

**MSR (index 6, read)**

|Bit|Meaning|
|-|-|
|7|DCD: follows MCR bit 3 (OUT2) in loopback mode, otherwise 0|
|6|RI: follows MCR bit 2 (OUT1) in loopback mode, otherwise 0|
|5|DSR: follows MCR bit 0 (DTR) in loopback mode, otherwise 0|
|4|CTS: follows MCR bit 1 (RTS) in loopback mode, otherwise 0|
|3:0|Delta bits: always 0 (see D3)|

## 5\. Behaviour rules

* **Transmit:** a byte written to THR goes through the transmit FIFO to the shifter. The frame is: start bit (0), 8 data bits (least significant first), parity bit if PEN = 1, stop bit (1). Each bit lasts 16 baud-clock ticks.
* **Parity:** with PEN = 1 and EPS = 1 the parity bit makes the number of 1s in data plus parity even. With EPS = 0 it makes the number odd. The receiver checks the same rule and latches PE on a mismatch.
* **Receive:** rxd goes through a two-flip-flop synchroniser. A falling edge starts a frame. The receiver confirms the start bit 8 ticks later, then samples every 16 ticks (the middle of each bit). A good byte enters the receive FIFO.
* **Framing error and break:** a stop bit of 0 latches FE. If the start bit, all data bits, the parity bit (if enabled) and the stop bit are all 0, BI is latched as well, and only one zero byte is written to the FIFO. The receiver then waits for rxd to return to 1 before looking for a new start bit.
* **Overrun:** if a byte is received while the receive FIFO is full, OE is latched and the new byte is lost. The 16 bytes already in the FIFO are not changed.
* **Error flags:** OE, PE, FE and BI are latched when the error is detected and are cleared by reading LSR (see D7).
* **Read side effects:** a read of RBR (DLAB = 0) pops one byte from the receive FIFO. A read of LSR clears OE, PE, FE, BI and LSR bit 7. A read of IIR clears a pending transmitter-holding-empty interrupt if that is the source reported.
* **FIFO reset (FCR bits 1 and 2):** the selected FIFO is emptied and the status bits update at once (DR = 0 after a receive reset, THRE = 1 after a transmit reset).
* **Interrupts:** each source is gated by its IER bit. `irq` is high while any enabled source is pending. IIR reports the highest-priority one (line status, then received data, then transmitter holding empty). Received data available is pending while the receive FIFO count is at or above the trigger level, and clears when a read brings it below. Transmitter holding empty is pending while the transmit FIFO is empty, and clears on an IIR read (if it is the reported source) or a write to THR. Line status is pending until LSR is read.
* **Loopback (MCR bit 4 = 1):** the receiver input is connected internally to the transmitter output, and `txd` is held at 1. MCR bits 3:0 appear in MSR bits as in the MSR table.
* **Baud generator:** one tick every `divisor` clock cycles, where `divisor` = {DLM, DLL}. 16 ticks make one bit time. A divisor of 0 gives no ticks. Writing DLL or DLM restarts the counter.

## 6\. Bus timing

!\[Register bus timing](bus\_timing.png)

* All bus signals are sampled on the rising edge of `clk`. `wr` and `rd` are one-cycle strobes and are never 1 together. At most one transfer per clock cycle.
* **Write:** hold `wr` = 1 with `addr` and `wdata` for one cycle. The register captures `wdata` at the rising edge that ends the cycle. Writing THR pushes into the transmit FIFO at that edge.
* **Read:** hold `rd` = 1 with `addr` for one cycle. At the rising edge that ends the cycle the register value is loaded into `rdata`, and any read side effect happens at the same edge. The master samples `rdata` in the next cycle (read latency of one cycle). `rdata` keeps its value until the next read.

## 7\. Baud divisor table

The divisor is 16 bits, `{DLM, DLL}`. The UART makes a tick at 16 times the baud rate by dividing `clk`:

$$
\\text{divisor}=\\frac{f\_{clk}}{16\\times \\text{baud}}
$$

With f<sub>clk</sub> = 100 MHz, rounded to the nearest whole number:

|Baud|Exact divisor|Divisor used|DLM : DLL|Actual baud|Error|Use|
|-|-|-|-|-|-|-|
|115200|54.253|54|0x00 : 0x36|115740.74|+0.469 %|required hardware test|
|230400|27.127|27|0x00 : 0x1B|231481.48|+0.469 %|required hardware test|
|921600|6.782|7|0x00 : 0x07|892857.14|-3.119 %|stretch goal|

## 8\. Compatibility statement

This design follows the register map, register bit definitions, reset values and FIFO behaviour of the PC16550D (TI SNLS378C) at the project's Level 1 scope, so that a standard 8250/16550 driver (Linux `ns16550a`) can drive it. It deviates from the PC16550D in the following ways.

* **D1, bus:** the processor side is a synchronous register bus with a write strobe and a read strobe (section 6), as the project requires, instead of the chip's asynchronous control pins. Register indexes and contents are identical.
* **D2, unreset registers:** DLL, DLM and SCR reset to 0x00 here (the datasheet leaves them unreset).
* **D3, modem signals:** the pins DTR, RTS, CTS, DSR, RI, DCD, OUT1 and OUT2 are not provided. MCR bits 3:0 read back. In loopback mode MSR bits 7:4 reflect MCR as in section 4.1, otherwise they read 0. MSR bits 3:0 (delta bits) read 0. There is no modem-status interrupt.
* **D4, frame format:** only 8 data bits and 1 stop bit are implemented. LCR bits 1:0 and 2 are stored but the frame stays 8N1-style (with parity if PEN = 1). Stick parity (LCR bit 5) and set break (LCR bit 6) are stored, not implemented.
* **D5, FIFO control:** DMA mode (FCR bit 3) is stored and ignored. The FIFOs are always active; FCR bit 0 only changes IIR bits 7:6.
* **D6, character timeout:** the character-timeout interrupt (IIR = 1100) is not implemented (Level 2). Received data interrupts fire at the trigger level only.
* **D7, error flags:** OE, PE, FE and BI are latched when detected and cleared by an LSR read. The datasheet ties PE, FE and BI to the byte at the top of the FIFO. LSR bit 7 is the OR of the latched PE, FE and BI.

Delete or change any deviation you end up not needing, and add any new ones. Also add the half-page comparison with the OpenTitan UART to the report, as the project requires.

