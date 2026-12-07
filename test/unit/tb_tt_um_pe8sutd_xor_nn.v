// =============================================================================
// tb_tt_um_pe8sutd_xor_nn.v : self-checking testbench for the TinyTapeout top level
//
// Part A  zhc_to_7seg   : exhaustive over all 16,384 Q3.10 codes (incl. negative)
//                         digit = round(|zhc|*10) saturated to 9, DP = sign,
//                         segment pattern checked against a reference table.
// Part B  tt_um_pe8sutd_xor_nn  : all 4 (x1,x2) inputs x all 64 values of the unused
//                         ui_in[7:2] x random uio_in/clk/rst_n. Checks uo_out
//                         against the bit-exact NN model + 7-seg encoding,
//                         uio_out = 0, uio_oe = 0, and that the digit decodes
//                         to the right XOR value (>= 6 means logic 1).
// Prints the display as ASCII art for each input.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none
module tb_tt_um_pe8sutd_xor_nn;

  integer errors = 0, checks = 0, i, j;

  // ---------------- Part A DUT ----------------
  reg  signed [13:0] a_zhc;
  wire        [7:0]  a_seg;
  wire        [3:0]  a_digit;
  zhc_to_7seg u_disp (.zhc(a_zhc), .seg(a_seg), .digit(a_digit));

  // ---------------- Part B DUT ----------------
  reg  [7:0] ui_in, uio_in;
  reg        ena, clk, rst_n;
  wire [7:0] uo_out, uio_out, uio_oe;
  tt_um_pe8sutd_xor_nn user_project (
      .ui_in(ui_in), .uo_out(uo_out), .uio_in(uio_in), .uio_out(uio_out),
      .uio_oe(uio_oe), .ena(ena), .clk(clk), .rst_n(rst_n));

  // ---------------- reference models ----------------
  function [6:0] ref_seg(input integer d);   // {g,f,e,d,c,b,a}
    case (d)
      0: ref_seg = 7'h3F; 1: ref_seg = 7'h06; 2: ref_seg = 7'h5B; 3: ref_seg = 7'h4F;
      4: ref_seg = 7'h66; 5: ref_seg = 7'h6D; 6: ref_seg = 7'h7D; 7: ref_seg = 7'h07;
      8: ref_seg = 7'h7F; 9: ref_seg = 7'h6F; default: ref_seg = 7'h00;
    endcase
  endfunction

  function integer ref_digit(input integer z);  // z = signed Q3.10 raw
    integer m, t;
    begin
      m = (z < 0) ? -z : z;
      t = (m * 10 + 512) / 1024;                // round half up to nearest 0.1
      ref_digit = (t > 9) ? 9 : t;
    end
  endfunction

  function integer nn_zhc(input integer x1, input integer x2);  // bit-exact NN
    integer y1, y2, h1, h2, yh;
    begin
      y1 = 14*x1 + 15*x2 - 22;  y2 = 25*x1 + 30*x2 - 11;        // Q5.2
      h1 = (y1 >= 16) ? 32 : (y1 <= -16) ? 0 : 16 + y1;          // Q2.5
      h2 = (y2 >= 16) ? 32 : (y2 <= -16) ? 0 : 16 + y2;
      yh = -32*h1 + 31*h2 - 14*32;                               // Q8.7
      nn_zhc = (yh >= 512) ? 1024 : (yh <= -512) ? 0 : 512 + yh; // Q3.10
    end
  endfunction

  task check(input [8*24-1:0] name, input integer got, input integer exp);
    begin
      checks = checks + 1;
      if (got !== exp) begin
        errors = errors + 1;
        if (errors <= 20) $display("  FAIL %0s : got %0h expected %0h", name, got, exp);
      end
    end
  endtask

  // ASCII-art rendering of uo_out = {dp,g,f,e,d,c,b,a}
  task show7(input [7:0] s);
    begin
      $display("     %s", s[0] ? " ___ " : "     ");
      $display("    %s%s%s", s[5] ? "|" : " ", s[6] ? "___" : "   ", s[1] ? "|" : " ");
      $display("    %s%s%s %s", s[4] ? "|" : " ", s[3] ? "___" : "   ", s[2] ? "|" : " ",
               s[7] ? "o  <- DP (negative)" : " ");
    end
  endtask

  integer z, d, ez, ed, nfail_a;

  initial begin
    $dumpfile("tb_tt_um_pe8sutd_xor_nn.vcd");
    $dumpvars(0, tb_tt_um_pe8sutd_xor_nn);

    // ---------------- Part A ----------------
    $display("==== Part A: zhc_to_7seg exhaustive (16384 codes) ====");
    nfail_a = errors;
    for (z = -8192; z < 8192; z = z + 1) begin
      a_zhc = z; #1;
      d = ref_digit(z);
      check("digit",   a_digit,     d);
      check("seg a-g", a_seg[6:0],  ref_seg(d));
      check("dp=sign", a_seg[7],    (z < 0) ? 1 : 0);
    end
    $display("zhc_to_7seg : %s", (errors == nfail_a) ? "PASS" : "FAIL");
    // a few spot values for the log
    a_zhc = 14'sd219;   #1; $display("  zhc=+0.2139 -> digit %0d dp %0d", a_digit, a_seg[7]);
    a_zhc = -14'sd768;  #1; $display("  zhc=-0.7500 -> digit %0d dp %0d", a_digit, a_seg[7]);
    a_zhc = 14'sd1024;  #1; $display("  zhc=+1.0000 -> digit %0d dp %0d (saturated)", a_digit, a_seg[7]);

    // ---------------- Part B ----------------
    $display("\n==== Part B: tt_um_pe8sutd_xor_nn top level ====");
    ena = 1; clk = 0; rst_n = 1;
    for (i = 0; i < 4; i = i + 1) begin
      for (j = 0; j < 64; j = j + 1) begin
        ui_in  = {j[5:0], i[0], i[1]};      // ui_in[0]=x1=i[1], ui_in[1]=x2=i[0]
        uio_in = $random; clk = $random; rst_n = $random;
        #5;
        ez = nn_zhc(ui_in[0], ui_in[1]);
        ed = ref_digit(ez);
        check("uo_out",  uo_out,  {1'b0, ref_seg(ed)});
        check("uio_out", uio_out, 0);
        check("uio_oe",  uio_oe,  0);
        check("XOR from digit", (ed >= 6) ? 1 : 0, ui_in[0] ^ ui_in[1]);
      end
      $display("x1=%b x2=%b : zhc=%f -> display '%0d'  uo_out=%b  (XOR=%0d)",
               ui_in[0], ui_in[1], $itor(user_project.zhc)/1024.0,
               user_project.digit, uo_out, ui_in[0] ^ ui_in[1]);
      show7(uo_out);
    end

    $display("---------------------------------------------");
    if (errors == 0) $display("TT TOP TEST PASSED : %0d checks, 0 errors", checks);
    else             $display("TT TOP TEST FAILED : %0d checks, %0d errors", checks, errors);
    $finish;
  end
endmodule
`default_nettype wire
