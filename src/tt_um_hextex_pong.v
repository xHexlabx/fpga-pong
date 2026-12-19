`default_nettype none

module tt_um_hextex_pong (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,      // 25.175 MHz
    input  wire       rst_n
);

    wire rst = ~rst_n;

    wire       hs, vs, blank;
    wire [9:0] x, y;

    vga_timing u_timing (
        .clk   (clk),
        .HS    (hs),
        .VS    (vs),
        .x     (x),
        .y     (y),
        .blank (blank)
    );

    wire [11:0] pad;            // { b, y, select, start, up, down, left, right, a, x, l, r }
    wire        pad_present;

    gamepad_pmod_rx u_pad (
        .clk        (clk),
        .rst        (rst),
        .pmod_data  (ui_in[6]),
        .pmod_clk   (ui_in[5]),
        .pmod_latch (ui_in[4]),
        .btn        (pad),
        .present    (pad_present)
    );

    reg [2:0] sw_s1, sw_s2;     // {new game, down, up}
    always @(posedge clk) begin
        sw_s1 <= {ui_in[7], ui_in[1:0]};
        sw_s2 <= sw_s1;
    end

    wire want_up  = pad[7] | sw_s2[0];
    wire want_dn  = pad[6] | sw_s2[1];
    wire want_new = pad[8] | pad[9] | sw_s2[2];     // start, select, switch

    wire      frame_tick = (x == 10'd0) && (y == 10'd0);
    reg [1:0] new_hold;         // frames of btn_reset still owed
    reg       btn_up, btn_dn, btn_reset;

    always @(posedge clk) begin
        if (rst || want_new)
            new_hold <= 2'd2;
        else if (frame_tick && new_hold != 2'd0)
            new_hold <= new_hold - 2'd1;

        if (rst) begin
            btn_up    <= 1'b0;
            btn_dn    <= 1'b0;
            btn_reset <= 1'b1;
        end else if (frame_tick) begin
            btn_up    <= want_up;
            btn_dn    <= want_dn;
            btn_reset <= want_new | (new_hold != 2'd0);
        end
    end

    wire [3:0] red, green, blue;

    pong u_pong (
        .clk       (clk),
        .VS        (vs),
        .btn_reset (btn_reset),
        .btn_up    (btn_up),
        .btn_dn    (btn_dn),
        .x         (x),
        .y         (y),
        .RED       (red),
        .GREEN     (green),
        .BLUE      (blue)
    );

    reg [7:0] out_q;

    always @(posedge clk) begin
        if (blank)
            out_q <= {hs, 3'b000, vs, 3'b000};
        else
            out_q <= {hs, blue[2], green[2], red[2], vs, blue[3], green[3], red[3]};
    end

    assign uo_out  = out_q;
    assign uio_out = 8'h00;
    assign uio_oe  = 8'h00;

    wire _unused = &{ena, uio_in, ui_in[3:2], pad_present, pad[11:10], pad[5:0],
                     red[1:0], green[1:0], blue[1:0], 1'b0};

endmodule

`default_nettype wire
