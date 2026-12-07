<!---
This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This project is a small artificial neural network (a 2-2-1 multilayer perceptron) that has been trained to compute
XOR, implemented entirely in combinational fixed-point logic. It follows T. H. Teo, "A Quick Understanding of
Artificial Neural Network in Preparation for Integrated Circuits Design" (SSRN 5384544).

**Layer 1 (hidden layer).** The two binary inputs x1 and x2 multiply the Q3.2 weights. Because the inputs are
0 or 1, each multiplier is just a multiplexer (`mux_multiplier`). Three-input adders (`adder1`) form
y1 = 3.50·x1 + 3.75·x2 − 5.50 and y2 = 6.25·x1 + 7.50·x2 − 2.75 in Q5.2. Each goes through a piecewise-linear
sigmoid (`sigmoid_a1`): 0 for y ≤ −4, 1 for y ≥ 4, otherwise 0.5 + y/8, giving Q2.5 hidden outputs xh1 and xh2.

**Layer 2 (output layer).** Signed multipliers (`fp_multiplier`, Q2.5 × Q3.2 → Q6.7) and a three-input adder
(`adder2`) form yh = −8.00·xh1 + 7.75·xh2 − 3.50 in Q8.7. A second piecewise-linear sigmoid (`sigmoid_a2`)
produces the network output zhc in Q3.10.

**Display.** `zhc_to_7seg` rounds |zhc| × 10 to the nearest integer (saturating at 9) and drives one
seven-segment digit. The decimal point lights if zhc is negative (it never is for valid inputs).

| x1 | x2 | zhc     | Display | XOR |
|----|----|---------|---------|-----|
| 0  | 0  | 0.2139  | 2       | 0   |
| 0  | 1  | 0.7500  | 8       | 1   |
| 1  | 0  | 0.7207  | 7       | 1   |
| 1  | 1  | 0.3125  | 3       | 0   |

A displayed digit of 6 or more (zhc > 0.6) means logic 1.

The design is purely combinational: `clk`, `rst_n` and the bidirectional pins are unused.

## How to test

Set input switch 1 (`ui_in[0]`, x1) and switch 2 (`ui_in[1]`, x2) and read the seven-segment display:
00 shows **2**, 01 shows **8**, 10 shows **7** and 11 shows **3**. Digits 6 to 9 mean XOR = 1, digits 0 to 4 mean XOR = 0.

## External hardware

None. The demo board's DIP switches and seven-segment display are enough.
