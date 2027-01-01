`timescale 1ns/1ps

// 8-bit synchronous ALU using a ripple-carry adder.
// Pipeline: input registers -> combinational ALU -> output registers.
// Input accepted at rising edge N; corresponding result is visible after edge N+1.
module full_adder (
    input  wire a, b, cin,
    output wire sum, cout
);
    assign sum  = a ^ b ^ cin;
    assign cout = (a & b) | (a & cin) | (b & cin);
endmodule

module ripple_carry_adder_8bit (
    input  wire [7:0] a, b,
    input  wire       cin,
    output wire [7:0] sum,
    output wire       cout
);
    wire [6:0] c;
    full_adder fa0 (a[0], b[0], cin,  sum[0], c[0]);
    full_adder fa1 (a[1], b[1], c[0], sum[1], c[1]);
    full_adder fa2 (a[2], b[2], c[1], sum[2], c[2]);
    full_adder fa3 (a[3], b[3], c[2], sum[3], c[3]);
    full_adder fa4 (a[4], b[4], c[3], sum[4], c[4]);
    full_adder fa5 (a[5], b[5], c[4], sum[5], c[5]);
    full_adder fa6 (a[6], b[6], c[5], sum[6], c[6]);
    full_adder fa7 (a[7], b[7], c[6], sum[7], cout);
endmodule

module alu_8bit_rca (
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

    assign arith_cin = sel_reg[0]; // 0 for ADD, 1 for SUB
    assign b_eff = b_reg ^ {8{sel_reg[0]}};

    ripple_carry_adder_8bit u_rca (
        .a(a_reg),
        .b(b_eff),
        .cin(arith_cin),
        .sum(arith_sum),
        .cout(arith_cout)
    );

    // Combinational operation/flag generation from registered inputs.
    always @(*) begin
        result_comb = 8'h00;
        c_comb = 1'b0;
        v_comb = 1'b0;

        case (sel_reg)
            3'b000: begin // ADD
                result_comb = arith_sum;
                c_comb = arith_cout;
                v_comb = (~(a_reg[7] ^ b_reg[7])) &
                         (arith_sum[7] ^ a_reg[7]);
            end
            3'b001: begin // SUB; carry=1 means no borrow
                result_comb = arith_sum;
                c_comb = arith_cout;
                v_comb = (a_reg[7] ^ b_reg[7]) &
                         (arith_sum[7] ^ a_reg[7]);
            end
            3'b010: result_comb = a_reg & b_reg;
            3'b011: result_comb = a_reg | b_reg;
            3'b100: result_comb = a_reg ^ b_reg;
            3'b101: result_comb = ~a_reg;
            3'b110: begin // LSL; shifted-out MSB becomes carry
                result_comb = {a_reg[6:0], 1'b0};
                c_comb = a_reg[7];
            end
            3'b111: begin // LSR; shifted-out LSB becomes carry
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

    // Both pipeline stages advance together when enable is high.
    // Nonblocking assignments provide one-cycle registered-input-to-output latency.
    always @(posedge clk) begin
        if (reset) begin
            a_reg  <= 8'h00;
            b_reg  <= 8'h00;
            sel_reg <= 3'b000;
            Result <= 8'h00;
            Z <= 1'b1;
            C <= 1'b0;
            N <= 1'b0;
            V <= 1'b0;
        end else if (enable) begin
            a_reg  <= A;
            b_reg  <= B;
            sel_reg <= Sel;

            Result <= result_comb;
            Z <= z_comb;
            C <= c_comb;
            N <= n_comb;
            V <= v_comb;
        end
    end
endmodule
