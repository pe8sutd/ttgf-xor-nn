// =============================================================================
// tb_units.v : self-checking unit testbench for every building block of the
//              XOR ANN (Teo, "A Quick Understanding of ANN in Preparation for
//              IC Design", SSRN 5384544, Listing 7).
//
// Each block is compared against an integer (bit-exact) reference model.
// Coverage:
//   mux_multiplier : exhaustive (2 x 64)
//   adder1         : exhaustive (64^3 = 262,144)
//   sigmoid_a1     : exhaustive (256), plus max error vs ideal sigmoid reported
//   fp_multiplier  : exhaustive (256 x 64 = 16,384)
//   adder2         : 20,000 random + corner cases
//   sigmoid_a2     : sweep -8.0 .. +8.0 in Q8.7 steps (2,049) + extremes
// =============================================================================
`timescale 1ns/1ps
module tb_units;

  integer errors = 0;
  integer checks = 0;
  integer i, j, k;

  // ---------------- mux_multiplier ----------------
  reg               m_x;
  reg  signed [5:0] m_w;
  wire signed [5:0] m_r;
  mux_multiplier u_mux (.x(m_x), .w(m_w), .result(m_r));

  // ---------------- adder1 ----------------
  reg  [5:0] a1_a, a1_b, a1_c;
  wire [7:0] a1_s;
  adder1 u_add1 (.a(a1_a), .b(a1_b), .c(a1_c), .sum(a1_s));

  // ---------------- sigmoid_a1 ----------------
  reg  signed [7:0] s1_x;   // Q5.2
  wire signed [7:0] s1_z;   // Q2.5
  sigmoid_a1 u_sig1 (.x(s1_x), .zh(s1_z));

  // ---------------- fp_multiplier ----------------
  reg  signed [7:0]  fm_xh;  // Q2.5
  reg  signed [5:0]  fm_wh;  // Q3.2
  wire signed [13:0] fm_p;   // Q6.7
  fp_multiplier u_fpm (.xh(fm_xh), .wh(fm_wh), .product(fm_p));

  // ---------------- adder2 ----------------
  reg  signed [13:0] a2_a, a2_b, a2_c;
  wire signed [15:0] a2_s;
  adder2 u_add2 (.a(a2_a), .b(a2_b), .c(a2_c), .sum(a2_s));

  // ---------------- sigmoid_a2 ----------------
  reg  signed [15:0] s2_x;   // Q8.7
  wire signed [13:0] s2_z;   // Q3.10
  sigmoid_a2 u_sig2 (.x(s2_x), .zhc(s2_z));

  // ---------------- reference models (integer, bit-exact) ----------------
  function integer sx6(input [5:0] v);  sx6 = v[5] ? v - 64 : v; endfunction

  function integer ref_sig1(input integer x);   // x: Q5.2 raw, returns Q2.5 raw
    begin
      if (x >= 16)       ref_sig1 = 32;         // y >= 4  -> 1.0
      else if (x <= -16) ref_sig1 = 0;          // y <= -4 -> 0.0
      else               ref_sig1 = 16 + x;     // 0.5 + y/8 : (x/4)/8 = x/32
    end
  endfunction

  function integer ref_sig2(input integer x);   // x: Q8.7 raw, returns Q3.10 raw
    begin
      if (x >= 512)       ref_sig2 = 1024;
      else if (x <= -512) ref_sig2 = 0;
      else                ref_sig2 = 512 + x;   // 0.5 + (x/128)/8 = x/1024
    end
  endfunction

  task check(input [8*16-1:0] name, input integer got, input integer exp);
    begin
      checks = checks + 1;
      if (got !== exp) begin
        errors = errors + 1;
        if (errors <= 20)
          $display("  FAIL %0s : got %0d expected %0d (t=%0t)", name, got, exp, $time);
      end
    end
  endtask

  real err, maxerr, yv, ideal;
  integer blk_err;

  initial begin
    $display("==== Unit tests: XOR ANN building blocks ====");

    // ---- mux_multiplier: exhaustive
    blk_err = errors;
    for (i = 0; i < 2; i = i + 1)
      for (j = 0; j < 64; j = j + 1) begin
        m_x = i; m_w = j; #1;
        check("mux_multiplier", m_r, i ? sx6(j) : 0);
      end
    $display("mux_multiplier : %s (128 vectors)", (errors==blk_err) ? "PASS" : "FAIL");

    // ---- adder1: exhaustive, result interpreted as signed Q5.2
    blk_err = errors;
    for (i = 0; i < 64; i = i + 1)
      for (j = 0; j < 64; j = j + 1)
        for (k = 0; k < 64; k = k + 1) begin
          a1_a = i; a1_b = j; a1_c = k; #1;
          check("adder1", $signed(a1_s), sx6(i) + sx6(j) + sx6(k));
        end
    $display("adder1         : %s (262144 vectors)", (errors==blk_err) ? "PASS" : "FAIL");

    // ---- sigmoid_a1: exhaustive over all 256 Q5.2 inputs
    blk_err = errors; maxerr = 0.0;
    for (i = -128; i < 128; i = i + 1) begin
      s1_x = i; #1;
      check("sigmoid_a1", s1_z, ref_sig1(i));
      yv = i / 4.0; ideal = 1.0 / (1.0 + $exp(-yv));
      err = $itor(s1_z)/32.0 - ideal; if (err < 0) err = -err;
      if (err > maxerr) maxerr = err;
    end
    $display("sigmoid_a1     : %s (256 vectors) | max |approx-ideal| = %f",
             (errors==blk_err) ? "PASS" : "FAIL", maxerr);

    // ---- fp_multiplier: exhaustive
    blk_err = errors;
    for (i = -128; i < 128; i = i + 1)
      for (j = -32; j < 32; j = j + 1) begin
        fm_xh = i; fm_wh = j; #1;
        check("fp_multiplier", fm_p, i * j);
      end
    $display("fp_multiplier  : %s (16384 vectors)", (errors==blk_err) ? "PASS" : "FAIL");

    // ---- adder2: corners + random
    blk_err = errors;
    a2_a = 14'sh1FFF; a2_b = 14'sh1FFF; a2_c = 14'sh1FFF; #1; check("adder2", a2_s,  3*8191);
    a2_a = 14'sh2000; a2_b = 14'sh2000; a2_c = 14'sh2000; #1; check("adder2", a2_s, -3*8192);
    a2_a = 0;         a2_b = 0;         a2_c = 0;         #1; check("adder2", a2_s, 0);
    for (i = 0; i < 20000; i = i + 1) begin
      a2_a = $random; a2_b = $random; a2_c = $random; #1;
      check("adder2", a2_s, a2_a + a2_b + a2_c);
    end
    $display("adder2         : %s (20003 vectors)", (errors==blk_err) ? "PASS" : "FAIL");

    // ---- sigmoid_a2: sweep -8.0..+8.0 plus extremes
    blk_err = errors; maxerr = 0.0;
    for (i = -1024; i <= 1024; i = i + 1) begin
      s2_x = i; #1;
      check("sigmoid_a2", s2_z, ref_sig2(i));
      yv = i / 128.0; ideal = 1.0 / (1.0 + $exp(-yv));
      err = $itor(s2_z)/1024.0 - ideal; if (err < 0) err = -err;
      if (err > maxerr) maxerr = err;
    end
    s2_x = 16'sh7FFF; #1; check("sigmoid_a2", s2_z, 1024);
    s2_x = 16'sh8000; #1; check("sigmoid_a2", s2_z, 0);
    $display("sigmoid_a2     : %s (2051 vectors) | max |approx-ideal| = %f",
             (errors==blk_err) ? "PASS" : "FAIL", maxerr);

    $display("---------------------------------------------");
    if (errors == 0) $display("UNIT TESTS PASSED : %0d checks, 0 errors", checks);
    else             $display("UNIT TESTS FAILED : %0d checks, %0d errors", checks, errors);
    $finish;
  end
endmodule
