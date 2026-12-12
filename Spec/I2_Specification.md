# I-2 Specification: 16550-compatible UART with FIFOs

**Project ID:** I-2  |  **Author:** Saksham Mihani  |  **Licence:** CC BY 4.0

## 1\. Overview

* A UART that sends and receives bytes one bit at a time, with a 16-byte transmit FIFO and a 16-byte receive FIFO.
* Register map and behaviour follow the PC16550D, so a standard 8250/16550 driver can drive it.
* System clock: 100 MHz. Frame format: 8 data bits, 1 stop bit, no parity (8N1).

## 2\. Standard followed

* PC16550D datasheet, "Universal Asynchronous Receiver/Transmitter With FIFOs" (TI document SNLS378C).
* Linux device-tree compatible string: `ns16550a`.

## 3\. Interface signals

|Signal|Direction|Width|Meaning|
|-|-|-|-|
|clk|in|1|100 MHz system clock|
|rst|in|1|Synchronous reset, active high|
|cs|in|1|Chip select: the bus cycle is active when 1|
|we|in|1|1 = write, 0 = read|
|addr|in|3|Register index (A2 A1 A0)|
|wdata|in|8|Write data|
|rdata|out|8|Read data|
|irq|out|1|Interrupt request (INTR in the datasheet)|
|rx|in|1|Serial input (SIN)|
|tx|out|1|Serial output (SOUT), idles at 1|

## 4\. Register map and reset values

DLAB is bit 7 of the LCR. It selects between the two registers that share an index.

|Index (addr)|DLAB|Name|Access|Reset value|Function|
|-|-|-|-|-|-|
|0|0|RBR|R|not reset (0x00 here)|Receive buffer: oldest byte in the receive FIFO|
|0|0|THR|W|not reset|Transmit holding: a write pushes a byte into the transmit FIFO|
|0|1|DLL|R/W|not reset (0x00 here)|Divisor latch, low byte|
|1|0|IER|R/W|0x00|Interrupt enable|
|1|1|DLM|R/W|not reset (0x00 here)|Divisor latch, high byte|
|2|x|IIR|R|0x01|Interrupt identification|
|2|x|FCR|W|0x00|FIFO control|
|3|x|LCR|R/W|0x00|Line control|
|4|x|MCR|R/W|0x00|Modem control|
|5|x|LSR|R|0x60|Line status|
|6|x|MSR|R|0x00|Modem status|
|7|x|SCR|R/W|not reset (0x00 here)|Scratch register|

After reset both FIFOs are empty and `tx` is 1.

### 4.1 Bit fields

**IER (index 1, DLAB = 0)**

|Bit|Name|Meaning|
|-|-|-|
|0|ERBFI|Enable received-data-available interrupt|
|1|ETBEI|Enable transmitter-holding-register-empty interrupt|
|2|ELSI|Enable receiver-line-status interrupt|
|3|EDSSI|Enable modem-status interrupt|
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
|0110|Receiver line status|1 (highest)|
|0100|Received data available|2|
|1100|Character timeout|2|
|0010|Transmitter holding register empty|3|
|0000|Modem status|4|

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
|1:0|Word length|00 = 5, 01 = 6, 10 = 7, 11 = 8 bits|
|2|Stop bits|0 = 1 stop bit, 1 = 2 stop bits|
|3|PEN|Parity enable|
|4|EPS|Even parity select|
|5|Stick parity|Stick parity|
|6|Set break|Force `tx` to 0|
|7|DLAB|1 = indexes 0 and 1 select DLL and DLM|

**MCR (index 4)**

|Bit|Name|
|-|-|
|0|DTR|
|1|RTS|
|2|OUT1|
|3|OUT2|
|4|Loopback|
|7:5|Always 0|

**LSR (index 5, read)**

|Bit|Name|Meaning|
|-|-|-|
|0|DR|Data ready: receive FIFO holds at least 1 byte|
|1|OE|Overrun error (cleared by reading LSR)|
|2|PE|Parity error (cleared by reading LSR)|
|3|FE|Framing error: stop bit was 0 (cleared by reading LSR)|
|4|BI|Break interrupt (cleared by reading LSR)|
|5|THRE|Transmit FIFO empty|
|6|TEMT|Transmit FIFO and shift register both empty|
|7|-|Error in receive FIFO|

Reset value 0x60 = THRE and TEMT set, everything else 0.

## 5\. Bus timing

!\[Register bus timing](bus\_timing.png)

* All bus signals are sampled on the rising edge of `clk`.
* **Write:** hold `cs` = 1, `we` = 1, `addr` and `wdata` for one cycle. The register captures `wdata` at the rising edge that ends the cycle.
* **Read:** hold `cs` = 1, `we` = 0 and `addr` for one cycle. `rdata` is valid during that cycle (combinational read).
* Read side effects (popping RBR, clearing LSR error bits, clearing a pending interrupt) happen at the rising edge that ends the read cycle.
* At most one transfer per clock cycle.

## 6\. Baud divisor table

The divisor is 16 bits, `{DLM, DLL}`. The UART makes a tick at 16 times the baud rate by dividing `clk`:

$$
\\text{divisor}=\\frac{f\_{clk}}{16\\times \\text{baud}}
$$

With f<sub>clk</sub> = 100 MHz, rounded to the nearest whole number:

|Baud|Exact divisor|Divisor used|DLM : DLL|Actual baud|Error|
|-|-|-|-|-|-|
|9600|651.042|651|0x02 : 0x8B|9600.61|+0.006 %|
|19200|325.521|326|0x01 : 0x46|19171.78|-0.147 %|
|38400|162.760|163|0x00 : 0xA3|38343.56|-0.147 %|
|57600|108.507|109|0x00 : 0x6D|57339.45|-0.452 %|
|115200|54.253|54|0x00 : 0x36|115740.74|+0.469 %|
|230400|27.127|27|0x00 : 0x1B|231481.48|+0.469 %|

* A divisor of 0 is not allowed.
* The two baud rates used for the 10,000-byte test are the ones given in the I-2 problem statement.

## 7\. Compatibility statement

This design follows the register map, register bit definitions, reset values and FIFO behaviour of the PC16550D (TI SNLS378C), so that a standard 8250/16550 driver (Linux `ns16550a`) can drive it. It deviates from the PC16550D in the following ways.

* **D1, bus:** a synchronous single-clock register interface (cs, we, addr, wdata, rdata) replaces the datasheet's asynchronous chip-select and read/write strobes. Register indexes and contents are identical.
* **D2, reset of unreset registers:** registers the datasheet leaves unreset (RBR, THR, DLL, DLM, SCR) reset to 0x00 here.
* **D3, modem signals:** the pins DTR, RTS, CTS, DSR, RI, DCD, OUT1 and OUT2 are not provided. MCR is read/write storage only (bits 7:5 read 0) and MSR always reads 0x00.
* **D4, frame format:** only 8N1 is implemented. LCR bits 5:0 are stored but the frame stays 8N1. Break generation and detection (LCR bit 6, LSR bit 4) and parity checking (LSR bit 2) are not implemented, so those LSR bits read 0.
* **D5, DMA mode:** FCR bit 3 is stored and ignored.
* **D6, character timeout:** the character-timeout interrupt (IIR = 1100) is not implemented. The received-data interrupt fires only at the trigger level.

Delete or change any deviation you end up not needing, and add any new ones.

