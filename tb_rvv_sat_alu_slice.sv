`timescale 1ns/1ps
`default_nettype none

module tb_rvv_sat_alu_slice;
    logic [63:0] source_a, source_b, old_destination;
    logic sew16, unsigned_op, subtract;
    logic [3:0] vl, vstart;
    logic [7:0] element_mask;
    logic mask_enable, mask_agnostic, tail_agnostic;
    wire [63:0] destination;
    wire saturated;

    int vectors_checked = 0;
    int active_lanes_checked = 0;
    int suppressed_lanes_checked = 0;
    logic [31:0] pattern_state = 32'hca0391d9;

    rvv_sat_alu_slice dut (.*);

    function automatic logic [31:0] next_pattern();
        pattern_state ^= pattern_state << 13;
        pattern_state ^= pattern_state >> 17;
        pattern_state ^= pattern_state << 5;
        return pattern_state;
    endfunction

    function automatic int decode(input int value, input int width);
        if (!unsigned_op && value >= (1 << (width - 1))) return value - (1 << width);
        return value;
    endfunction

    task automatic check_vector();
        logic [63:0] expected;
        int width, lanes, a, b, raw, limit_lo, limit_hi, clipped;
        bit any_saturation;

        width = sew16 ? 16 : 8;
        lanes = 64 / width;
        limit_lo = unsigned_op ? 0 : -(1 << (width - 1));
        limit_hi = unsigned_op ? (1 << width) - 1 : (1 << (width - 1)) - 1;
        any_saturation = 0;
        expected = old_destination;

        for (int lane = 0; lane < lanes; lane++) begin
            if (vstart < vl && lane >= vstart && lane < vl && (!mask_enable || element_mask[lane])) begin
                a = decode(sew16 ? int'(source_a[lane*16 +: 16]) : int'(source_a[lane*8 +: 8]), width);
                b = decode(sew16 ? int'(source_b[lane*16 +: 16]) : int'(source_b[lane*8 +: 8]), width);
                raw = subtract ? a - b : a + b;
                clipped = raw < limit_lo ? limit_lo : raw > limit_hi ? limit_hi : raw;
                any_saturation |= raw != clipped;
                if (sew16) expected[lane*16 +: 16] = clipped[15:0];
                else expected[lane*8 +: 8] = clipped[7:0];
                active_lanes_checked++;
            end else begin
                if (vstart < vl && ((lane >= vl && tail_agnostic) ||
                    (lane >= vstart && lane < vl && mask_enable && !element_mask[lane] && mask_agnostic))) begin
                    if (sew16) expected[lane*16 +: 16] = 16'hffff;
                    else expected[lane*8 +: 8] = 8'hff;
                end
                suppressed_lanes_checked++;
            end
        end

        #1;
        if (destination !== expected || saturated !== any_saturation)
            $fatal(1, "Vector %0d: got result %h sat=%b, expected %h sat=%b",
                   vectors_checked, destination, saturated, expected, any_saturation);
        vectors_checked++;
    endtask

    initial begin
        sew16 = 0;
        vl = 8;
        vstart = 0;
        mask_enable = 0;
        mask_agnostic = 0;
        tail_agnostic = 0;
        element_mask = 0;
        old_destination = 64'h123456789abcdef0;

        // Test all 65,536 operand pairs for each of the four 8-bit operations.
        for (int op = 0; op < 4; op++) begin
            {unsigned_op, subtract} = op[1:0];
            for (int a = 0; a < 256; a++) begin
                source_a = {8{a[7:0]}};
                for (int b = 0; b < 256; b += 8) begin
                    for (int lane = 0; lane < 8; lane++) source_b[lane*8 +: 8] = 8'(b + lane);
                    check_vector();
                end
            end
        end
        $display("EXHAUSTIVE SEW8: %0d active lane comparisons", active_lanes_checked);

        // Directed 16-bit overflows, plus masked, tail, and prestart lanes with agnostic enabled.
        sew16 = 1;
        vl = 4;
        source_a = 64'h8000_7fff_0000_ffff;
        source_b = 64'hffff_0001_0001_0001;
        for (int op = 0; op < 4; op++) begin
            {unsigned_op, subtract} = op[1:0];
            check_vector();
        end
        {unsigned_op, subtract} = 2'b00;
        {mask_enable, mask_agnostic, tail_agnostic} = 3'b111;
        vl = 3;
        vstart = 1;
        element_mask = 8'b00000100;
        check_vector();
        if (saturated !== 1) $fatal(1, "Expected saturation from the active lane");
        element_mask = 0;
        check_vector();
        if (saturated !== 0) $fatal(1, "Masked lane changed saturation");
        vstart = vl;
        check_vector();

        repeat (2048) begin
            source_a = {next_pattern(), next_pattern()};
            source_b = {next_pattern(), next_pattern()};
            old_destination = {next_pattern(), next_pattern()};
            {sew16, unsigned_op, subtract, mask_enable, mask_agnostic, tail_agnostic, element_mask} = 14'(next_pattern());
            vl = 4'(next_pattern() % (sew16 ? 5 : 9));
            vstart = 4'(next_pattern() % (sew16 ? 5 : 9));
            check_vector();
        end
        $display("PASS: %0d vector cases, %0d active and %0d suppressed lane comparisons",
                 vectors_checked, active_lanes_checked, suppressed_lanes_checked);
        $finish;
    end
endmodule

`default_nettype wire
