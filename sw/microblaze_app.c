/******************************************************************************
* File: microblaze_app.c
* Description: Firmware for the optional MicroBlaze test system (paper Fig. 7).
*              NOT built or tested here (no Xilinx SDK installed); the Basys-3
*              build uses the UART controller (rtl/puf_controller.v) instead.
* Reference: "C4TERO PUF", IEEE TCSI 2025 (Section IV, Figure 7)
******************************************************************************/

#include <stdio.h>
#include "xil_printf.h"
#include "xil_io.h"
#include "sleep.h"

// Base address assigned to C4TERO PUF AXI4-Lite IP in Vivado Address Editor
#define PUF_BASEADDR        0x44A00000

#define PUF_REG_ADDR        0x00  // [6:0] Address {bit_select, challenge[5:0]}
#define PUF_REG_EN          0x04  // [0]   Enable pulse
#define PUF_REG_RESP        0x08  // [0]   Raw response bit
#define PUF_REG_RAM_WR      0x0C  // [10:0] Conf memory write {addr[6:0], f, conf[2:0]}
#define PUF_REG_TMV         0x10  // [1] TMV11 done, [0] voted bit
#define PUF_REG_TMV_START   0x14  // write: start a new TMV11 vote

/**
 * Reads a single PUF response bit using MicroBlaze over AXI4-Lite.
 * @param cell_idx: 0 to 63 (6-bit challenge)
 * @param bit_idx:  0 (Bit 1 / OC[i]) or 1 (Bit 2 / OC[i+64])
 * @param wait_us:  settling wait time (6000 us for 6 ms, or 100 us for 0.1 ms)
 */
u32 read_puf_bit(u8 cell_idx, u8 bit_idx, u32 wait_us) {
    u32 addr_val = ((bit_idx & 0x01) << 6) | (cell_idx & 0x3F);

    // 1. Send 7-bit challenge word to address register (Section IV)
    Xil_Out32(PUF_BASEADDR + PUF_REG_ADDR, addr_val);

    // 2. Discharge / settling reset (1 us)
    Xil_Out32(PUF_BASEADDR + PUF_REG_EN, 0x00);
    usleep(1);

    // 3. Assert 'en' signal to activate transient TERO race
    Xil_Out32(PUF_BASEADDR + PUF_REG_EN, 0x01);

    // 4. Wait settling duration (6 ms nominal or 0.1 ms short)
    usleep(wait_us);

    // 5. Read response bit from register accessed by MicroBlaze
    u32 resp = Xil_In32(PUF_BASEADDR + PUF_REG_RESP) & 0x01;

    // 6. De-assert 'en' to end oscillation
    Xil_Out32(PUF_BASEADDR + PUF_REG_EN, 0x00);

    return resp;
}

/**
 * Programs the 128x3 distributed RAM configuration memory over AXI4-Lite.
 */
void write_config_ram(u8 addr, u8 conf) {
    u32 wr_data = ((addr & 0x7F) << 4) | (conf & 0x07);   /* f = 0 */
    Xil_Out32(PUF_BASEADDR + PUF_REG_RAM_WR, wr_data);
}

int main() {
    xil_printf("========================================================\r\n");
    xil_printf(" C4TERO PUF MicroBlaze Measurement Testbed (Fig. 7)\r\n");
    xil_printf("========================================================\r\n");

    xil_printf("Reading 128-bit PUF Key from 64 physical cells...\r\n");

    u32 key_word[4] = {0, 0, 0, 0}; // 128 bits across 4 32-bit words

    // Read Bit 1 for cells 0..63
    for (int i = 0; i < 64; i++) {
        u32 bit = read_puf_bit(i, 0, 6000); // 6 ms nominal
        key_word[i / 32] |= (bit << (i % 32));
    }

    // Read Bit 2 for cells 0..63
    for (int i = 0; i < 64; i++) {
        u32 bit = read_puf_bit(i, 1, 6000); // 6 ms nominal
        key_word[(i + 64) / 32] |= (bit << ((i + 64) % 32));
    }

    xil_printf("128-bit Key: %08x %08x %08x %08x\r\n",
               key_word[3], key_word[2], key_word[1], key_word[0]);
    xil_printf("Measurement complete.\r\n");

    return 0;
}
