`timescale 1ns/1ps
// Exhaustive self-checking testbench for the CEP ALU.
// Compile with -DDUT=alu_8bit_rca or -DDUT=alu_8bit_cla (RTL or netlist).
// Reference model is written from the CEP opcode table, independently of the RTL.
`ifndef DUT
`define DUT alu_8bit_rca
`endif
module tb_alu_full;
    reg clk = 0; always #10 clk = ~clk;      // 50 MHz
    reg reset, enable; reg [7:0] A, B; reg [2:0] Sel;
    wire [7:0] Result; wire Z, C, N, V;
    `DUT dut(.clk(clk),.reset(reset),.enable(enable),.A(A),.B(B),.Sel(Sel),
             .Result(Result),.Z(Z),.C(C),.N(N),.V(V));

    integer checks = 0, errors = 0, i;
    integer per_op [0:7];

    function [11:0] model(input [2:0] op, input [7:0] a, b); // {R,Z,C,N,V}
        reg [7:0] r; reg c, v; integer s;
        begin
            c = 0; v = 0;
            case (op)
                0: begin r = a + b; c = (a + b) > 255;
                         s = $signed(a) + $signed(b); v = (s > 127) || (s < -128); end
                1: begin r = a - b; c = a >= b;
                         s = $signed(a) - $signed(b); v = (s > 127) || (s < -128); end
                2: r = a & b;
                3: r = a | b;
                4: r = a ^ b;
                5: r = ~a;
                6: begin r = a << 1; c = a[7]; end
                7: begin r = a >> 1; c = a[0]; end
            endcase
            model = {r, r == 0, c, r[7], v};
        end
    endfunction

    task expect12(input [11:0] e, input [8*24-1:0] what);
        begin
            checks = checks + 1;
            if ({Result,Z,C,N,V} !== e) begin
                errors = errors + 1;
                if (errors < 10) $display("FAIL %0s t=%0t got %h exp %h", what, $time, {Result,Z,C,N,V}, e);
            end
        end
    endtask

    reg [18:0] prev; reg [11:0] held; reg [11:0] e1;
    initial begin
        if ($test$plusargs("vcd")) begin $dumpfile("alu_full.vcd"); $dumpvars(0, tb_alu_full); end
        reset = 1; enable = 0; A = 8'hA5; B = 8'h5A; Sel = 3;
        repeat (3) @(posedge clk); #1 expect12(12'h008, "reset (enable=0)");
        // latency: first result exactly two edges after the input is presented
        @(negedge clk) reset = 0; enable = 1; A = 8'h64; B = 8'h32; Sel = 0;
        @(posedge clk); #1 expect12(12'h008, "latency edge 1");
        @(posedge clk); #1 expect12(model(0,8'h64,8'h32), "latency edge 2");
        // enable hold: op X sits in the input stage while disabled
        @(negedge clk) A = 8'h0F; B = 8'h01; Sel = 1;
        @(posedge clk); #1 held = {Result,Z,C,N,V};
        @(negedge clk) enable = 0; A = 8'hFF; B = 8'hFF; Sel = 4;
        repeat (5) begin @(posedge clk); #1 expect12(held, "enable hold"); end
        @(negedge clk) enable = 1;
        @(posedge clk); #1 expect12(model(1,8'h0F,8'h01), "resume held op");
        @(posedge clk); #1 expect12(model(4,8'hFF,8'hFF), "resume new op");
        // reset while running clears both stages
        @(negedge clk) A = 8'hFF; B = 8'h7F; Sel = 3;
        @(posedge clk); @(negedge clk) reset = 1;
        @(posedge clk); #1 expect12(12'h008, "reset mid-run");
        @(negedge clk) reset = 0; A = 8'h80; B = 8'h01; Sel = 1;
        @(posedge clk); #1 expect12(model(0,0,0), "input stage cleared");
        @(posedge clk); #1 expect12(model(1,8'h80,8'h01), "after reset");
        // exhaustive, one operation per clock: 8 x 256 x 256
        for (i = 0; i < 8; i = i + 1) per_op[i] = 0;
        for (i = 0; i <= 524288; i = i + 1) begin
            @(negedge clk);
            if (i > 1) ;
            {Sel, A, B} = i[18:0];
            @(posedge clk); #1;
            if (i > 0) begin
                e1 = model(prev[18:16], prev[15:8], prev[7:0]);
                expect12(e1, "exhaustive"); per_op[prev[18:16]] = per_op[prev[18:16]] + 1;
            end
            prev = i[18:0];
        end
        for (i = 0; i < 8; i = i + 1) $display("op %0d: %0d vectors", i, per_op[i]);
        $display("checks=%0d errors=%0d -> %0s", checks, errors, errors ? "FAILED" : "ALL TESTS PASSED");
        $finish;
    end
endmodule
