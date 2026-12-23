`default_nettype none

module rvv_sat_alu_slice (
    input  wire [63:0] source_a,
    input  wire [63:0] source_b,
    input  wire [63:0] old_destination,
    input  wire        sew16,
    input  wire        unsigned_op,
    input  wire        subtract,
    input  wire [3:0]  vl,
    input  wire [3:0]  vstart,
    input  wire [7:0]  element_mask,
    input  wire        mask_enable,
    input  wire        mask_agnostic,
    input  wire        tail_agnostic,
    output wire [63:0] destination,
    output wire        saturated
);
    wire [63:0] result8;
    wire [63:0] result16;
    wire [7:0] sat8;
    wire [3:0] sat16;

    assign destination = sew16 ? result16 : result8;
    assign saturated = sew16 ? |sat16 : |sat8;

    genvar lane;
    generate for (lane = 0; lane < 8; lane = lane + 1) begin : e8
        rvv_sat_lane #(.WIDTH(8), .INDEX(lane)) element (
            .a(source_a[lane*8 +: 8]), .b(source_b[lane*8 +: 8]),
            .old_value(old_destination[lane*8 +: 8]), .enabled(element_mask[lane]),
            .unsigned_op(unsigned_op), .subtract(subtract), .vl(vl), .vstart(vstart),
            .mask_enable(mask_enable), .mask_agnostic(mask_agnostic), .tail_agnostic(tail_agnostic),
            .result(result8[lane*8 +: 8]), .saturated(sat8[lane])
        );
    end

    for (lane = 0; lane < 4; lane = lane + 1) begin : e16
        rvv_sat_lane #(.WIDTH(16), .INDEX(lane)) element (
            .a(source_a[lane*16 +: 16]), .b(source_b[lane*16 +: 16]),
            .old_value(old_destination[lane*16 +: 16]), .enabled(element_mask[lane]),
            .unsigned_op(unsigned_op), .subtract(subtract), .vl(vl), .vstart(vstart),
            .mask_enable(mask_enable), .mask_agnostic(mask_agnostic), .tail_agnostic(tail_agnostic),
            .result(result16[lane*16 +: 16]), .saturated(sat16[lane])
        );
    end endgenerate
endmodule

module rvv_sat_lane #(
    parameter integer WIDTH = 8,
    parameter integer INDEX = 0
) (
    input  wire [WIDTH-1:0] a, b, old_value,
    input  wire             enabled, unsigned_op, subtract,
    input  wire [3:0]       vl, vstart,
    input  wire             mask_enable, mask_agnostic, tail_agnostic,
    output reg  [WIDTH-1:0] result,
    output reg              saturated
);
    localparam [WIDTH-1:0] SIGN_MIN = {1'b1, {(WIDTH-1){1'b0}}};
    localparam [WIDTH-1:0] SIGN_MAX = {1'b0, {(WIDTH-1){1'b1}}};
    localparam [3:0] ELEMENT = INDEX[3:0];

    // An extra bit preserves signed overflow, unsigned carry, and unsigned borrow.
    wire [WIDTH:0] wide_a = {a[WIDTH-1] && !unsigned_op, a};
    wire [WIDTH:0] wide_b = {b[WIDTH-1] && !unsigned_op, b};
    wire [WIDTH:0] arithmetic = subtract ? wide_a - wide_b : wide_a + wide_b;

    always @* begin
        result = old_value;
        saturated = 1'b0;
        if (vstart < vl && ELEMENT >= vstart) begin
            if (ELEMENT >= vl) begin
                if (tail_agnostic) result = {WIDTH{1'b1}};
            end else if (mask_enable && !enabled) begin
                if (mask_agnostic) result = {WIDTH{1'b1}};
            end else if (unsigned_op && arithmetic[WIDTH]) begin
                result = subtract ? {WIDTH{1'b0}} : {WIDTH{1'b1}};
                saturated = 1'b1;
            end else if (!unsigned_op && arithmetic[WIDTH] != arithmetic[WIDTH-1]) begin
                result = arithmetic[WIDTH] ? SIGN_MIN : SIGN_MAX;
                saturated = 1'b1;
            end else begin
                result = arithmetic[WIDTH-1:0];
            end
        end
    end
endmodule

`default_nettype wire
