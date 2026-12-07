# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0
#
# cocotb test for tt_um_pe8sutd_xor_nn (2-2-1 XOR neural network).
# Runs for both RTL and gate-level (GL) simulation.

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, Timer

# 7-segment patterns {g,f,e,d,c,b,a}
SEG = {0: 0x3F, 1: 0x06, 2: 0x5B, 3: 0x4F, 4: 0x66,
       5: 0x6D, 6: 0x7D, 7: 0x07, 8: 0x7F, 9: 0x6F}


def nn_zhc(x1, x2):
    """Bit-exact integer model of the fixed-point datapath, returns Q3.10 raw."""
    y1 = 14 * x1 + 15 * x2 - 22            # Q5.2
    y2 = 25 * x1 + 30 * x2 - 11
    sig1 = lambda y: 32 if y >= 16 else 0 if y <= -16 else 16 + y      # Q2.5
    h1, h2 = sig1(y1), sig1(y2)
    yh = -32 * h1 + 31 * h2 - 14 * 32      # Q8.7
    return 1024 if yh >= 512 else 0 if yh <= -512 else 512 + yh        # Q3.10


def expected_uo(x1, x2):
    z = nn_zhc(x1, x2)
    digit = min(9, (abs(z) * 10 + 512) // 1024)
    return ((1 if z < 0 else 0) << 7) | SEG[digit], digit


@cocotb.test()
async def test_xor_nn(dut):
    dut._log.info("Start")
    clock = Clock(dut.clk, 10, unit="us")
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1

    # Expected display: 00 -> '2', 01 -> '8', 10 -> '7', 11 -> '3'
    for x1 in (0, 1):
        for x2 in (0, 1):
            for upper in (0x00, 0xFC, 0xA8):      # unused ui_in[7:2] must not matter
                dut.ui_in.value = upper | (x2 << 1) | x1
                await Timer(1, unit="us")
                await ClockCycles(dut.clk, 1)
                exp, digit = expected_uo(x1, x2)
                got = int(dut.uo_out.value)
                dut._log.info(f"x1={x1} x2={x2} ui_in=0x{upper|(x2<<1)|x1:02x} "
                              f"uo_out=0x{got:02x} (digit {digit}) expected 0x{exp:02x}")
                assert got == exp, f"x1={x1} x2={x2}: uo_out 0x{got:02x} != 0x{exp:02x}"
                assert (digit >= 6) == bool(x1 ^ x2), "XOR decode wrong"
                assert int(dut.uio_oe.value) == 0
                assert int(dut.uio_out.value) == 0
    dut._log.info("All XOR cases passed")
