`timescale 1ns/1ps

module tb_alu;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg reset, enable;
    reg [7:0] A, B;
    reg [2:0] Sel;
    wire [7:0] Result;
    wire Z, C, N, V;

    alu_8bit_rca dut (
        .clk(clk), .reset(reset), .enable(enable),
        .A(A), .B(B), .Sel(Sel),
        .Result(Result), .Z(Z), .C(C), .N(N), .V(V)
    );

    task check_result;
        input [2:0] op;
        input [7:0] aa, bb, expected_result;
        input expected_z, expected_c, expected_n, expected_v;
        begin
            @(negedge clk);
            A = aa; B = bb; Sel = op; enable = 1'b1;
            @(posedge clk); // input registers capture this transaction
            @(posedge clk); #1; // output registers capture its ALU result
            if ({Result,Z,C,N,V} !==
                {expected_result,expected_z,expected_c,expected_n,expected_v}) begin
                $display("FAIL op=%b A=%h B=%h got R=%h ZCNV=%b%b%b%b expected R=%h ZCNV=%b%b%b%b",
                    op, aa, bb, Result, Z,C,N,V,
                    expected_result,expected_z,expected_c,expected_n,expected_v);
                $fatal(1);
            end else begin
                $display("PASS op=%b A=%h B=%h Result=%h ZCNV=%b%b%b%b",
                    op, aa, bb, Result, Z,C,N,V);
            end
        end
    endtask

    reg [12:0] held_outputs;

    initial begin
        reset = 1'b1; enable = 1'b0;
        A = 0; B = 0; Sel = 0;
        repeat (2) @(posedge clk);
        #1;
        if ({Result,Z,C,N,V} !== {8'h00,1'b1,1'b0,1'b0,1'b0})
            $fatal(1, "FAIL: synchronous reset values incorrect");

        @(negedge clk); reset = 1'b0; enable = 1'b1;

        // ADD: 25+10=35, no carry/overflow
        check_result(3'b000, 8'd25, 8'd10, 8'd35, 0,0,0,0);
        // ADD signed overflow: 100 + 50 = 150 (8-bit 0x96)
        check_result(3'b000, 8'd100, 8'd50, 8'd150, 0,0,1,1);
        // ADD carry: 255 + 1 = 0
        check_result(3'b000, 8'hff, 8'h01, 8'h00, 1,1,0,0);
        // SUB no borrow: 25-10=15
        check_result(3'b001, 8'd25, 8'd10, 8'd15, 0,1,0,0);
        // SUB borrow: 10-25 = 0xf1
        check_result(3'b001, 8'd10, 8'd25, 8'hf1, 0,0,1,0);
        // SUB signed overflow: -128 - 1 = 127
        check_result(3'b001, 8'h80, 8'h01, 8'h7f, 0,1,0,1);
        // Logic
        check_result(3'b010, 8'hca, 8'hac, 8'h88, 0,0,1,0);
        check_result(3'b011, 8'hca, 8'hac, 8'hee, 0,0,1,0);
        check_result(3'b100, 8'hca, 8'hac, 8'h66, 0,0,0,0);
        check_result(3'b101, 8'hca, 8'h00, 8'h35, 0,0,0,0);
        // Shift carry: LSL shifts out A[7], LSR shifts out A[0]
        check_result(3'b110, 8'hd5, 8'h00, 8'haa, 0,1,1,0);
        check_result(3'b111, 8'hd5, 8'h00, 8'h6a, 0,1,0,0);
        // Zero result
        check_result(3'b001, 8'd25, 8'd25, 8'h00, 1,1,0,0);

        // Enable retention: hold the complete pipeline/output while disabled.
        @(negedge clk);
        held_outputs = {Result,Z,C,N,V};
        enable = 1'b0;
        A = 8'hff; B = 8'h01; Sel = 3'b000;
        repeat (3) @(posedge clk);
        #1;
        if ({Result,Z,C,N,V} !== held_outputs)
            $fatal(1, "FAIL: outputs changed while enable=0");

        // Re-enable: first edge emits the previously held input-stage operation.
        @(negedge clk); enable = 1'b1;
        @(posedge clk); #1;
        if ({Result,Z,C,N,V} !== held_outputs)
            $fatal(1, "FAIL: pipeline changed unexpectedly on first re-enable edge");

        $display("ALL TESTS PASSED");
        $finish;
    end

    initial begin
        $dumpfile("alu_wave.vcd");
        $dumpvars(0, tb_alu);
    end
endmodule
