`timescale 1ns/1ps
// Random stimulus for activity-based power: 2000 cycles at 50 MHz, enable high,
// new uniformly random A, B, Sel every cycle, same seed for every design.
module tb_power;
    reg clk = 0; always #10 clk = ~clk;
    reg reset = 1, enable = 1; reg [7:0] A = 0, B = 0; reg [2:0] Sel = 0;
    wire [7:0] Result; wire Z, C, N, V; integer seed = 23, i;
    `DUT dut(.clk(clk),.reset(reset),.enable(enable),.A(A),.B(B),.Sel(Sel),
             .Result(Result),.Z(Z),.C(C),.N(N),.V(V));
    initial begin
        repeat (3) @(posedge clk); @(negedge clk) reset = 0;
        $dumpfile(`VCD); $dumpvars(0, dut);
        for (i = 0; i < 2000; i = i + 1) begin @(negedge clk); {Sel, A, B} = $random(seed); end
        $finish;
    end
endmodule
