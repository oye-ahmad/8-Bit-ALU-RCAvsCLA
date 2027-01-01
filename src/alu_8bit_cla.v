`timescale 1ns/1ps

// 8-bit synchronous ALU using a carry-lookahead adder.
// Pipeline: input registers -> combinational ALU -> output registers.
// Input accepted at rising edge N; corresponding result is visible after edge N+1.
module carry_lookahead_adder_8bit (
    input  wire [7:0] a, b,
    input  wire       cin,
    output wire [7:0] sum,
    output wire       cout
);
    wire [7:0] p, g;
    wire [8:0] c;

    assign p = a ^ b;
    assign g = a & b;
    assign c[0] = cin;

    // Expanded lookahead carry equations (not a ripple chain).
    assign c[1] = g[0] | (p[0] & c[0]);
    assign c[2] = g[1] | (p[1] & g[0]) |
                  (p[1] & p[0] & c[0]);
    assign c[3] = g[2] | (p[2] & g[1]) |
                  (p[2] & p[1] & g[0]) |
                  (p[2] & p[1] & p[0] & c[0]);
    assign c[4] = g[3] | (p[3] & g[2]) |
                  (p[3] & p[2] & g[1]) |
                  (p[3] & p[2] & p[1] & g[0]) |
                  (p[3] & p[2] & p[1] & p[0] & c[0]);
    assign c[5] = g[4] | (p[4] & c[4]);
    assign c[6] = g[5] | (p[5] & g[4]) |
                  (p[5] & p[4] & c[4]);
    assign c[7] = g[6] | (p[6] & g[5]) |
                  (p[6] & p[5] & g[4]) |
                  (p[6] & p[5] & p[4] & c[4]);
    assign c[8] = g[7] | (p[7] & g[6]) |
                  (p[7] & p[6] & g[5]) |
                  (p[7] & p[6] & p[5] & g[4]) |
                  (p[7] & p[6] & p[5] & p[4] & c[4]);

    assign sum = p ^ c[7:0];
    assign cout = c[8];
endmodule

module alu_8bit_cla (
    input  wire       clk,
    input  wire       reset,   // synchronous, active-high
    input  wire       enable,  // freezes both pipeline stages when low
    input  wire [7:0] A,
    input  wire [7:0] B,
    input  wire [2:0] Sel,
    output reg  [7:0] Result,
    output reg        Z,
    output reg        C,
    output reg        N,
    output reg        V
);
    reg [7:0] a_reg, b_reg;
    reg [2:0] sel_reg;

    reg [7:0] result_comb;
    reg z_comb, c_comb, n_comb, v_comb;

    wire [7:0] b_eff;
    wire [7:0] arith_sum;
    wire       arith_cout;
    wire       arith_cin;

    assign arith_cin = sel_reg[0];
    assign b_eff = b_reg ^ {8{sel_reg[0]}};

    carry_lookahead_adder_8bit u_cla (
        .a(a_reg),
        .b(b_eff),
        .cin(arith_cin),
        .sum(arith_sum),
        .cout(arith_cout)
    );

    always @(*) begin
        result_comb = 8'h00;
        c_comb = 1'b0;
        v_comb = 1'b0;

        case (sel_reg)
            3'b000: begin
                result_comb = arith_sum;
                c_comb = arith_cout;
                v_comb = (~(a_reg[7] ^ b_reg[7])) &
                         (arith_sum[7] ^ a_reg[7]);
            end
            3'b001: begin
                result_comb = arith_sum;
                c_comb = arith_cout; // 1 = no borrow
                v_comb = (a_reg[7] ^ b_reg[7]) &
                         (arith_sum[7] ^ a_reg[7]);
            end
            3'b010: result_comb = a_reg & b_reg;
            3'b011: result_comb = a_reg | b_reg;
            3'b100: result_comb = a_reg ^ b_reg;
            3'b101: result_comb = ~a_reg;
            3'b110: begin
                result_comb = {a_reg[6:0], 1'b0};
                c_comb = a_reg[7];
            end
            3'b111: begin
                result_comb = {1'b0, a_reg[7:1]};
                c_comb = a_reg[0];
            end
            default: begin
                result_comb = 8'h00;
                c_comb = 1'b0;
                v_comb = 1'b0;
            end
        endcase

        z_comb = (result_comb == 8'h00);
        n_comb = result_comb[7];
    end

    always @(posedge clk) begin
        if (reset) begin
            a_reg <= 8'h00;
            b_reg <= 8'h00;
            sel_reg <= 3'b000;
            Result <= 8'h00;
            Z <= 1'b1;
            C <= 1'b0;
            N <= 1'b0;
            V <= 1'b0;
        end else if (enable) begin
            a_reg <= A;
            b_reg <= B;
            sel_reg <= Sel;

            Result <= result_comb;
            Z <= z_comb;
            C <= c_comb;
            N <= n_comb;
            V <= v_comb;
        end
    end
endmodule
