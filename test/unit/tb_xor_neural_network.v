// =============================================================================
// tb_xor_neural_network.v : self-checking top-level testbench for the
//                           2-2-1 XOR ANN (xor_neural_network).
//
// For each input (x1,x2) in {00,01,10,11} the testbench checks:
//   1. Bit-exact match of every internal stage (y1,y2,xh1,xh2,yh) and the
//      output zhc against an integer reference model of the fixed-point
//      datapath (Q3.2 weights, Q5.2 y, Q2.5 xh, Q6.7 products, Q8.7 yh,
//      Q3.10 zhc).
//   2. The XOR truth table, decoding zhc with the 0.6 threshold given in the
//      paper (Sec. V): zhc > 0.6 -> logic 1.
//   3. A report of zhc against the floating-point network (trained weights,
//      ideal sigmoid), for information.
// It also writes xor_nn_output.txt (same columns as the notebook) and a VCD.
// =============================================================================
`timescale 1ns/1ps
module tb_xor_neural_network;

  reg  x1, x2;
  wire signed [13:0] zhc;   // Q3.10

  xor_neural_network uut (.x1(x1), .x2(x2), .zhc(zhc));

  // ---------------- quantized parameters (raw integers) ----------------
  localparam integer W1 = 14,  W2 = 25,  W3 = 15,  W4 = 30;  // Q3.2: 3.50 6.25 3.75 7.50
  localparam integer B1 = -22, B2 = -11;                     // Q3.2: -5.50 -2.75
  localparam integer WH1 = -32, WH2 = 31, BH = -14;          // Q3.2: -8.00 7.75 -3.50

  // Q3.10 threshold for 0.6 (0.6*1024 = 614.4)
  localparam real THRESH = 0.6;

  integer errors = 0, checks = 0;
  integer f;

  // ---------------- reference model ----------------
  function integer sig1(input integer x);   // Q5.2 -> Q2.5
    sig1 = (x >= 16) ? 32 : (x <= -16) ? 0 : 16 + x;
  endfunction
  function integer sig2(input integer x);   // Q8.7 -> Q3.10
    sig2 = (x >= 512) ? 1024 : (x <= -512) ? 0 : 512 + x;
  endfunction
  function real sigm(input real y);
    sigm = 1.0 / (1.0 + $exp(-y));
  endfunction

  task chk(input [8*6-1:0] name, input integer got, input integer exp);
    begin
      checks = checks + 1;
      if (got !== exp) begin
        errors = errors + 1;
        $display("    FAIL %0s : got %0d expected %0d", name, got, exp);
      end
    end
  endtask

  task test_case(input tx1, input tx2);
    integer ey1, ey2, exh1, exh2, eyh, ezhc;
    integer xor_hw, xor_exp;
    real zf, fy1, fy2, fxh1, fxh2, fyh, zdec;
    begin
      x1 = tx1; x2 = tx2;
      #10;

      // bit-exact expected values
      ey1  = tx1*W1 + tx2*W3 + B1;                   // Q5.2
      ey2  = tx1*W2 + tx2*W4 + B2;                   // Q5.2
      exh1 = sig1(ey1);                              // Q2.5
      exh2 = sig1(ey2);                              // Q2.5
      eyh  = exh1*WH1 + exh2*WH2 + BH*32;            // Q8.7 (bh << 5)
      ezhc = sig2(eyh);                              // Q3.10

      chk("y1",  uut.y1_L1,     ey1);
      chk("y2",  uut.y2_L1,     ey2);
      chk("xh1", uut.xh1_L1,    exh1);
      chk("xh2", uut.xh2_L1,    exh2);
      chk("yh",  uut.yh_L2_sum, eyh);
      chk("zhc", zhc,           ezhc);

      // XOR decision with 0.6 threshold
      zdec    = $itor(zhc) / 1024.0;
      xor_hw  = (zdec > THRESH) ? 1 : 0;
      xor_exp = tx1 ^ tx2;
      checks  = checks + 1;
      if (xor_hw !== xor_exp) begin
        errors = errors + 1;
        $display("    FAIL XOR : decoded %0d expected %0d", xor_hw, xor_exp);
      end

      // floating-point reference (trained, unquantized weights, ideal sigmoid)
      fy1  = 3.54*tx1 + 3.65*tx2 - 5.45;
      fy2  = 6.23*tx1 + 7.61*tx2 - 2.65;
      fxh1 = sigm(fy1);  fxh2 = sigm(fy2);
      fyh  = -8.64*fxh1 + 7.90*fxh2 - 3.52;
      zf   = sigm(fyh);

      $display("x1=%b x2=%b | y1=%6.2f y2=%6.2f | xh1=%7.5f xh2=%7.5f | yh=%9.5f | zhc=%b (%7.5f) | float=%7.5f | XOR=%0d %s",
               tx1, tx2, $itor(uut.y1_L1)/4.0, $itor(uut.y2_L1)/4.0,
               $itor(uut.xh1_L1)/32.0, $itor(uut.xh2_L1)/32.0,
               $itor(uut.yh_L2_sum)/128.0, zhc, zdec, zf, xor_hw,
               (xor_hw === xor_exp) ? "OK" : "WRONG");

      $fwrite(f, "%b\t%b\t%f\t%f\t%f\t%f\t%f\t%b\t%f\n", tx1, tx2,
              $itor(uut.y1_L1)/4.0, $itor(uut.y2_L1)/4.0,
              $itor(uut.xh1_L1)/32.0, $itor(uut.xh2_L1)/32.0,
              $itor(uut.yh_L2_sum)/128.0, zhc, zdec);
    end
  endtask

  initial begin
    $dumpfile("xor_nn.vcd");
    $dumpvars(0, tb_xor_neural_network);
    f = $fopen("xor_nn_output.txt", "w");
    $fwrite(f, "x1\tx2\ty1_dec\ty2_dec\txh1_dec\txh2_dec\tyh_dec\tzhc_bin\tzhc_dec\n");

    $display("==== Top-level test: xor_neural_network ====");
    test_case(0, 0);
    test_case(0, 1);
    test_case(1, 0);
    test_case(1, 1);

    $fclose(f);
    $display("---------------------------------------------");
    if (errors == 0) $display("XOR NN TEST PASSED : %0d checks, 0 errors", checks);
    else             $display("XOR NN TEST FAILED : %0d checks, %0d errors", checks, errors);
    $finish;
  end
endmodule
